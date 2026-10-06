import 'package:flutter/material.dart';
import 'package:vedic_dharma/services/reminder_service.dart';
import 'package:vedic_dharma/services/notification_service.dart';

class FestivalDetailScreen extends StatefulWidget {
  const FestivalDetailScreen({
    super.key,
    required this.title,
    required this.date,
    required this.festivalDate,
    required this.description,
    required this.preparationNotes,
  });

  final String title;
  final String date;
  final DateTime festivalDate;
  final String description;
  final String preparationNotes;

  @override
  State<FestivalDetailScreen> createState() => _FestivalDetailScreenState();
}

class _FestivalDetailScreenState extends State<FestivalDetailScreen> {
  String reminderTiming = 'On the day';

  // Builds one festival detail card.
  Widget buildInfoCard({
    required IconData icon,
    required String title,
    required String content,
  }) {
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(content),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              widget.title,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 8),

            Text(widget.date),

            const SizedBox(height: 20),

            buildInfoCard(
              icon: Icons.info_outline_rounded,
              title: 'MEANING',
              content: widget.description,
            ),

            buildInfoCard(
              icon: Icons.checklist_rounded,
              title: 'PREPARATION',
              content: widget.preparationNotes,
            ),

            const SizedBox(height: 16),

            DropdownButtonFormField<String>(
              initialValue: reminderTiming,
              decoration: const InputDecoration(
                labelText: 'Reminder Time',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'On the day',
                  child: Text('On the day'),
                ),
                DropdownMenuItem(
                  value: '1 day before',
                  child: Text('1 day before'),
                ),
                DropdownMenuItem(
                  value: '1 week before',
                  child: Text('1 week before'),
                ),
              ],
              onChanged: (String? value) {
                if (value == null) return;

                setState(() {
                  reminderTiming = value;
                });
              },
            ),

            const SizedBox(height: 16),

            FilledButton.icon(
              onPressed: saveFestivalReminder,
              icon: const Icon(Icons.notifications_active_rounded),
              label: const Text('Save Reminder'),
            ),
          ],
        ),
      ),
    );
  }

  // Saves a festival reminder in Firebase and schedules a real device notification.
  Future<void> saveFestivalReminder() async {
    DateTime reminderDate = DateTime(
      widget.festivalDate.year,
      widget.festivalDate.month,
      widget.festivalDate.day,
      9,
    );

    if (reminderTiming == '1 day before') {
      reminderDate = reminderDate.subtract(const Duration(days: 1));
    }

    if (reminderTiming == '1 week before') {
      reminderDate = reminderDate.subtract(const Duration(days: 7));
    }

    await ReminderService.saveReminder(
      title: widget.title,
      date: reminderDate,
      type: 'festival',
    );

    final int notificationId = '${widget.title}-$reminderTiming'.hashCode.abs();

    if (reminderDate.isAfter(DateTime.now())) {
      await NotificationService.scheduleReminder(
        id: notificationId,
        title: widget.title,
        body: 'Festival reminder for ${widget.title}',
        scheduledDate: reminderDate,
        payload: 'festival:${widget.title}',
      );
    }

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Reminder saved for $reminderTiming')),
    );
  }
}
