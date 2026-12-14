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

final _theme = buildRelayTheme();

class RelayApp extends StatelessWidget {
  const RelayApp({super.key});
  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: MaterialApp(
        title: 'Open Shepherd',
        debugShowCheckedModeBanner: false,
        theme: _theme,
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
        home: const ConnectPage(),
      ),
    );
  }
}
