
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

class DailyMotivationService {
  DailyMotivationService._();

  static final DailyMotivationService instance =
      DailyMotivationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _ready = false;

  static const _messages = <String>[
    'یک قدم کوچک هم تو را به دانایی نزدیک‌تر می‌کند. امروز چند صفحه بخوان!',
    'قرار نیست همه چیز را امروز یاد بگیری؛ فقط از همین امروز شروع کن.',
    'ده دقیقه مطالعه، شروع یک تغییر بزرگ است. کتابت منتظر توست!',
    'هر صفحه‌ای که می‌خوانی، پنجره تازه‌ای به دنیای تو باز می‌کند.',
    'به خودت افتخار کن؛ برای رشد کردن لازم نیست بی‌نقص باشی، فقط ادامه بده.',
    'امروز فرصت خوبی است تا یک چیز تازه یاد بگیری. آماده‌ای؟',
    'قهرمان یادگیری کسی است که هر روز دوباره شروع می‌کند.',
    'یک فصل کوتاه بخوان؛ آینده‌ات از همین لحظه‌های کوچک ساخته می‌شود.',
  ];

  Future<void> initializeAndSchedule() async {
    if (kIsWeb) return;

    try {
      // Initialize timezone database.
      tzdata.initializeTimeZones();

      final zoneName = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zoneName));

      const android = AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      );

      const settings = InitializationSettings(
        android: android,
      );

      await _plugin.initialize(settings);
      _ready = true;

      // Request notification permission on Android 13+.
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();

      await androidPlugin?.requestNotificationsPermission();

      // Avoid creating duplicate notifications.
      final pending = await _plugin.pendingNotificationRequests();

      final alreadyScheduled = List.generate(
        7,
        (i) => 7301 + i,
      ).every(
        (id) => pending.any((item) => item.id == id),
      );

      if (alreadyScheduled) return;

      // Remove old schedules before creating new ones.
      for (var i = 0; i < 7; i++) {
        await _plugin.cancel(7301 + i);
      }

      final now = tz.TZDateTime.now(tz.local);

      var firstDay = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day,
        9,
      );

      if (!firstDay.isAfter(now)) {
        firstDay = firstDay.add(const Duration(days: 1));
      }

      final messages = List<String>.from(_messages)
        ..shuffle(Random());

      const notificationDetails = NotificationDetails(
        android: AndroidNotificationDetails(
          'daily_motivation',
          'انگیزه روزانه',
          channelDescription:
              'یادآوری روزانه برای مطالعه و یادگیری',
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
      );

      // Schedule seven daily notifications at 9 AM.
      for (var i = 0; i < 7; i++) {
        final day = firstDay.add(Duration(days: i));

        final scheduled = tz.TZDateTime(
          tz.local,
          day.year,
          day.month,
          day.day,
          9,
        );

        await _plugin.zonedSchedule(
          7301 + i,
          'وقت یک شروع تازه است! 🌱',
          messages[i],
          scheduled,
          notificationDetails,

          // Required by the installed notification plugin version.
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,

          androidScheduleMode:
              AndroidScheduleMode.inexactAllowWhileIdle,

          matchDateTimeComponents:
              DateTimeComponents.dayOfWeekAndTime,
        );
      }
    } catch (e) {
      debugPrint(
        'Daily motivation notification setup failed: $e',
      );
    }
  }

  Future<void> reschedule() async {
    if (!_ready) {
      await initializeAndSchedule();
    }

    if (!_ready) return;

    for (var i = 0; i < 7; i++) {
      await _plugin.cancel(7301 + i);
    }

    await initializeAndSchedule();
  }

  Future<void> disable() async {
    if (_ready) {
      for (var i = 0; i < 7; i++) {
        await _plugin.cancel(7301 + i);
      }
    }
  }
}
