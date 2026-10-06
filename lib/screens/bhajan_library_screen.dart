import 'package:flutter/material.dart';
import 'package:vedic_dharma/models/bhajan.dart';
import 'package:vedic_dharma/services/bhajan_service.dart';
import 'package:vedic_dharma/screens/bhajan_detail_screen.dart';
import 'package:vedic_dharma/services/audio_player_service.dart';

class BhajanLibraryScreen extends StatelessWidget {
  const BhajanLibraryScreen({super.key});

  // Converts one Bhajan object into one visible card
  Widget buildBhajanCard(BuildContext context, Bhajan bhajan) {
    return Card(
      elevation: 0,
      child: ListTile(
        leading: const Icon(Icons.music_note_rounded),
        title: Text(bhajan.title),
        subtitle: Text(bhajan.category),
        trailing: IconButton(
          onPressed: () async {
            final String? audioUrl = bhajan.audioUrl;

            if (audioUrl == null || audioUrl.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Audio is not available yet')),
              );
              return;
            }

            await AudioPlayerService.playFromUrl(audioUrl);
          },
          icon: const Icon(Icons.play_arrow_rounded),
        ),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => BhajanDetailScreen(bhajan: bhajan),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bhajan Library')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: StreamBuilder(
                  stream: BhajanService.watchBhajans(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    if (snapshot.hasError) {
                      return const Center(child: Text('Unable to load bhajan'));
                    }

                    final List<Bhajan> bhajans = snapshot.data ?? [];

                    if (bhajans.isEmpty) {
                      return const Center(child: Text('No bhajans found'));
                    }

                    return ListView.separated(
                      itemCount: bhajans.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final Bhajan bhajan = bhajans[index];
                        return buildBhajanCard(context, bhajan);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
