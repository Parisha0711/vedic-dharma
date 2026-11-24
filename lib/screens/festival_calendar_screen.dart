import 'dart:async';

import 'package:flutter/material.dart';
import 'package:vedic_dharma/models/festival.dart';
import 'package:vedic_dharma/screens/festival_detail_screen.dart';
import 'package:vedic_dharma/services/festival_service.dart';
import 'package:vedic_dharma/services/reminder_service.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:vedic_dharma/services/notification_service.dart';

class FestivalCalendarScreen extends StatefulWidget {
  const FestivalCalendarScreen({super.key});

  @override
  State<FestivalCalendarScreen> createState() => _FestivalCalendarScreenState();
}

class _FestivalCalendarScreenState extends State<FestivalCalendarScreen> {
  bool _reminderDialogOpen = false;
  Timer? _reminderRefreshTimer;
  DateTime? _reminderRefreshDate;
  late final _reminderSubmission = CalendarReminderSubmission(
    save: (title, date) =>
        ReminderService.saveReminder(title: title, date: date),
    schedule: (id, title, date) => NotificationService.tryScheduleReminder(
      id: id.hashCode.abs(),
      title: title,
      body: 'Reminder from Vedic Dharma',
      scheduledDate: date,
      payload: 'reminder:$title',
    ),
  );

  // The month currently shown on the calendar.
  DateTime visibleMonth = DateTime(DateTime.now().year, DateTime.now().month);

  final List<String> monthNames = const [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  String get visibleMonthTitle {
    return '${monthNames[visibleMonth.month - 1]} ${visibleMonth.year}';
  }

  int get daysInVisibleMonth {
    final DateTime firstDayOfNextMonth = DateTime(
      visibleMonth.year,
      visibleMonth.month + 1,
      1,
    );

    return firstDayOfNextMonth.subtract(const Duration(days: 1)).day;
  }

  int get emptySlotsBeforeFirstDay {
    final DateTime firstDayOfVisibleMonth = DateTime(
      visibleMonth.year,
      visibleMonth.month,
      1,
    );

    return firstDayOfVisibleMonth.weekday % 7;
  }

  // Opens festival detail if that day has a festival. Otherwise creates reminder.
  void handleCalendarDayTap({
    required int day,
    required List<Festival> festivals,
  }) {
    Festival? selectedFestival;

    for (final Festival festival in festivals) {
      final bool sameDate =
          festival.date.year == visibleMonth.year &&
          festival.date.month == visibleMonth.month &&
          festival.date.day == day;

      if (sameDate) {
        selectedFestival = festival;
        break;
      }
    }

    if (selectedFestival != null) {
      openFestivalDetail(selectedFestival);
      return;
    }

    showAddReminderDialog(day);
  }

  // Opens the detail page using real Firebase festival data.
  void openFestivalDetail(Festival festival) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => FestivalDetailScreen(
          title: festival.title,
          date:
              '${festival.date.day} ${monthNames[festival.date.month - 1]} ${festival.date.year}',
          festivalDate: festival.date,
          description: festival.description.isEmpty
              ? festival.category
              : festival.description,
          preparationNotes: festival.preparationNotes.isEmpty
              ? 'No preparation notes added yet.'
              : festival.preparationNotes,
        ),
      ),
    );
  }

  Widget buildCalendarDay({
    required String day,
    bool isFestival = false,
    bool isReminder = false,
    VoidCallback? onTap,
  }) {
    final Color? indicatorColor = isFestival
        ? Colors.orange
        : isReminder
        ? Colors.blue
        : null;

    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: day.isEmpty ? null : onTap,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: indicatorColor?.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          day,
          style: TextStyle(
            fontWeight: indicatorColor != null
                ? FontWeight.bold
                : FontWeight.normal,
            color: indicatorColor,
          ),
        ),
      ),
    );
  }

  Widget buildFestivalCard({
    required BuildContext context,
    required Festival festival,
  }) {
    return Card(
      elevation: 0,
      child: ListTile(
        leading: CircleAvatar(child: Text(festival.date.day.toString())),
        title: Text(festival.title),
        subtitle: Text(
          festival.description.isEmpty
              ? festival.category
              : festival.description,
        ),
        trailing: const Icon(Icons.notifications_none_rounded),
        onTap: () {
          openFestivalDetail(festival);
        },
      ),
    );
  }

  Future<void> showAddReminderDialog(int day) async {
    if (_reminderDialogOpen || _reminderSubmission.busy) return;
    _reminderDialogOpen = true;
    String reminderTitle = '';
    TimeOfDay selectedTime = const TimeOfDay(hour: 9, minute: 0);
    bool dismissed = false;

    final DateTime selectedDay = DateTime(
      visibleMonth.year,
      visibleMonth.month,
      day,
    );

    bool? shouldSave;
    try {
      shouldSave = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return StatefulBuilder(
            builder: (dialogContext, setDialogState) {
              return AlertDialog(
                title: const Text('Add Reminder'),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      onChanged: (value) {
                        reminderTitle = value;
                      },
                      decoration: const InputDecoration(
                        labelText: 'Reminder Title',
                        hintText: 'Prepare for hawan',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ListTile(
                      leading: const Icon(Icons.access_time),
                      title: const Text('Notification Time'),
                      subtitle: Text(selectedTime.format(dialogContext)),
                      trailing: const Icon(Icons.edit),
                      onTap: () async {
                        final TimeOfDay? picked = await showTimePicker(
                          context: dialogContext,
                          initialTime: selectedTime,
                        );

                        if (picked != null && dialogContext.mounted) {
                          setDialogState(() {
                            selectedTime = picked;
                          });
                        }
                      },
                    ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () {
                      if (dismissed) return;
                      dismissed = true;
                      Navigator.pop(dialogContext, false);
                    },
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: () {
                      if (dismissed) return;
                      if (reminderTitle.trim().isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Reminder title cannot be empty'),
                          ),
                        );
                        return;
                      }

                      final DateTime scheduledDate = DateTime(
                        selectedDay.year,
                        selectedDay.month,
                        selectedDay.day,
                        selectedTime.hour,
                        selectedTime.minute,
                      );

                      if (!scheduledDate.isAfter(DateTime.now())) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Choose a future date and time'),
                          ),
                        );
                        return;
                      }

                      dismissed = true;
                      Navigator.pop(dialogContext, true);
                    },
                    child: const Text('Add Reminder'),
                  ),
                ],
              );
            },
          );
        },
      );
    } finally {
      _reminderDialogOpen = false;
    }

    if (shouldSave != true || !mounted) return;

    final String title = reminderTitle.trim();

    final DateTime scheduledDate = DateTime(
      selectedDay.year,
      selectedDay.month,
      selectedDay.day,
      selectedTime.hour,
      selectedTime.minute,
    );

    final result = await _reminderSubmission.submit(title, scheduledDate);
    if (!mounted) return;
    final message = calendarReminderMessage(result, title);
    if (message == null) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _refreshWhenReminderPasses(
    List<Map<String, dynamic>> reminders,
    DateTime now,
  ) {
    DateTime? next;
    for (final reminder in reminders) {
      if (!isUpcomingCalendarReminder(reminder, visibleMonth, now)) continue;
      final date = (reminder['date'] as Timestamp).toDate();
      if (next == null || date.isBefore(next)) next = date;
    }
    if (next == _reminderRefreshDate &&
        (_reminderRefreshTimer?.isActive ?? false)) {
      return;
    }
    _reminderRefreshTimer?.cancel();
    _reminderRefreshDate = next;
    if (next == null) return;
    _reminderRefreshTimer = Timer(
      next.difference(now) + const Duration(milliseconds: 1),
      () {
        _reminderRefreshDate = null;
        if (mounted) setState(() {});
      },
    );
  }

  @override
  void dispose() {
    _reminderRefreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Vedic Calendar')),
      body: SafeArea(
        child: StreamBuilder<List<Festival>>(
          stream: FestivalService.watchFestivalsForMonth(visibleMonth),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            if (snapshot.hasError) {
              return const Center(child: Text('Unable to load festivals'));
            }

            final List<Festival> festivals = snapshot.data ?? [];
            final DateTime today = DateUtils.dateOnly(DateTime.now());
            // Keep the full month in the grid; only filter the upcoming cards.
            // Compare calendar dates so today's festivals stay visible all day.
            final List<Festival> upcomingFestivals = festivals.where((
              festival,
            ) {
              final DateTime festivalDay = DateUtils.dateOnly(festival.date);
              return !festivalDay.isBefore(today);
            }).toList();

            return StreamBuilder<List<Map<String, dynamic>>>(
              stream: ReminderService.watchReminders(),
              builder: (context, reminderSnapshot) {
                if (reminderSnapshot.hasError) {
                  return const Center(child: Text('Unable to load reminders'));
                }

                final reminders = reminderSnapshot.data ?? [];
                final reminderNow = DateTime.now();
                final upcomingReminders = reminders
                    .where(
                      (reminder) => isUpcomingCalendarReminder(
                        reminder,
                        visibleMonth,
                        reminderNow,
                      ),
                    )
                    .toList();
                _refreshWhenReminderPasses(reminders, reminderNow);

                return ListView(
                  padding: const EdgeInsets.all(24),

                  children: [
                    const Text('Upcoming Vedic and Arya Samaj observances.'),
                    const SizedBox(height: 20),

                    Card(
                      elevation: 0,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                IconButton(
                                  onPressed: () {
                                    setState(() {
                                      visibleMonth = DateTime(
                                        visibleMonth.year,
                                        visibleMonth.month - 1,
                                      );
                                    });
                                  },
                                  icon: const Icon(Icons.chevron_left_rounded),
                                ),
                                Text(
                                  visibleMonthTitle.toUpperCase(),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 1.1,
                                  ),
                                ),
                                IconButton(
                                  onPressed: () {
                                    setState(() {
                                      visibleMonth = DateTime(
                                        visibleMonth.year,
                                        visibleMonth.month + 1,
                                      );
                                    });
                                  },
                                  icon: const Icon(Icons.chevron_right_rounded),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            const Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                Text('S'),
                                Text('M'),
                                Text('T'),
                                Text('W'),
                                Text('T'),
                                Text('F'),
                                Text('S'),
                              ],
                            ),
                            const SizedBox(height: 8),
                            GridView.count(
                              crossAxisCount: 7,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              mainAxisSpacing: 4,
                              crossAxisSpacing: 4,
                              childAspectRatio: 1.35,
                              children: [
                                for (
                                  int index = 0;
                                  index < emptySlotsBeforeFirstDay;
                                  index++
                                )
                                  buildCalendarDay(day: ''),
                                for (
                                  int day = 1;
                                  day <= daysInVisibleMonth;
                                  day++
                                )
                                  buildCalendarDay(
                                    day: day.toString(),
                                    isFestival: festivals.any((festival) {
                                      return festival.date.year ==
                                              visibleMonth.year &&
                                          festival.date.month ==
                                              visibleMonth.month &&
                                          festival.date.day == day;
                                    }),

                                    isReminder: upcomingReminders.any(
                                      (reminder) =>
                                          (reminder['date'] as Timestamp)
                                              .toDate()
                                              .day ==
                                          day,
                                    ),

                                    onTap: () {
                                      handleCalendarDayTap(
                                        day: day,
                                        festivals: festivals,
                                      );
                                    },
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),

                    Text(
                      'Upcoming Festivals & Reminders',
                      style: AppTextStyles.smallTitle,
                    ),

                    const SizedBox(height: 12),

                    if (upcomingFestivals.isEmpty && upcomingReminders.isEmpty)
                      const Card(
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                            'No upcoming festivals or reminders this month.',
                          ),
                        ),
                      ),

                    for (final Festival festival in upcomingFestivals) ...[
                      buildFestivalCard(context: context, festival: festival),
                      const SizedBox(height: 12),
                    ],

                    for (final reminder in upcomingReminders) ...[
                      Card(
                        child: ListTile(
                          leading: const Icon(
                            Icons.notifications_active_outlined,
                            color: Colors.blue,
                          ),
                          title: Text(
                            reminder['title']?.toString() ??
                                'Untitled Reminder',
                          ),
                          subtitle: Text(
                            'Reminder for ${(reminder['date'] as Timestamp).toDate().day} '
                            '${monthNames[(reminder['date'] as Timestamp).toDate().month - 1]} '
                            '${(reminder['date'] as Timestamp).toDate().year}',
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

bool isUpcomingCalendarReminder(
  Map<String, dynamic> reminder,
  DateTime month,
  DateTime now,
) {
  final value = reminder['date'];
  if (value is! Timestamp || reminder['isCompleted'] == true) return false;
  final date = value.toDate();
  return date.year == month.year &&
      date.month == month.month &&
      date.isAfter(now);
}

enum CalendarReminderOutcome {
  scheduled,
  savedPermissionDenied,
  savedExpired,
  savedSchedulingFailed,
  saveFailed,
  expired,
  invalidTitle,
  ignored,
}

String? calendarReminderMessage(CalendarReminderOutcome result, String title) {
  return switch (result) {
    CalendarReminderOutcome.scheduled =>
      'Reminder "$title" saved; notification scheduled. Delivery time may vary.',
    CalendarReminderOutcome.savedPermissionDenied =>
      'Reminder "$title" saved, but notifications are disabled.',
    CalendarReminderOutcome.savedExpired =>
      'Reminder "$title" saved, but its notification time has passed.',
    CalendarReminderOutcome.savedSchedulingFailed =>
      'Reminder "$title" saved, but its notification could not be scheduled.',
    CalendarReminderOutcome.saveFailed =>
      'Unable to save reminder. Please try again.',
    CalendarReminderOutcome.expired => 'Choose a future date and time',
    CalendarReminderOutcome.invalidTitle => 'Reminder title cannot be empty',
    CalendarReminderOutcome.ignored => null,
  };
}

// Keeps saving and notification outcomes separate without changing stored records.
class CalendarReminderSubmission {
  CalendarReminderSubmission({
    required this.save,
    required this.schedule,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final Future<String> Function(String, DateTime) save;
  final Future<NotificationScheduleOutcome> Function(String, String, DateTime)
  schedule;
  final DateTime Function() _now;
  bool _busy = false;

  bool get busy => _busy;

  Future<CalendarReminderOutcome> submit(String title, DateTime date) async {
    if (_busy) return CalendarReminderOutcome.ignored;
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) return CalendarReminderOutcome.invalidTitle;
    if (!date.isAfter(_now())) return CalendarReminderOutcome.expired;
    _busy = true;
    try {
      final String id;
      try {
        id = await save(cleanTitle, date);
      } catch (_) {
        return CalendarReminderOutcome.saveFailed;
      }
      if (!date.isAfter(_now())) return CalendarReminderOutcome.savedExpired;
      try {
        final outcome = await schedule(id, cleanTitle, date);
        return switch (outcome) {
          NotificationScheduleOutcome.scheduled =>
            CalendarReminderOutcome.scheduled,
          NotificationScheduleOutcome.permissionDenied =>
            CalendarReminderOutcome.savedPermissionDenied,
          NotificationScheduleOutcome.expired =>
            CalendarReminderOutcome.savedExpired,
          NotificationScheduleOutcome.failed =>
            CalendarReminderOutcome.savedSchedulingFailed,
        };
      } catch (_) {
        return CalendarReminderOutcome.savedSchedulingFailed;
      }
    } finally {
      _busy = false;
    }
  }
}
