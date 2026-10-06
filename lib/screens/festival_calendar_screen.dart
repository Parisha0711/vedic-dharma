import 'package:flutter/material.dart';
import 'package:vedic_dharma/models/festival.dart';
import 'package:vedic_dharma/screens/festival_detail_screen.dart';
import 'package:vedic_dharma/services/festival_service.dart';
import 'package:vedic_dharma/services/reminder_service.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';

class FestivalCalendarScreen extends StatefulWidget {
  const FestivalCalendarScreen({super.key});

  @override
  State<FestivalCalendarScreen> createState() => _FestivalCalendarScreenState();
}

class _FestivalCalendarScreenState extends State<FestivalCalendarScreen> {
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
    VoidCallback? onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: day.isEmpty ? null : onTap,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isFestival ? Colors.orange.withValues(alpha: 0.18) : null,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          day,
          style: TextStyle(
            fontWeight: isFestival ? FontWeight.bold : FontWeight.normal,
            color: isFestival ? Colors.orange : null,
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
    final TextEditingController reminderTitleController =
        TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Add Reminder'),
          content: TextField(
            controller: reminderTitleController,
            decoration: const InputDecoration(
              labelText: 'Reminder Title',
              hintText: 'Prepare for hawan',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
              },
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final String reminderTitle = reminderTitleController.text
                    .trim();

                if (reminderTitle.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Reminder title cannot be empty'),
                    ),
                  );
                  return;
                }

                await ReminderService.saveReminder(
                  title: reminderTitle,
                  date: DateTime(visibleMonth.year, visibleMonth.month, day),
                );

                if (!context.mounted) return;

                Navigator.pop(context);

                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Reminder "$reminderTitle" saved')),
                );
              },
              child: const Text('Add Reminder'),
            ),
          ],
        );
      },
    );

    reminderTitleController.dispose();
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
                            for (int day = 1; day <= daysInVisibleMonth; day++)
                              buildCalendarDay(
                                day: day.toString(),
                                isFestival: festivals.any((festival) {
                                  return festival.date.year ==
                                          visibleMonth.year &&
                                      festival.date.month ==
                                          visibleMonth.month &&
                                      festival.date.day == day;
                                }),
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

                if (upcomingFestivals.isEmpty)
                  const Card(
                    elevation: 0,
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No upcoming festivals for this month.'),
                    ),
                  )
                else
                  for (final Festival festival in upcomingFestivals) ...[
                    buildFestivalCard(context: context, festival: festival),
                    const SizedBox(height: 12),
                  ],
              ],
            );
          },
        ),
      ),
    );
  }
}
