import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart';

/// Whether the special keys panel is open, and the room it takes where the
/// system keyboard sits. The panel fills the space the keyboard leaves as it
/// slides away, and gives it back as the keyboard returns, so the key bar
/// holds still while one replaces the other.
class SpecialKeysController extends ChangeNotifier {
  SpecialKeysController({this.handoff = const Duration(milliseconds: 600)});

  /// How long the panel keeps its room after handing over to the system
  /// keyboard, in case that keyboard is shorter or never appears.
  final Duration handoff;

  bool _open = false;
  Timer? _handing;
  double _last = 0, _peak = 0;
  final _keyboard = <bool, double>{};

  bool get open => _open;

  /// Whether the panel takes room in the layout: while open, and while the
  /// system keyboard rises over it.
  bool get shown => _open || _handing != null;

  void show() {
    _handing?.cancel();
    _handing = null;
    _open = true;
    notifyListeners();
  }

  void close() {
    final changed = shown;
    _handing?.cancel();
    _handing = null;
    _open = false;
    if (changed) notifyListeners();
  }

  /// Gives the panel's room to the system keyboard as it rises.
  void handOff() {
    if (!_open) return;
    _open = false;
    _handing?.cancel();
    _handing = Timer(handoff, () {
      _handing = null;
      notifyListeners();
    });
    notifyListeners();
  }

  /// Records the system keyboard's inset for this frame. A full height is
  /// kept once the keyboard stops rising. Returns true when the keyboard
  /// starts to rise while the panel is open, which means something else
  /// opened it.
  bool observe(double inset, {required bool landscape}) {
    final rising = inset > _last;
    if (rising) {
      _peak = inset;
    } else if (_peak > 0) {
      _keyboard[landscape] = _peak;
      _peak = 0;
    }
    _last = inset;
    return rising && _open;
  }

  /// The system keyboard's last full height for this orientation, or a
  /// typical phone keyboard's before it has been seen.
  double keyboardHeight(Size size) {
    final landscape = size.width > size.height;
    return _keyboard[landscape] ??
        (landscape
            ? (size.height * .52).clamp(150.0, 300.0)
            : (size.height * .385).clamp(216.0, 400.0));
  }

  /// The panel's height in the layout for the current keyboard [inset].
  double room(Size size, double inset) =>
      shown ? max(0.0, keyboardHeight(size) - inset) : 0;

  @override
  void dispose() {
    _handing?.cancel();
    super.dispose();
  }
}
