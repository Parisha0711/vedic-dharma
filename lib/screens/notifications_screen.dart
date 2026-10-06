import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:vedic_dharma/services/notification_service.dart';
import 'package:vedic_dharma/services/reminder_service.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  String formatReminderDate(dynamic value) {
    if (value is Timestamp) {
      final DateTime date = value.toDate();
      final TimeOfDay time = TimeOfDay.fromDateTime(date);

      return '${date.day}/${date.month}/${date.year} • ${time.format(context)}';
    }

    return 'No date';
  }

  DateTime reminderDateFromValue(dynamic value) {
    if (value is Timestamp) {
      return value.toDate();
    }

    return DateTime.now();
  }

  String readableType(String value) {
    if (value.trim().isEmpty) {
      return 'Custom';
    }

    final String clean = value.trim();

    return '${clean[0].toUpperCase()}${clean.substring(1)}';
  }

  Future<void> scheduleReminder({
    required String reminderId,
    required String title,
    required DateTime date,
  }) async {
    if (!date.isAfter(DateTime.now())) {
      return;
    }

    await NotificationService.scheduleReminder(
      id: reminderId.hashCode.abs(),
      title: title,
      body: 'Reminder from Vedic Dharma',
      scheduledDate: date,
      payload: 'reminder:$title',
    );
  }

  Future<void> showReminderDialog({Map<String, dynamic>? reminder}) async {
    final bool editing = reminder != null;

    final TextEditingController titleController = TextEditingController(
      text: reminder?['title'] as String? ?? '',
    );

    String selectedType = reminder?['type'] as String? ?? 'custom';

    DateTime originalDate = editing
        ? reminderDateFromValue(reminder['date'])
        : DateTime.now().add(const Duration(days: 1));

    DateTime selectedDate = originalDate;

    TimeOfDay selectedTime = TimeOfDay.fromDateTime(originalDate);

    final bool? shouldSave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: Text(editing ? 'Edit Reminder' : 'Add Reminder'),
              content: SizedBox(
                width: 420,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: titleController,
                        decoration: const InputDecoration(
                          labelText: 'Reminder Title',
                          border: OutlineInputBorder(),
                        ),
                      ),

                      const SizedBox(height: 12),

                      DropdownButtonFormField<String>(
                        initialValue: selectedType,
                        decoration: const InputDecoration(
                          labelText: 'Type',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'custom',
                            child: Text('Custom'),
                          ),
                          DropdownMenuItem(
                            value: 'daily',
                            child: Text('Daily'),
                          ),
                          DropdownMenuItem(
                            value: 'prayer',
                            child: Text('Prayer'),
                          ),
                          DropdownMenuItem(
                            value: 'festival',
                            child: Text('Festival'),
                          ),
                        ],
                        onChanged: (String? value) {
                          if (value == null) return;

                          selectedType = value;
                        },
                      ),

                      const SizedBox(height: 12),

                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final DateTime? pickedDate = await showDatePicker(
                              context: dialogContext,
                              initialDate: selectedDate,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2100),
                            );

                            if (pickedDate == null) {
                              return;
                            }

                            setDialogState(() {
                              selectedDate = pickedDate;
                            });
                          },
                          icon: const Icon(Icons.calendar_month_rounded),
                          label: Text(
                            '${selectedDate.day}/${selectedDate.month}/${selectedDate.year}',
                          ),
                        ),
                      ),

                      const SizedBox(height: 12),

                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final TimeOfDay? pickedTime = await showTimePicker(
                              context: dialogContext,
                              initialTime: selectedTime,
                            );

                            if (pickedTime == null) {
                              return;
                            }

                            setDialogState(() {
                              selectedTime = pickedTime;
                            });
                          },
                          icon: const Icon(Icons.schedule_rounded),
                          label: Text(selectedTime.format(dialogContext)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext, false);
                  },
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    Navigator.pop(dialogContext, true);
                  },
                  child: Text(editing ? 'Save Changes' : 'Create Reminder'),
                ),
              ],
            );
          },
        );
      },
    );

    if (shouldSave != true) {
      titleController.dispose();
      return;
    }

    final String title = titleController.text.trim();

    titleController.dispose();

    if (title.isEmpty) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Reminder title cannot be empty')),
      );

      return;
    }

    final DateTime notificationDate = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
      selectedTime.hour,
      selectedTime.minute,
    );

    if (!notificationDate.isAfter(DateTime.now())) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose a future date and time.')),
      );

      return;
    }

    if (editing) {
      final String reminderId = reminder['id'] as String? ?? '';

      if (reminderId.isEmpty) {
        return;
      }

      await ReminderService.updateReminder(
        reminderId: reminderId,
        title: title,
        date: notificationDate,
        type: selectedType,
      );

      await NotificationService.cancelReminder(reminderId.hashCode.abs());

      await scheduleReminder(
        reminderId: reminderId,
        title: title,
        date: notificationDate,
      );
    } else {
      final String reminderId = await ReminderService.saveReminder(
        title: title,
        date: notificationDate,
        type: selectedType,
      );

      await scheduleReminder(
        reminderId: reminderId,
        title: title,
        date: notificationDate,
      );
    }

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(editing ? 'Reminder updated' : 'Reminder created'),
      ),
    );
  }

  Future<void> toggleCompleted(
    Map<String, dynamic> reminder,
    bool completed,
  ) async {
    final String reminderId = reminder['id'] as String? ?? '';

    if (reminderId.isEmpty) return;

    await ReminderService.updateReminderCompleted(
      reminderId: reminderId,
      isCompleted: completed,
    );

    final int notificationId = reminderId.hashCode.abs();

    if (completed) {
      await NotificationService.cancelReminder(notificationId);
      return;
    }

    final DateTime date = reminderDateFromValue(reminder['date']);

    final String title =
        reminder['title'] as String? ?? 'Vedic Dharma Reminder';

    await scheduleReminder(reminderId: reminderId, title: title, date: date);
  }

  Future<void> deleteReminder(Map<String, dynamic> reminder) async {
    final String reminderId = reminder['id'] as String? ?? '';

    if (reminderId.isEmpty) return;

    final String title = reminder['title'] as String? ?? 'this reminder';

    final bool? shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete Reminder?'),
          content: Text('Delete "$title"?'),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (shouldDelete != true) return;

    await NotificationService.cancelReminder(reminderId.hashCode.abs());

    await ReminderService.deleteReminder(reminderId);

    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Reminder deleted')));
  }

  Future<void> clearCompleted(List<Map<String, dynamic>> reminders) async {
    final List<Map<String, dynamic>> completed = reminders
        .where((reminder) => reminder['isCompleted'] as bool? ?? false)
        .toList();

    if (completed.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('There are no completed reminders.')),
      );

      return;
    }

    for (final reminder in completed) {
      final String reminderId = reminder['id'] as String? ?? '';

      if (reminderId.isNotEmpty) {
        await NotificationService.cancelReminder(reminderId.hashCode.abs());
      }
    }

    await ReminderService.deleteCompletedReminders();

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Completed reminders cleared')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications & Reminders')),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          showReminderDialog();
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Reminder'),
      ),

      body: SafeArea(
        child: StreamBuilder<List<Map<String, dynamic>>>(
          stream: ReminderService.watchReminders(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            if (snapshot.hasError) {
              return const Center(child: Text('Unable to load reminders'));
            }

            final List<Map<String, dynamic>> reminders = snapshot.data ?? [];

            final int completedCount = reminders
                .where((reminder) => reminder['isCompleted'] as bool? ?? false)
                .length;

            final int pendingCount = reminders.length - completedCount;

            return ListView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 100),
              children: [
                Text('MY REMINDERS', style: AppTextStyles.sectionTitle),

                const SizedBox(height: 8),

                const Text(
                  'Only reminders you create are shown here. Device notifications are scheduled from these real reminder records.',
                ),

                const SizedBox(height: 20),

                Row(
                  children: [
                    Expanded(
                      child: Card(
                        elevation: 0,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            children: [
                              Text(
                                '$pendingCount',
                                style: Theme.of(
                                  context,
                                ).textTheme.headlineMedium,
                              ),
                              const Text('Pending'),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Card(
                        elevation: 0,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            children: [
                              Text(
                                '$completedCount',
                                style: Theme.of(
                                  context,
                                ).textTheme.headlineMedium,
                              ),
                              const Text('Completed'),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('REMINDERS', style: AppTextStyles.smallTitle),
                    TextButton.icon(
                      onPressed: () {
                        clearCompleted(reminders);
                      },
                      icon: const Icon(Icons.cleaning_services_rounded),
                      label: const Text('Clear Done'),
                    ),
                  ],
                ),

                const SizedBox(height: 8),

                if (reminders.isEmpty)
                  const Card(
                    elevation: 0,
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Column(
                        children: [
                          Icon(Icons.notifications_none_rounded, size: 42),
                          SizedBox(height: 12),
                          Text(
                            'No reminders yet',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Tap Add Reminder to create your first notification.',
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ...reminders.map((reminder) {
                    final String title =
                        reminder['title'] as String? ?? 'Reminder';

                    final String type = reminder['type'] as String? ?? 'custom';

                    final bool isCompleted =
                        reminder['isCompleted'] as bool? ?? false;

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Card(
                        elevation: 0,
                        child: ListTile(
                          leading: Checkbox(
                            value: isCompleted,
                            onChanged: (bool? value) {
                              toggleCompleted(reminder, value ?? false);
                            },
                          ),
                          title: Text(
                            title,
                            style: TextStyle(
                              decoration: isCompleted
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                          subtitle: Text(
                            '${readableType(type)} • ${formatReminderDate(reminder['date'])}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Edit reminder',
                                onPressed: () {
                                  showReminderDialog(reminder: reminder);
                                },
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                tooltip: 'Delete reminder',
                                onPressed: () {
                                  deleteReminder(reminder);
                                },
                                icon: const Icon(Icons.delete_outline_rounded),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            );
          },
        ),
      ),
    );
  }
}
