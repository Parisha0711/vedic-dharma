import 'package:flutter/material.dart';
import 'package:vedic_dharma/models/prayer_set.dart';
import 'package:vedic_dharma/services/prayer_item_resolver.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';

// A quiet reader for use during prayer. It intentionally has no detail links,
// audio buttons, translations, or explanation panels.
class PrayerBookModeScreen extends StatefulWidget {
  const PrayerBookModeScreen({super.key, required this.prayerSet});

  final PrayerSet prayerSet;

  @override
  State<PrayerBookModeScreen> createState() => _PrayerBookModeScreenState();
}

class _PrayerBookModeScreenState extends State<PrayerBookModeScreen> {
  late final Future<List<ResolvedPrayerStep>> _stepsFuture =
      PrayerItemResolver.resolvePrayerSetItems(
        widget.prayerSet.items,
        preloadAudio: false,
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.prayerSet.title)),
      body: SafeArea(
        child: FutureBuilder<List<ResolvedPrayerStep>>(
          future: _stepsFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Unable to open this prayer book: ${snapshot.error}',
                  ),
                ),
              );
            }

            final List<ResolvedPrayerStep> readableSteps =
                (snapshot.data ?? const <ResolvedPrayerStep>[])
                    // Book Mode shows only verses/lyrics. Instructions belong
                    // to Guided Mode, where the reader can pause on them.
                    .where((step) => !step.isInstruction)
                    .toList();

            if (readableSteps.isEmpty) {
              return const Center(
                child: Text('No readable verses in this prayer set'),
              );
            }

            return SelectionArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(24, 28, 24, 48),
                        itemCount: readableSteps.length,
                        itemBuilder: (context, index) {
                          final ResolvedPrayerStep step = readableSteps[index];
                          return _PrayerBookVerse(
                            step: step,
                            isFirst: index == 0,
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

class _PrayerBookVerse extends StatelessWidget {
  const _PrayerBookVerse({required this.step, required this.isFirst});

  final ResolvedPrayerStep step;
  final bool isFirst;

  @override
  Widget build(BuildContext context) {
    final Color muted = Theme.of(context).colorScheme.onSurfaceVariant;

    return Padding(
      padding: EdgeInsets.only(top: isFirst ? 0 : 28, bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (step.beginsGroup && step.groupTitle != null) ...[
            Text(step.groupTitle!, style: AppTextStyles.sectionTitle),
            const SizedBox(height: 16),
          ],
          // A blank database title means this verse is intentionally unheaded.
          if (step.storedTitle.isNotEmpty) ...[
            Text(step.storedTitle, style: AppTextStyles.smallTitle),
            const SizedBox(height: 12),
          ],
          if (step.primaryText.isNotEmpty)
            Text(
              step.primaryText,
              style: const TextStyle(fontSize: 20, height: 1.65),
            ),
          if (step.romanText.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              step.romanText,
              style: TextStyle(
                color: muted,
                fontSize: 16,
                fontStyle: FontStyle.italic,
                height: 1.55,
              ),
            ),
          ],
          if (step.primaryText.isEmpty && step.romanText.isEmpty)
            Text(
              step.unavailableMessage ?? 'Verse unavailable',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    );
  }
}
