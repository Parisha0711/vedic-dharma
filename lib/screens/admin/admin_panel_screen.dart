import 'package:flutter/material.dart';
import 'package:vedic_dharma/screens/admin/manage_prayer_sets_screen.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';
import 'package:vedic_dharma/screens/admin/manage_mantras_screen.dart';
import 'package:vedic_dharma/screens/admin/manage_bhajans_screen.dart';
import 'package:vedic_dharma/services/user_role_service.dart';
import 'package:vedic_dharma/screens/admin/manage_festivals_screen.dart';
import 'package:vedic_dharma/screens/admin/manage_resources_screen.dart';

class AdminPanelScreen extends StatelessWidget {
  const AdminPanelScreen({super.key});

  // Build admin tile helper
  Widget buildAdminTile({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 0,
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Theme.of(
            context,
          ).colorScheme.primary.withValues(alpha: 0.12),
          child: Icon(icon),
        ),
        title: Text(title),
        subtitle: Text(subtitle),
        onTap: onTap,
        trailing: const Icon(Icons.chevron_right_rounded),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Admin Panel')),

      body: StreamBuilder<bool>(
        // Watches Firebase to check whether the signed-in user is an admin.
        stream: UserRoleService.watchIsAdmin(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final bool isAdmin = snapshot.data ?? false;

          if (!isAdmin) {
            return SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.lock_outline_rounded, size: 48),
                      const SizedBox(height: 16),
                      const Text(
                        'Admin access required',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'This area is only available to approved admins.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: () {
                          Navigator.pop(context);
                        },
                        child: const Text('Go Back'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          return SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text('ADMIN PANEL', style: AppTextStyles.sectionTitle),

                const SizedBox(height: 8),

                const Text(
                  'Content tools for adding and managing Vedic Dharma resources.',
                ),

                const SizedBox(height: 20),

                buildAdminTile(
                  context: context,
                  icon: Icons.list_alt_rounded,
                  title: 'Manage Mantras',
                  subtitle: 'View, edit, or delete mantras.',
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const ManageMantrasScreen(),
                      ),
                    );
                  },
                ),

                buildAdminTile(
                  context: context,
                  icon: Icons.queue_music_rounded,
                  title: 'Manage Bhajans',
                  subtitle: 'View, edit, or delete bhajan documents.',
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const ManageBhajansScreen(),
                      ),
                    );
                  },
                ),

                buildAdminTile(
                  context: context,
                  icon: Icons.auto_stories_rounded,
                  title: 'Manage Prayer Sets',
                  subtitle: 'Create and organize prayer sequences.',
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const ManagePrayerSetsScreen(),
                      ),
                    );
                  },
                ),

                buildAdminTile(
                  context: context,
                  icon: Icons.event_rounded,
                  title: 'Manage Festivals',
                  subtitle: 'Create and update calendar dates.',
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const ManageFestivalsScreen(),
                      ),
                    );
                  },
                ),

                buildAdminTile(
                  context: context,
                  icon: Icons.folder_copy_rounded,
                  title: 'Manage Resources',
                  subtitle:
                      'Manage PDFs, audio recordings and content imports.',
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const ManageResourcesScreen(),
                      ),
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
