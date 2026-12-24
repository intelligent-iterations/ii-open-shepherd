import 'package:flutter/services.dart';

import 'paste_button.dart';

/// The system photo picker. It needs no photo library permission and gives
/// the app only the photos the person chooses.
abstract final class PhotoLibrary {
  static const channel = MethodChannel('relay/photoPicker');

  /// Returns null when the person cancels and an empty list when no chosen
  /// photo could be read. Throws [PlatformException] if the picker cannot open.
  static Future<List<PastedImage>?> pick() async {
    final items = await channel.invokeMethod<List<Object?>>('open');
    return items == null ? null : readPastedImages(items);
  }
}
