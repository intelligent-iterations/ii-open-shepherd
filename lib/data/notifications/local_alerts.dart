import 'dart:io';
import 'dart:math';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'demo_alerts.dart';
import 'notification_links.dart';

class LocalAlerts {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static Future<void>? _initialized;

  static Future<void> initialize() async {
    if (!Platform.isIOS && !Platform.isAndroid) return;
    try {
      await (_initialized ??= _bind());
    } on Object {
      // An unavailable notification service must leave SSH usable.
      _initialized = null;
    }
  }

  static Future<void> _bind() async {
    final store = await SharedPreferences.getInstance();
    var opened = false;
    void receive(NotificationResponse response) {
      opened = true;
      if (DemoLinks.receive(response.payload)) return;
      NotificationLinks.open(store, response.payload);
    }

    await _plugin.initialize(
      onDidReceiveNotificationResponse: receive,
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_completion'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    final response = launch?.notificationResponse;
    if (!opened &&
        launch?.didNotificationLaunchApp == true &&
        response != null) {
      receive(response);
    }
  }

  static Future<bool> allowed({required bool ask}) async {
    await initialize();
    if (Platform.isAndroid) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android == null) return false;
      return (ask
              ? await android.requestNotificationsPermission()
              : await android.areNotificationsEnabled()) ==
          true;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios == null) return false;
    if (ask) {
      return await ios.requestPermissions(
            alert: true,
            sound: true,
            badge: false,
          ) ==
          true;
    }
    return (await ios.checkPermissions())?.isEnabled == true;
  }

  static Future<void> show(String label, String body, String? payload) async {
    if (body.trim().isEmpty) return;
    await _plugin.show(
      id: Random.secure().nextInt(DemoAlerts.firstId),
      payload: payload,
      title: label,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'herdr_completion',
          'Herdr completions',
          channelDescription: 'Local alerts for completed agent turns',
          importance: Importance.high,
          priority: Priority.high,
          visibility: NotificationVisibility.private,
          styleInformation: BigTextStyleInformation(body),
        ),
        iOS: const DarwinNotificationDetails(
          presentBanner: true,
          presentList: true,
          presentSound: true,
        ),
      ),
    );
  }
}
