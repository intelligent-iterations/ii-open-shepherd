import CryptoKit
import Flutter
import Foundation
import Security

/// One installation key, two authenticated files. Only the random key enters
/// Keychain. The account list never crosses the bridge with credentials attached.
final class ConnectionVault {
  private typealias Object = [String: Any]
  private enum Failure: Error { case unavailable, invalid }
  private let queue = DispatchQueue(label: "relay.connection-vault")
  private let files = FileManager.default

  init(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "relay/deviceStorage", binaryMessenger: messenger)
    channel.setMethodCallHandler { [self] call, result in
      queue.async {
        do {
          let response = try self.perform(call)
          DispatchQueue.main.async { result(response) }
        } catch {
          // Never put call arguments, a key, an address or a system error into a log.
          DispatchQueue.main.async {
            result(FlutterError(code: "unavailable", message: "Local storage unavailable", details: nil))
          }
        }
      }
    }
  }

  private func encryptionKey(create: Bool) throws -> SymmetricKey {
    let item: Object = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "relay.connection-vault.v1",
      kSecAttrAccount as String: "device",
      kSecAttrSynchronizable as String: false
    ]
    var query = item
    query[kSecReturnData as String] = true
    var value: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &value)
    if status == errSecSuccess, let data = value as? Data, data.count == 32 {
      return SymmetricKey(data: data)
    }
    guard create, status == errSecItemNotFound else { throw Failure.unavailable }
    let key = SymmetricKey(size: .bits256)
    var attributes = item
    attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    attributes[kSecValueData as String] = key.withUnsafeBytes { Data($0) }
    guard SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess else {
      throw Failure.unavailable
    }
    return key
  }

  private func excludeFromBackup(_ url: URL) throws {
    var entry = url
    var flags = URLResourceValues()
    flags.isExcludedFromBackup = true
    try entry.setResourceValues(flags)
    guard try entry.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true
    else { throw Failure.unavailable }
  }

  private func directory() throws -> URL {
    let support = try files.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                appropriateFor: nil, create: true)
    let dir = support.appendingPathComponent("RelayDevice", isDirectory: true)
    try files.createDirectory(at: dir, withIntermediateDirectories: true,
                              attributes: [.protectionKey: FileProtectionType.complete])
    try excludeFromBackup(dir)
    return dir
  }

  private enum Document: String, CaseIterable {
    case preferences, connections
    var context: Data { Data("relay.v1.\(rawValue)".utf8) }
  }

  private func read(_ file: Document) throws -> Object? {
    let url = try directory().appendingPathComponent(file.rawValue)
    let data: Data
    do { data = try Data(contentsOf: url) }
    catch CocoaError.fileReadNoSuchFile { return nil }
    let box = try AES.GCM.SealedBox(combined: data)
    let bytes = try AES.GCM.open(box, using: encryptionKey(create: false), authenticating: file.context)
    guard let values = try PropertyListSerialization.propertyList(
      from: bytes, options: [], format: nil) as? Object else { throw Failure.invalid }
    return values
  }

  private func write(_ values: Object, to file: Document) throws {
    let dir = try directory()
    let fresh = !Document.allCases.contains {
      files.fileExists(atPath: dir.appendingPathComponent($0.rawValue).path)
    }
    let bytes = try PropertyListSerialization.data(fromPropertyList: values, format: .binary, options: 0)
    let box = try AES.GCM.seal(bytes, using: encryptionKey(create: fresh), authenticating: file.context)
    guard let data = box.combined else { throw Failure.invalid }
    let url = dir.appendingPathComponent(file.rawValue)
    try data.write(to: url, options: [.atomic, .completeFileProtection])
    try files.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
    try excludeFromBackup(url)
  }

  private func preferences() throws -> Object {
    let defaults = UserDefaults.standard
    guard let domain = Bundle.main.bundleIdentifier else { throw Failure.invalid }
    let legacy = (defaults.persistentDomain(forName: domain) ?? [:]).filter {
      $0.key.hasPrefix("flutter.")
    }
    // Once the encrypted document exists it is authoritative, even after a
    // crash between a successful migration and removal of the old defaults.
    let stored = try read(.preferences)
    if stored == nil {
      try write(legacy, to: .preferences)
      guard let migrated = try read(.preferences),
            (migrated as NSDictionary).isEqual(to: legacy) else { throw Failure.invalid }
    }
    for key in legacy.keys { defaults.removeObject(forKey: key) }
    return stored ?? legacy
  }

  private func perform(_ call: FlutterMethodCall) throws -> Any {
    let args = call.arguments as? Object ?? [:]
    switch call.method {
    case "settings":
      return try preferences()
    case "change":
      guard let key = args["key"] as? String, key.hasPrefix("flutter."),
            var settings = try read(.preferences) else { throw Failure.invalid }
      settings[key] = args["value"]
      try write(settings, to: .preferences)
      return true
    case "clearSettings":
      try write([:], to: .preferences)
      return true
    default:
      return try profiles(call.method, args)
    }
  }

  private func profiles(_ method: String, _ args: Object) throws -> Any {
    var values = try read(.connections) ?? [:]
    var entries = values["profiles"] as? [Object] ?? []
    if method == "list" {
      return entries.map { entry in
        entry.filter { ["host", "port", "user", "pin", "usesKey"].contains($0.key) }
      }
    }
    guard let host = args["host"] as? String, !host.isEmpty,
          let port = args["port"] as? Int, (1...65535).contains(port),
          let user = args["user"] as? String, !user.isEmpty,
          let pin = args["pin"] as? String, !pin.isEmpty else { throw Failure.invalid }
    let index = entries.firstIndex {
      ($0["host"] as? String)?.lowercased() == host.lowercased() &&
        $0["port"] as? Int == port && $0["user"] as? String == user
    }
    switch method {
    case "save":
      guard let secret = args["secret"] as? String, secret.utf8.count <= 65536,
            let usesKey = args["usesKey"] as? Bool,
            usesKey == (args["keyText"] is String) else { throw Failure.invalid }
      if let key = args["keyText"] as? String {
        guard !key.isEmpty, key.utf8.count <= 65536 else { throw Failure.invalid }
      } else if secret.isEmpty { throw Failure.invalid }
      if let index { entries.remove(at: index) }
      entries.insert(args, at: 0)
    case "unlock", "forget":
      guard let index, entries[index]["pin"] as? String == pin,
            entries[index]["usesKey"] as? Bool == args["usesKey"] as? Bool
      else { throw Failure.unavailable }
      if method == "unlock" { return entries[index] }
      entries.remove(at: index)
    default:
      throw Failure.invalid
    }
    values["profiles"] = entries
    try write(values, to: .connections)
    return true
  }
}

/// Read the user's selection in place instead of importing a plaintext copy
/// into the app's Inbox. The source file remains under the user's control.
final class SSHKeyPicker: NSObject, UIDocumentPickerDelegate {
  private var completion: FlutterResult?
  private let invalid = FlutterError(code: "key", message: "Cannot read key", details: nil)

  init(registrar: FlutterPluginRegistrar) {
    super.init()
    let channel = FlutterMethodChannel(name: "relay/keyPicker", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { [self] call, result in
      guard call.method == "open", completion == nil, let presenter = registrar.viewController,
            presenter.presentedViewController == nil else {
        result(invalid)
        return
      }
      let picker = UIDocumentPickerViewController(documentTypes: ["public.data"], in: .open)
      picker.delegate = self
      completion = result
      presenter.present(picker, animated: true)
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    completion?(nil)
    completion = nil
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard let result = completion else { return }
    completion = nil
    guard let url = urls.first else { result(nil); return }
    DispatchQueue.global(qos: .userInitiated).async { [self] in
      let scoped = url.startAccessingSecurityScopedResource()
      defer { if scoped { url.stopAccessingSecurityScopedResource() } }
      var readingError: NSError?
      var selection: [String: String]?
      NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges,
                                     error: &readingError) { source in
        guard let stream = InputStream(url: source) else { return }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while data.count <= 65536 {
          let count = stream.read(&buffer, maxLength: buffer.count)
          if count < 0 { return }
          if count == 0 { break }
          data.append(contentsOf: buffer.prefix(count))
        }
        guard data.count <= 65536, let text = String(data: data, encoding: .utf8),
              text.contains("PRIVATE KEY-----") else { return }
        selection = ["name": url.lastPathComponent, "text": text]
      }
      let answer: Any = selection.map { $0 as Any } ?? invalid
      DispatchQueue.main.async { result(answer) }
    }
  }
}
