import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/storage/device_storage.dart';
import 'ui/connect/connect_page.dart';
import 'ui/core/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  DevicePreferences.install();
  runApp(const RelayApp());
}

class RelayApp extends StatefulWidget {
  const RelayApp({super.key});
  @override
  State<RelayApp> createState() => _RelayAppState();
}

class _RelayAppState extends State<RelayApp> {
  ThemeData _theme = buildRelayTheme();

  void selectTheme(ShepherdTheme theme) {
    if (_theme.extension<ShepherdColors>()?.theme == theme) return;
    setState(() => _theme = buildRelayTheme(theme));
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _theme.extension<ShepherdColors>()!.systemStyle,
      child: MaterialApp(
        title: 'Open Shepherd',
        debugShowCheckedModeBanner: false,
        theme: _theme,
        themeAnimationDuration: Duration.zero,
        builder: (context, child) {
          final media = MediaQuery.of(context);
          if (media.viewInsets.isNonNegative) return child!;
          // UIKit can briefly report a negative inset while the keyboard dismisses.
          return MediaQuery(
            data: media.copyWith(
              viewInsets: EdgeInsets.fromLTRB(
                math.max(0, media.viewInsets.left),
                math.max(0, media.viewInsets.top),
                math.max(0, media.viewInsets.right),
                math.max(0, media.viewInsets.bottom),
              ),
            ),
            child: child!,
          );
        },
        home: ConnectPage(onThemeChanged: selectTheme),
      ),
    );
  }
}
