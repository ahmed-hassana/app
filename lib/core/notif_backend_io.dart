import 'dart:ui' show DartPluginRegistrant;
import 'package:flutter/widgets.dart' show WidgetsFlutterBinding;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:workmanager/workmanager.dart';
import 'notifications.dart';
import 'watcher.dart';

const kWatchTaskName = 'talvo_watch_task';

class NotifBackend {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _inited = false;

  static Future<void> init({
    required List<Map<String, dynamic>> channels,
    required void Function(String? payload) onTap,
  }) async {
    if (_inited) return;

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    await _plugin.initialize(
      const InitializationSettings(android: android, iOS: darwin),
      onDidReceiveNotificationResponse: (r) => onTap(r.payload),
    );

    final a = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (a != null) {
      for (final c in channels) {
        await a.createNotificationChannel(
          AndroidNotificationChannel(
            c['id'] as String,
            c['name'] as String,
            description: c['desc'] as String,
            importance: (c['high'] == true) ? Importance.high : Importance.defaultImportance,
            playSound: true,
            enableVibration: true,
          ),
        );
      }
    }
    _inited = true;
  }

  static Future<bool> requestPermission() async {
    final a = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (a != null) {
      final ok = await a.requestNotificationsPermission();
      return ok ?? false;
    }
    final i = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    if (i != null) {
      final ok = await i.requestPermissions(alert: true, badge: true, sound: true);
      return ok ?? false;
    }
    return true;
  }

  static Future<void> show({
    required int id,
    required String channelId,
    required String channelName,
    required String channelDesc,
    required String title,
    required String body,
    required bool high,
    required bool sound,
    required String payload,
  }) async {
    final android = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDesc,
      importance: high ? Importance.high : Importance.defaultImportance,
      priority: high ? Priority.high : Priority.defaultPriority,
      playSound: sound,
      enableVibration: sound,
      styleInformation: BigTextStyleInformation(body, contentTitle: title),
      category: AndroidNotificationCategory.message,
      visibility: NotificationVisibility.public,
      ticker: title,
    );
    const darwin = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );
    await _plugin.show(
      id, title, body,
      NotificationDetails(android: android, iOS: darwin),
      payload: payload,
    );
  }

  static Future<void> cancelAll() async {
    if (_inited) await _plugin.cancelAll();
  }

  static Future<void> registerBackground() async {
    try {
      await Workmanager().initialize(callbackDispatcher);
      await Workmanager().registerPeriodicTask(
        'talvo-watch-periodic',
        kWatchTaskName,
        frequency: const Duration(minutes: 15),
        constraints: Constraints(networkType: NetworkType.connected),
      );
    } catch (_) {
      // لو الجهاز مانع المهام الخلفية — التطبيق لسه هيشتغل عادي
    }
  }

  static Future<void> cancelBackground() async {
    try {
      await Workmanager().cancelAll();
    } catch (_) {}
  }
}

/// ✅ نقطة دخول المعالج الخلفي — لازم top-level + entry-point
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();
      DartPluginRegistrant.ensureInitialized();

      final store = EvStore();
      await store.load();
      await NotifService.init(evStore: store);
      await EventWatcher.scan();
      return true;
    } catch (_) {
      return true;
    }
  });
}