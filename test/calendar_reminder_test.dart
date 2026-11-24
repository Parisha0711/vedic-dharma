import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vedic_dharma/screens/festival_calendar_screen.dart';
import 'package:vedic_dharma/services/notification_service.dart';

class FakeCalendarReminders {
  DateTime now = DateTime(2030, 1, 10, 8);
  int saves = 0;
  int schedules = 0;
  bool saveFails = false;
  bool scheduleThrows = false;
  String? savedTitle;
  Completer<String>? pendingSave;
  Completer<NotificationScheduleOutcome>? pendingSchedule;
  NotificationScheduleOutcome outcome = NotificationScheduleOutcome.scheduled;

  late final submission = CalendarReminderSubmission(
    now: () => now,
    save: (title, date) async {
      saves++;
      savedTitle = title;
      if (saveFails) throw Exception('save failed');
      return pendingSave == null ? 'saved-id' : await pendingSave!.future;
    },
    schedule: (id, title, date) async {
      schedules++;
      expect(id, 'saved-id');
      if (scheduleThrows) throw Exception('schedule failed');
      return pendingSchedule == null ? outcome : await pendingSchedule!.future;
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Calendar submission outcomes', () {
    test('distinguishes successful saving and scheduling', () async {
      final fake = FakeCalendarReminders();
      expect(
        await fake.submission.submit('  Prayer  ', DateTime(2030, 1, 10, 9)),
        CalendarReminderOutcome.scheduled,
      );
      expect(fake.saves, 1);
      expect(fake.schedules, 1);
      expect(fake.savedTitle, 'Prayer');
      expect(
        calendarReminderMessage(CalendarReminderOutcome.scheduled, 'Prayer'),
        contains('Delivery time may vary'),
      );
    });

    test(
      'reports saved but permission denied without claiming scheduling',
      () async {
        final fake = FakeCalendarReminders()
          ..outcome = NotificationScheduleOutcome.permissionDenied;
        final result = await fake.submission.submit(
          'Prayer',
          DateTime(2030, 1, 10, 9),
        );
        expect(result, CalendarReminderOutcome.savedPermissionDenied);
        expect(
          calendarReminderMessage(result, 'Prayer'),
          contains('saved, but notifications are disabled'),
        );
        expect(fake.saves, 1);
      },
    );

    test(
      'reports a scheduling failure without losing the saved reminder',
      () async {
        final fake = FakeCalendarReminders()
          ..outcome = NotificationScheduleOutcome.failed;
        final result = await fake.submission.submit(
          'Prayer',
          DateTime(2030, 1, 10, 9),
        );
        expect(result, CalendarReminderOutcome.savedSchedulingFailed);
        expect(
          calendarReminderMessage(result, 'Prayer'),
          contains('could not be scheduled'),
        );
        expect(fake.saves, 1);
      },
    );

    test(
      'handles a thrown scheduler exception and unlocks submission',
      () async {
        final fake = FakeCalendarReminders()..scheduleThrows = true;
        expect(
          await fake.submission.submit('Prayer', DateTime(2030, 1, 10, 9)),
          CalendarReminderOutcome.savedSchedulingFailed,
        );
        expect(fake.submission.busy, isFalse);
      },
    );

    test('does not claim a reminder was saved when saving fails', () async {
      final fake = FakeCalendarReminders()..saveFails = true;
      final result = await fake.submission.submit(
        'Prayer',
        DateTime(2030, 1, 10, 9),
      );
      expect(result, CalendarReminderOutcome.saveFailed);
      expect(fake.schedules, 0);
      expect(
        calendarReminderMessage(result, 'Prayer'),
        startsWith('Unable to save'),
      );
      expect(fake.submission.busy, isFalse);
    });

    test('rejects an already expired time without saving', () async {
      final fake = FakeCalendarReminders();
      expect(
        await fake.submission.submit('Prayer', fake.now),
        CalendarReminderOutcome.expired,
      );
      expect(fake.saves, 0);
      expect(fake.schedules, 0);
    });

    test('rejects an empty title without saving', () async {
      final fake = FakeCalendarReminders();
      expect(
        await fake.submission.submit('  ', DateTime(2030, 1, 10, 9)),
        CalendarReminderOutcome.invalidTitle,
      );
      expect(fake.saves, 0);
    });

    test(
      'detects the selected time expiring while Firestore saving is pending',
      () async {
        final fake = FakeCalendarReminders()..pendingSave = Completer<String>();
        final result = fake.submission.submit(
          'Prayer',
          DateTime(2030, 1, 10, 9),
        );
        fake.now = DateTime(2030, 1, 10, 9);
        fake.pendingSave!.complete('saved-id');
        expect(await result, CalendarReminderOutcome.savedExpired);
        expect(fake.saves, 1);
        expect(fake.schedules, 0);
      },
    );

    test('reports expiry detected by the notification scheduler', () async {
      final fake = FakeCalendarReminders()
        ..outcome = NotificationScheduleOutcome.expired;
      final result = await fake.submission.submit(
        'Prayer',
        DateTime(2030, 1, 10, 9),
      );
      expect(result, CalendarReminderOutcome.savedExpired);
      expect(
        calendarReminderMessage(result, 'Prayer'),
        contains('time has passed'),
      );
    });

    test('ignores rapid repeated submissions while saving', () async {
      final fake = FakeCalendarReminders()..pendingSave = Completer<String>();
      final first = fake.submission.submit('Prayer', DateTime(2030, 1, 10, 9));
      expect(
        await fake.submission.submit('Prayer', DateTime(2030, 1, 10, 9)),
        CalendarReminderOutcome.ignored,
      );
      expect(fake.saves, 1);
      fake.pendingSave!.complete('saved-id');
      expect(await first, CalendarReminderOutcome.scheduled);
      expect(fake.schedules, 1);
    });

    test('keeps the duplicate guard while scheduling is pending', () async {
      final fake = FakeCalendarReminders()
        ..pendingSchedule = Completer<NotificationScheduleOutcome>();
      final first = fake.submission.submit('Prayer', DateTime(2030, 1, 10, 9));
      await Future<void>.delayed(Duration.zero);
      expect(fake.schedules, 1);
      expect(
        await fake.submission.submit('Prayer', DateTime(2030, 1, 10, 9)),
        CalendarReminderOutcome.ignored,
      );
      fake.pendingSchedule!.complete(NotificationScheduleOutcome.scheduled);
      expect(await first, CalendarReminderOutcome.scheduled);
      expect(fake.saves, 1);
    });
  });

  group('Shared calendar visibility', () {
    final now = DateTime(2030, 1, 10, 10);
    final month = DateTime(2030, 1);
    Map<String, dynamic> reminder(DateTime date, {bool completed = false}) => {
      'date': Timestamp.fromDate(date),
      'isCompleted': completed,
    };

    test('includes a future pending reminder', () {
      expect(
        isUpcomingCalendarReminder(
          reminder(DateTime(2030, 1, 10, 11)),
          month,
          now,
        ),
        isTrue,
      );
    });
    test(
      'excludes completed reminders from the shared list and indicator input',
      () {
        expect(
          isUpcomingCalendarReminder(
            reminder(DateTime(2030, 1, 10, 11), completed: true),
            month,
            now,
          ),
          isFalse,
        );
      },
    );
    test('excludes same-day reminders whose time has passed', () {
      expect(
        isUpcomingCalendarReminder(
          reminder(DateTime(2030, 1, 10, 9)),
          month,
          now,
        ),
        isFalse,
      );
    });
    test('excludes a reminder exactly at the current time', () {
      expect(isUpcomingCalendarReminder(reminder(now), month, now), isFalse);
    });
    test('excludes dates outside the visible month and malformed dates', () {
      expect(
        isUpcomingCalendarReminder(reminder(DateTime(2030, 2, 10)), month, now),
        isFalse,
      );
      expect(
        isUpcomingCalendarReminder({'date': 'invalid'}, month, now),
        isFalse,
      );
    });
    test(
      're-evaluates completion and expiry from saved data after rebuilding',
      () {
        final saved = reminder(DateTime(2030, 1, 10, 11));
        expect(isUpcomingCalendarReminder(saved, month, now), isTrue);
        saved['isCompleted'] = true;
        expect(isUpcomingCalendarReminder(saved, month, now), isFalse);
        saved['isCompleted'] = false;
        expect(
          isUpcomingCalendarReminder(saved, month, DateTime(2030, 1, 10, 12)),
          isFalse,
        );
      },
    );
  });

  group('Permission and time checks', () {
    var now = DateTime(2030, 1, 10, 8);
    var permission = true;
    var permissionFails = false;
    var scheduleFails = false;
    var permissionCalls = 0;
    var nativeSchedules = 0;
    Completer<bool>? pendingPermission;
    late ReminderNotificationScheduler scheduler;

    setUp(() {
      now = DateTime(2030, 1, 10, 8);
      permission = true;
      permissionFails = false;
      scheduleFails = false;
      permissionCalls = 0;
      nativeSchedules = 0;
      pendingPermission = null;
      scheduler = ReminderNotificationScheduler(
        now: () => now,
        requestPermission: () async {
          permissionCalls++;
          if (permissionFails) throw Exception('permission failed');
          return pendingPermission == null
              ? permission
              : await pendingPermission!.future;
        },
        scheduleNotification: (_) async {
          nativeSchedules++;
          if (scheduleFails) throw Exception('native scheduling failed');
        },
      );
    });

    test('schedules only after permission is granted', () async {
      expect(
        await scheduler.schedule(DateTime(2030, 1, 10, 9)),
        NotificationScheduleOutcome.scheduled,
      );
      expect(permissionCalls, 1);
      expect(nativeSchedules, 1);
    });
    test('does not schedule when permission is denied', () async {
      permission = false;
      expect(
        await scheduler.schedule(DateTime(2030, 1, 10, 9)),
        NotificationScheduleOutcome.permissionDenied,
      );
      expect(nativeSchedules, 0);
    });
    test('rejects an expired time before requesting permissions', () async {
      expect(
        await scheduler.schedule(now),
        NotificationScheduleOutcome.expired,
      );
      expect(permissionCalls, 0);
      expect(nativeSchedules, 0);
    });
    test('rechecks time after an asynchronous permission prompt', () async {
      pendingPermission = Completer<bool>();
      final result = scheduler.schedule(DateTime(2030, 1, 10, 9));
      now = DateTime(2030, 1, 10, 9);
      pendingPermission!.complete(true);
      expect(await result, NotificationScheduleOutcome.expired);
      expect(nativeSchedules, 0);
    });
    test('reports permission-request exceptions', () async {
      permissionFails = true;
      expect(
        await scheduler.schedule(DateTime(2030, 1, 10, 9)),
        NotificationScheduleOutcome.failed,
      );
      expect(nativeSchedules, 0);
    });
    test('reports native scheduling exceptions', () async {
      scheduleFails = true;
      expect(
        await scheduler.schedule(DateTime(2030, 1, 10, 9)),
        NotificationScheduleOutcome.failed,
      );
    });
    test('does not cache permission decisions between requests', () async {
      expect(
        await scheduler.schedule(DateTime(2030, 1, 10, 9)),
        NotificationScheduleOutcome.scheduled,
      );
      permission = false;
      expect(
        await scheduler.schedule(DateTime(2030, 1, 10, 9)),
        NotificationScheduleOutcome.permissionDenied,
      );
      expect(permissionCalls, 2);
      expect(nativeSchedules, 1);
    });
  });

  group('Existing notification lifecycle compatibility', () {
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final calls = <MethodCall>[];
    var permission = true;
    var failScheduling = false;

    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      calls.clear();
      permission = true;
      failScheduling = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            if (call.method == 'initialize') return true;
            if (call.method == 'requestNotificationsPermission') {
              return permission;
            }
            if (call.method == 'zonedSchedule' && failScheduling) {
              throw PlatformException(code: 'test-scheduling-failure');
            }
            return null;
          });
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });

    Future<NotificationScheduleOutcome> schedule(int id) =>
        NotificationService.tryScheduleReminder(
          id: id,
          title: 'Test reminder',
          body: 'Test',
          scheduledDate: DateTime.now().add(const Duration(days: 1)),
        );

    test(
      'passes the supplied ID to the native scheduler without remapping it',
      () async {
        expect(await schedule(71), NotificationScheduleOutcome.scheduled);
        expect(
          calls
              .singleWhere((call) => call.method == 'zonedSchedule')
              .arguments['id'],
          71,
        );
      },
    );
    test('does not invoke native scheduling after permission denial', () async {
      permission = false;
      expect(await schedule(71), NotificationScheduleOutcome.permissionDenied);
      expect(calls.where((call) => call.method == 'zonedSchedule'), isEmpty);
    });
    test(
      'converts a native platform exception into a failure outcome',
      () async {
        failScheduling = true;
        expect(await schedule(71), NotificationScheduleOutcome.failed);
      },
    );
    for (final action in ['completion', 'deletion']) {
      test('$action can still cancel the original notification ID', () async {
        expect(await schedule(71), NotificationScheduleOutcome.scheduled);
        await NotificationService.cancelReminder(71);
        expect(calls.last.method, 'cancel');
        expect(calls.last.arguments['id'], 71);
      });
    }
    test(
      'the existing edit path can cancel and reschedule the same ID',
      () async {
        await NotificationService.scheduleReminder(
          id: 71,
          title: 'Original',
          body: 'Test',
          scheduledDate: DateTime.now().add(const Duration(days: 1)),
        );
        await NotificationService.cancelReminder(71);
        await NotificationService.scheduleReminder(
          id: 71,
          title: 'Edited',
          body: 'Test',
          scheduledDate: DateTime.now().add(const Duration(days: 2)),
        );
        final lifecycle = calls
            .where((call) => ['zonedSchedule', 'cancel'].contains(call.method))
            .toList();
        expect(lifecycle.map((call) => call.method), [
          'zonedSchedule',
          'cancel',
          'zonedSchedule',
        ]);
        expect(lifecycle.map((call) => call.arguments['id']), everyElement(71));
      },
    );
  });
}
