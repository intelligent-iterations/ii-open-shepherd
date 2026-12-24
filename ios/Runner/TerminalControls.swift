import Flutter
import UIKit
import Network
import UniformTypeIdentifiers

/// A path change is a hint to probe SSH, not proof that a live socket was lost.
final class TerminalNetworkChanges: NSObject, FlutterStreamHandler {
  private var monitor: NWPathMonitor?

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    monitor?.cancel()
    let fresh = NWPathMonitor()
    monitor = fresh
    var last: NWPath?
    fresh.pathUpdateHandler = { [weak self, weak fresh] path in
      guard let fresh, self?.monitor === fresh else { return }
      defer { last = path }
      if let last, last != path, path.status == .satisfied { events(true) }
    }
    fresh.start(queue: .main)
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    monitor?.cancel()
    monitor = nil
    return nil
  }
}

/// Browse only Bonjour SSH advertisements. Resolving supplies the advertised port as well as the hostname.
final class SSHBrowser: NSObject, FlutterStreamHandler, NetServiceBrowserDelegate, NetServiceDelegate {
  private var browser: NetServiceBrowser?
  private var sink: FlutterEventSink?
  private var services: [String: NetService] = [:]
  private var hosts: [String: [String: Any]] = [:]

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    stop()
    sink = events
    let browser = NetServiceBrowser()
    self.browser = browser
    browser.delegate = self
    browser.searchForServices(ofType: "_ssh._tcp.", inDomain: "local.")
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    stop()
    return nil
  }

  private func stop() {
    sink = nil
    browser?.delegate = nil
    browser?.stop()
    browser = nil
    for service in services.values { service.delegate = nil; service.stop() }
    services.removeAll()
    hosts.removeAll()
  }

  func netServiceBrowser(_ sender: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
    guard services[service.name] == nil else { return }
    services[service.name] = service
    service.delegate = self
    service.resolve(withTimeout: 8)
  }

  func netServiceDidResolveAddress(_ service: NetService) {
    guard services[service.name] === service, let host = service.hostName,
          !host.isEmpty, (1...65535).contains(service.port) else { return }
    hosts[service.name] = ["name": service.name, "host": host.trimmingCharacters(in: CharacterSet(charactersIn: ".")), "port": service.port]
    sink?(Array(hosts.values))
  }

  func netServiceBrowser(_ sender: NetServiceBrowser, didRemove service: NetService, moreComing: Bool) {
    services.removeValue(forKey: service.name)?.stop()
    hosts.removeValue(forKey: service.name)
    sink?(Array(hosts.values))
  }

  func netServiceBrowser(_ sender: NetServiceBrowser, didNotSearch errorDict: [String: NSNumber]) {
    sink?(FlutterError(code: "discovery", message: "Check Local Network access in Settings, then refresh.", details: nil))
  }
}

final class TerminalPasteFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger
  init(_ messenger: FlutterBinaryMessenger) { self.messenger = messenger }
  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withFrame frame: CGRect, viewIdentifier id: Int64, arguments args: Any?) -> FlutterPlatformView {
    let colors = args as? [String: NSNumber]
    let images = (args as? [String: Any])?["images"] as? Bool ?? false
    let compact = (args as? [String: Any])?["compact"] as? Bool ?? false
    func color(_ key: String, fallback: UIColor) -> UIColor {
      guard let rgb = colors?[key]?.uint32Value else { return fallback }
      return UIColor(red: CGFloat((rgb >> 16) & 255) / 255,
                     green: CGFloat((rgb >> 8) & 255) / 255,
                     blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
    return TerminalPasteTarget(frame, id: id, messenger: messenger,
                               foreground: color("foreground", fallback: .label),
                               background: color("background", fallback: .secondarySystemBackground),
                               images: images, compact: compact)
  }
}

final class TerminalPasteTarget: UIView, FlutterPlatformView {
  private let channel: FlutterMethodChannel
  private let images: Bool
  init(_ frame: CGRect, id: Int64, messenger: FlutterBinaryMessenger,
       foreground: UIColor, background: UIColor, images: Bool, compact: Bool) {
    channel = FlutterMethodChannel(name: "relay/paste/\(id)", binaryMessenger: messenger)
    self.images = images
    super.init(frame: frame)
    let accepted = UIPasteConfiguration(forAccepting: NSString.self)
    // The terminal sends a copied image to the server. Address fields take text only.
    if images { accepted.addTypeIdentifiers(forAccepting: UIImage.self) }
    pasteConfiguration = accepted
    let button: UIView
    if #available(iOS 16.0, *) {
      let config = UIPasteControl.Configuration()
      config.displayMode = compact ? .iconOnly : .iconAndLabel
      config.cornerStyle = .capsule
      config.baseForegroundColor = foreground
      config.baseBackgroundColor = background
      let control = UIPasteControl(configuration: config)
      control.target = self
      button = control
    } else {
      let control = UIButton(type: .system)
      if compact {
        control.setImage(UIImage(systemName: "doc.on.clipboard"), for: .normal)
        control.tintColor = foreground
        control.accessibilityLabel = "Paste"
      } else {
        control.setTitle("Paste", for: .normal)
        control.setTitleColor(foreground, for: .normal)
      }
      control.addTarget(self, action: #selector(legacyPaste), for: .touchUpInside)
      button = control
    }
    button.accessibilityIdentifier = "terminalPaste"
    button.frame = bounds
    button.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    addSubview(button)
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }
  func view() -> UIView { self }

  @objc private func legacyPaste() {
    if images && UIPasteboard.general.hasImages {
      return paste(itemProviders: UIPasteboard.general.itemProviders)
    }
    channel.invokeMethod("text", arguments: UIPasteboard.general.string)
  }

  override func paste(itemProviders: [NSItemProvider]) {
    let pictures = itemProviders.filter { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }
    if images && !pictures.isEmpty {
      return PastedImages.load(Array(pictures.prefix(4))) { [weak self] items in
        self?.channel.invokeMethod("images", arguments: items)
      }
    }
    let accepted = itemProviders.filter { $0.canLoadObject(ofClass: NSString.self) }
    let group = DispatchGroup()
    var parts = Array(repeating: "", count: accepted.count)
    for (index, provider) in accepted.enumerated() {
      group.enter()
      provider.loadObject(ofClass: NSString.self) { value, _ in
        DispatchQueue.main.async {
          parts[index] = value as? String ?? ""
          group.leave()
        }
      }
    }
    group.notify(queue: .main) { [weak self] in
      self?.channel.invokeMethod("text", arguments: parts.filter { !$0.isEmpty }.joined(separator: "\n"))
    }
  }
}

// Keep the native keyboard's editable context intact while iOS revises a phrase.
// The terminal paints the text echoed by the remote process.
final class TerminalKeyboard: UITextView, UITextViewDelegate {
  private let channel: FlutterMethodChannel
  private var session: String?
  private var committed = ""

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "relay/terminalKeyboard", binaryMessenger: messenger)
    super.init(frame: CGRect(x: 0, y: 0, width: 2, height: 2), textContainer: nil)
    delegate = self
    keyboardType = .default
    autocorrectionType = .no
    autocapitalizationType = .none
    smartQuotesType = .no
    smartDashesType = .no
    smartInsertDeleteType = .no
    spellCheckingType = .no
    backgroundColor = .clear
    textColor = .clear
    tintColor = .clear
    accessibilityElementsHidden = true
    isAccessibilityElement = false
    accessibilityIdentifier = "relayTerminalKeyboard"
    channel.setMethodCallHandler { [weak self] call, result in
      let options = call.arguments as? [String: Any]
      guard let self, let owner = (call.arguments as? String) ?? (options?["owner"] as? String)
      else { result(false); return }
      if call.method == "show" {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
          .flatMap({ $0.windows }).first(where: { $0.isKeyWindow && $0.rootViewController is FlutterViewController })
        else { result(false); return }
        self.keyboardAppearance = options?["light"] as? Bool == true ? .light : .dark
        if self.session != owner { self.resetContext() }
        self.session = owner
        if self.window !== window {
          self.frame = CGRect(x: 8, y: window.safeAreaInsets.top + 48,
                              width: max(window.bounds.width - 16, 1), height: 36)
          self.autoresizingMask = [.flexibleWidth]
          window.addSubview(self)
        }
        result(self.becomeFirstResponder())
      } else if self.session == owner {
        switch call.method {
        case "hide":
          self.resignFirstResponder()
          self.removeFromSuperview()
          self.session = nil
        case "reset": self.resetContext()
        default: result(FlutterMethodNotImplemented); return
        }
        result(true)
      } else { result(false) }
    }
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

  // The SSH terminal owns touch and paints the remote echo, including hidden-input prompts.
  override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { false }

  private func resetContext() {
    committed = ""
    text = ""
  }

  func textViewDidEndEditing(_ textView: UITextView) { resetContext() }

  private func emit(_ deletes: Int = 0, _ insert: String = "", key: String? = nil) {
    guard let session else { return }
    var edit: [String: Any] = ["session": session, "deletes": deletes, "text": insert]
    if let key { edit["key"] = key }
    channel.invokeMethod("edit", arguments: edit)
  }

  override func deleteBackward() {
    if text.isEmpty && markedTextRange == nil { emit(key: "backspace") }
    else { super.deleteBackward() }
  }

  func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange,
                replacementText replacement: String) -> Bool {
    if replacement == "\n" && markedTextRange == nil {
      resetContext()
      emit(key: "enter")
      return false
    }
    return true
  }

  override func insertText(_ text: String) {
    if (text == "\n" || text == "\r") && markedTextRange == nil {
      resetContext()
      emit(key: "enter")
      return
    }
    super.insertText(text)
    publishCommittedEdit()
  }

  override func replace(_ range: UITextRange, withText text: String) {
    super.replace(range, withText: text)
    publishCommittedEdit()
  }

  override func insertDictationResult(_ dictationResult: [UIDictationPhrase]) {
    // UITextInput declares this optional callback. UITextView does not provide
    // a superclass implementation on every supported iOS version.
    let phrase = dictationResult.map(\.text).joined().replacingOccurrences(of: "\n", with: " ")
    if !phrase.isEmpty && isFirstResponder { insertText(phrase) }
  }

  override func unmarkText() {
    super.unmarkText()
    publishCommittedEdit()
  }

  func textViewDidChange(_ textView: UITextView) { publishCommittedEdit() }

  private func publishCommittedEdit() {
    guard markedTextRange == nil, isFirstResponder else { return }
    // Dictated paragraph breaks remain input until the user presses Return.
    guard let input = text, !input.contains("\u{fffc}") else { return }
    let next = String(input.unicodeScalars.map { $0.value < 32 || $0.value == 127 ? Character(" ") : Character(String($0)) })
    guard next != committed else { return }
    let shared = zip(committed, next).prefix(while: { $0.0 == $0.1 }).count
    emit(committed.count - shared, String(next.dropFirst(shared)))
    committed = next
  }

  override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
    if #available(iOS 13.4, *), presses.count == 1, let key = presses.first?.key {
      let keys: [UIKeyboardHIDUsage: String] = [.keyboardUpArrow: "arrowUp", .keyboardDownArrow: "arrowDown",
        .keyboardLeftArrow: "arrowLeft", .keyboardRightArrow: "arrowRight", .keyboardEscape: "escape",
        .keyboardTab: "tab"]
      if let name = keys[key.keyCode] { resetContext(); emit(key: name); return }
      if key.modifierFlags.contains(.control), let byte = key.charactersIgnoringModifiers.uppercased().utf8.first,
         (64...95).contains(byte) { resetContext(); emit(0, String(UnicodeScalar(byte & 31))); return }
    }
    super.pressesBegan(presses, with: event)
  }
}
