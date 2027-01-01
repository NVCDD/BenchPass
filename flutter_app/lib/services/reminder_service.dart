import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../models/models.dart';

/// Schedules 1-hour advance pickup & return reminders for Borrowers and Lab Attendants.
class ReminderService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  static Future<void> init() async {
    if (kIsWeb || _initialized) return;
    tzdata.initializeTimeZones();

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    await _plugin.initialize(
      const InitializationSettings(android: androidSettings, iOS: iosSettings),
    );

    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();

    _initialized = true;
  }

  /// Syncs 1-hour pre-pickup and 1-hour pre-return notifications for all upcoming/active loans.
  static Future<int> syncLoanReminders(List<LoanItem> loans, {required bool isAttendant}) async {
    if (kIsWeb) return 0;
    await init();
    await _plugin.cancelAll();

    int scheduledCount = 0;
    final now = DateTime.now();

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'benchpass_reminders',
        '1-Hour Loan Reminders',
        channelDescription: 'Advance 1-hour pickup and return notifications for lab equipment loans',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );

    for (final loan in loans) {
      if (loan.status != 'scheduled' && loan.status != 'active') continue;

      final pickupReminder = loan.startTime.subtract(const Duration(hours: 1));
      if (loan.status == 'scheduled' && pickupReminder.isAfter(now)) {
        await _plugin.zonedSchedule(
          loan.id * 10 + 1,
          isAttendant ? 'Pickup in 1 Hour (${loan.bayCode})' : 'BenchPass Pickup in 1 Hour',
          isAttendant
              ? '${loan.borrowerName ?? 'Student'} picking up ${loan.equipmentName} (${loan.passCode})'
              : 'Collect ${loan.equipmentName} at ${loan.labBayName} (${loan.bayCode})',
          tz.TZDateTime.from(pickupReminder, tz.local),
          details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
        scheduledCount++;
      }

      final returnReminder = loan.endTime.subtract(const Duration(hours: 1));
      if (returnReminder.isAfter(now)) {
        await _plugin.zonedSchedule(
          loan.id * 10 + 2,
          isAttendant ? 'Return Expected in 1 Hour' : 'BenchPass Return Due in 1 Hour',
          isAttendant
              ? '${loan.borrowerName ?? 'Student'} returning ${loan.equipmentName} to ${loan.bayCode}'
              : 'Return ${loan.equipmentName} to ${loan.labBayName} (${loan.bayCode}) within 1 hour',
          tz.TZDateTime.from(returnReminder, tz.local),
          details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
        scheduledCount++;
      }
    }

    return scheduledCount;
  }
}
