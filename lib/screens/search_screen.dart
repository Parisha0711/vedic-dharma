import 'package:flutter/material.dart';
import 'package:vedic_dharma/models/bhajan.dart';
import 'package:vedic_dharma/models/festival.dart';
import 'package:vedic_dharma/models/mantra.dart';
import 'package:vedic_dharma/models/mantra_group.dart';
import 'package:vedic_dharma/models/pdf_resource.dart';
import 'package:vedic_dharma/models/prayer_set.dart';
import 'package:vedic_dharma/screens/bhajan_detail_screen.dart';
import 'package:vedic_dharma/screens/festival_detail_screen.dart';
import 'package:vedic_dharma/screens/mantra_detail_screen.dart';
import 'package:vedic_dharma/screens/mantra_group_detail_screen.dart';
import 'package:vedic_dharma/screens/pdf_resource_detail_screen.dart';
import 'package:vedic_dharma/screens/prayer_set_detail_screen.dart';
import 'package:vedic_dharma/services/bhajan_service.dart';
import 'package:vedic_dharma/services/festival_service.dart';
import 'package:vedic_dharma/services/mantra_group_service.dart';
import 'package:vedic_dharma/services/mantra_service.dart';
import 'package:vedic_dharma/services/pdf_resource_service.dart';
import 'package:vedic_dharma/services/prayer_set_service.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController searchController = TextEditingController();

  bool matchesAny(String query, List<String> values) {
    return values.any((value) => value.toLowerCase().contains(query));
  }

  String formatFestivalDate(Festival festival) {
    return '${festival.date.day}/${festival.date.month}/${festival.date.year}';
  }

  Widget buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(title, style: AppTextStyles.smallTitle),
    );
  }

  Widget buildResultTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 0,
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }

  Future<SearchData> loadSearchData() async {
    final results = await Future.wait([
      MantraService.watchMantras().first,
      BhajanService.watchBhajans().first,
      PrayerSetService.watchPrayerSets().first,
      MantraGroupService.watchMantraGroups().first,
      FestivalService.watchFestivals().first,
      PdfResourceService.watchPdfResources().first,
    ]);

    return SearchData(
      mantras: results[0] as List<Mantra>,
      bhajans: results[1] as List<Bhajan>,
      prayerSets: results[2] as List<PrayerSet>,
      mantraGroups: results[3] as List<MantraGroup>,
      festivals: results[4] as List<Festival>,
      pdfResources: results[5] as List<PdfResource>,
    );
  }

  Widget buildSearchResults(SearchData data) {
    final String searchText = searchController.text.trim().toLowerCase();

    if (searchText.isEmpty) {
      return const Center(
        child: Text(
          'Search by name, category, lyrics, translation, festival, or resource.',
        ),
      );
    }

    final List<Mantra> mantraResults = data.mantras.where((mantra) {
      return matchesAny(searchText, [
        mantra.displayTitle,
        mantra.sanskritText,
        mantra.romanTransliteration,
        mantra.hindiTranslation,
        mantra.englishTranslation,
        mantra.explanation,
        mantra.category,
        mantra.source,
        ...mantra.tags,
      ]);
    }).toList();

    final List<Bhajan> bhajanResults = data.bhajans.where((bhajan) {
      return matchesAny(searchText, [
        bhajan.title,
        bhajan.lyrics,
        bhajan.romanTransliteration,
        bhajan.hindiMeaning,
        bhajan.meaning,
        bhajan.category,
        bhajan.source,
        ...bhajan.tags,
      ]);
    }).toList();

    final List<PrayerSet> prayerSetResults = data.prayerSets.where((set) {
      return matchesAny(searchText, [
        set.title,
        set.description,
        set.category,
        ...set.items.map(
          (item) => '${item.type} ${item.id} ${item.instruction}',
        ),
      ]);
    }).toList();

    final List<MantraGroup> mantraGroupResults = data.mantraGroups.where((
      group,
    ) {
      return matchesAny(searchText, [
        group.title,
        group.description,
        group.category,
        ...group.mantraIds,
      ]);
    }).toList();

    final List<Festival> festivalResults = data.festivals.where((festival) {
      return matchesAny(searchText, [
        festival.title,
        festival.description,
        festival.preparationNotes,
        festival.category,
        formatFestivalDate(festival),
      ]);
    }).toList();

    final List<PdfResource> pdfResults = data.pdfResources.where((resource) {
      return matchesAny(searchText, [
        resource.title,
        resource.description,
        resource.category,
        resource.fileName,
        resource.source,
      ]);
    }).toList();

    final bool hasNoResults =
        mantraResults.isEmpty &&
        bhajanResults.isEmpty &&
        prayerSetResults.isEmpty &&
        mantraGroupResults.isEmpty &&
        festivalResults.isEmpty &&
        pdfResults.isEmpty;

    if (hasNoResults) {
      return const Center(child: Text('No results found'));
    }

    return ListView(
      children: [
        if (mantraResults.isNotEmpty) ...[
          buildSectionTitle('MANTRAS'),
          ...mantraResults.map((mantra) {
            return buildResultTile(
              icon: Icons.self_improvement_rounded,
              title: mantra.displayTitle,
              subtitle: mantra.category,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => MantraDetailScreen(mantra: mantra),
                  ),
                );
              },
            );
          }),
        ],

        if (bhajanResults.isNotEmpty) ...[
          buildSectionTitle('BHAJANS'),
          ...bhajanResults.map((bhajan) {
            return buildResultTile(
              icon: Icons.music_note_rounded,
              title: bhajan.title,
              subtitle: bhajan.category,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => BhajanDetailScreen(bhajan: bhajan),
                  ),
                );
              },
            );
          }),
        ],

        if (prayerSetResults.isNotEmpty) ...[
          buildSectionTitle('PRAYER SETS'),
          ...prayerSetResults.map((prayerSet) {
            return buildResultTile(
              icon: Icons.auto_stories_rounded,
              title: prayerSet.title,
              subtitle: prayerSet.category,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) =>
                        PrayerSetDetailScreen(prayerSet: prayerSet),
                  ),
                );
              },
            );
          }),
        ],

        if (mantraGroupResults.isNotEmpty) ...[
          buildSectionTitle('MANTRA GROUPS'),
          ...mantraGroupResults.map((group) {
            return buildResultTile(
              icon: Icons.folder_rounded,
              title: group.title,
              subtitle: '${group.category} • ${group.mantraIds.length} mantras',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => MantraGroupDetailScreen(group: group),
                  ),
                );
              },
            );
          }),
        ],

        if (festivalResults.isNotEmpty) ...[
          buildSectionTitle('FESTIVALS'),
          ...festivalResults.map((festival) {
            return buildResultTile(
              icon: Icons.event_rounded,
              title: festival.title,
              subtitle:
                  '${formatFestivalDate(festival)} • ${festival.category}',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => FestivalDetailScreen(
                      title: festival.title,
                      date: formatFestivalDate(festival),
                      festivalDate: festival.date,
                      description: festival.description,
                      preparationNotes: festival.preparationNotes,
                    ),
                  ),
                );
              },
            );
          }),
        ],

        if (pdfResults.isNotEmpty) ...[
          buildSectionTitle('PDF RESOURCES'),
          ...pdfResults.map((resource) {
            return buildResultTile(
              icon: Icons.picture_as_pdf_rounded,
              title: resource.title,
              subtitle: resource.category,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) =>
                        PdfResourceDetailScreen(resource: resource),
                  ),
                );
              },
            );
          }),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Search')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('SEARCH', style: AppTextStyles.sectionTitle),

              const SizedBox(height: 16),

              TextField(
                controller: searchController,
                onChanged: (value) {
                  setState(() {});
                },
                decoration: const InputDecoration(
                  hintText: 'Search the full Vedic Dharma library...',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),

              const SizedBox(height: 20),

              Expanded(
                child: FutureBuilder<SearchData>(
                  future: loadSearchData(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    if (snapshot.hasError || snapshot.data == null) {
                      return const Center(
                        child: Text('Unable to search the library'),
                      );
                    }

                    return buildSearchResults(snapshot.data!);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }
}

class SearchData {
  final List<Mantra> mantras;
  final List<Bhajan> bhajans;
  final List<PrayerSet> prayerSets;
  final List<MantraGroup> mantraGroups;
  final List<Festival> festivals;
  final List<PdfResource> pdfResources;

  const SearchData({
    required this.mantras,
    required this.bhajans,
    required this.prayerSets,
    required this.mantraGroups,
    required this.festivals,
    required this.pdfResources,
  });
}
