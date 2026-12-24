import Flutter
import ImageIO
import PhotosUI
import UIKit
import UniformTypeIdentifiers

/// The system photo picker runs outside the app. Open Shepherd needs no photo
/// library permission and receives only the photos the person chooses.
final class PhotoPicker: NSObject, PHPickerViewControllerDelegate {
  private var completion: FlutterResult?

  init(registrar: FlutterPluginRegistrar) {
    super.init()
    let channel = FlutterMethodChannel(name: "relay/photoPicker", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { [self] call, result in
      guard call.method == "open" else { return result(FlutterMethodNotImplemented) }
      guard completion == nil, let presenter = registrar.viewController,
            presenter.presentedViewController == nil else {
        return result(FlutterError(code: "busy", message: "The photo picker is unavailable.", details: nil))
      }
      var config = PHPickerConfiguration()
      config.filter = .images
      config.selectionLimit = 4
      config.preferredAssetRepresentationMode = .current
      let picker = PHPickerViewController(configuration: config)
      picker.delegate = self
      completion = result
      presenter.present(picker, animated: true)
    }
  }

  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true)
    deliver(results.map(\.itemProvider))
  }

  /// Sends the chosen photos to Flutter. Cancelling the picker returns nil.
  @objc func deliver(_ providers: [NSItemProvider]) {
    guard let result = completion else { return }
    completion = nil
    if providers.isEmpty { return result(nil) }
    PastedImages.load(Array(providers.prefix(4))) { result($0) }
  }
}

/// PNG, GIF and WebP images up to 10 MB keep their bytes, so screenshots stay
/// sharp. Photos and larger images become JPEG with the longest side at most
/// 2048 pixels, turned upright and without location or camera metadata.
enum PastedImages {
  private static let kept: [(UTType, String)] = [(.png, "png"), (.gif, "gif"), (.webP, "webp")]
  private static let limit = 10 * 1024 * 1024

  static func load(_ providers: [NSItemProvider], done: @escaping ([[String: Any]]) -> Void) {
    let group = DispatchGroup()
    var items = [[String: Any]?](repeating: nil, count: providers.count)
    for (index, provider) in providers.enumerated() {
      group.enter()
      let finish: ([String: Any]?) -> Void = { item in
        DispatchQueue.main.async {
          items[index] = item
          group.leave()
        }
      }
      // A Live Photo also offers its still image, which is the part sent.
      let match = kept.first { provider.hasItemConformingToTypeIdentifier($0.0.identifier) }
      let still = provider.registeredTypeIdentifiers.compactMap { UTType($0) }
        .first { $0.conforms(to: .image) && !$0.conforms(to: .livePhoto) }
      guard let source = match?.0 ?? still else {
        PastedImages.object(provider, finish)
        continue
      }
      provider.loadDataRepresentation(forTypeIdentifier: source.identifier) { data, _ in
        if let data, let match, data.count <= PastedImages.limit {
          return finish(PastedImages.item(data, match.1))
        }
        if let data, let image = PastedImages.jpeg(data) { return finish(image) }
        PastedImages.object(provider, finish)
      }
    }
    group.notify(queue: .main) { done(items.compactMap { $0 }) }
  }

  private static func object(_ provider: NSItemProvider, _ finish: @escaping ([String: Any]?) -> Void) {
    guard provider.canLoadObject(ofClass: UIImage.self) else { return finish(nil) }
    provider.loadObject(ofClass: UIImage.self) { image, _ in
      finish((image as? UIImage).flatMap(PastedImages.jpeg))
    }
  }

  /// Decodes at most 2048 pixels on the longest side, so a large photo is
  /// never held in memory at full size.
  private static func jpeg(_ data: Data) -> [String: Any]? {
    guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
          let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: 2048,
          ] as CFDictionary)
    else { return nil }
    return encode(image)
  }

  private static func jpeg(_ image: UIImage) -> [String: Any]? {
    let width = image.size.width * image.scale, height = image.size.height * image.scale
    let ratio = min(1, 2048 / max(width, height, 1))
    let size = CGSize(width: max(1, (width * ratio).rounded()), height: max(1, (height * ratio).rounded()))
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
      image.draw(in: CGRect(origin: .zero, size: size))
    }
    return resized.cgImage.flatMap(encode)
  }

  // A JPEG written from pixels alone carries no location or camera metadata.
  private static func encode(_ image: CGImage) -> [String: Any]? {
    let output = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil)
    else { return nil }
    CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { return nil }
    return item(output as Data, "jpg")
  }

  private static func item(_ data: Data, _ type: String) -> [String: Any] {
    ["bytes": FlutterStandardTypedData(bytes: data), "type": type]
  }
}
