import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:vedic_dharma/screens/saved_resources_screen.dart';
import 'package:vedic_dharma/theme/app_text_styles.dart';
import 'package:vedic_dharma/screens/settings_screen.dart';
import 'package:vedic_dharma/screens/admin/admin_panel_screen.dart';
import 'package:vedic_dharma/screens/prayer_sets_screen.dart';
import 'package:vedic_dharma/services/user_role_service.dart';
import 'package:vedic_dharma/screens/learning_progress_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  // Builds one tappable profile menu row
  Widget buildProfileTile({
    required IconData icon,
    required String title,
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
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }

  // Confirms before signing out so the user does not leave accidentally.
  Future<void> confirmSignOut(BuildContext context) async {
    final bool? shouldSignOut = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Sign Out?'),
          content: const Text('Are you sure you want to sign out?'),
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
              child: const Text('Sign Out'),
            ),
          ],
        );
      },
    );

    if (shouldSignOut != true) {
      return;
    }

    await FirebaseAuth.instance.signOut();
  }

  // Lets the user update the display name stored in Firebase Auth.
  Future<void> showEditNameDialog(BuildContext context) async {
    final User? user = FirebaseAuth.instance.currentUser;
    final nameController = TextEditingController(text: user?.displayName ?? '');

    final bool? shouldSave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Edit Name'),
          content: TextField(
            controller: nameController,
            decoration: const InputDecoration(
              labelText: 'Display Name',
              border: OutlineInputBorder(),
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
              child: const Text('Save'),
            ),
          ],
        );
      },
    );

    if (shouldSave != true) {
      nameController.dispose();
      return;
    }

    final String newName = nameController.text.trim();
    nameController.dispose();

    if (newName.isEmpty) {
      if (!context.mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Name cannot be empty')));
      return;
    }

    await user?.updateDisplayName(newName);

    if (!context.mounted) return;

    setState(() {});

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Name updated')));
  }

  @override
  Widget build(BuildContext context) {
    final User? user = FirebaseAuth.instance.currentUser;
    final String displayName = user?.displayName ?? 'Vedic Learner';
    final String email = user?.email ?? 'No email';
    final String signInProvider = user?.providerData.isNotEmpty == true
        ? user!.providerData.first.providerId
        : 'unknown';

    final String signInLabel = signInProvider == 'google.com'
        ? 'Signed in with Google'
        : signInProvider == 'password'
        ? 'Signed in with Email'
        : 'Signed in securely';
    final bool isEmailVerified = user?.emailVerified ?? false;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ListView(
            children: [
              Text('MY PROFILE', style: AppTextStyles.sectionTitle),

              const SizedBox(height: 24),

              const CircleAvatar(
                radius: 36,
                child: Icon(Icons.person_rounded, size: 36),
              ),

              const SizedBox(height: 16),

              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      displayName,
                      style: AppTextStyles.smallTitle,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  IconButton(
                    onPressed: () {
                      showEditNameDialog(context);
                    },
                    icon: const Icon(Icons.edit_outlined),
                    tooltip: 'Edit name',
                  ),
                ],
              ),

              const SizedBox(height: 4),

              Center(child: Text(email)),

              const SizedBox(height: 4),

              Center(
                child: Text(
                  signInLabel,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),

              const SizedBox(height: 4),

              Center(
                child: Chip(
                  avatar: Icon(
                    isEmailVerified
                        ? Icons.verified_rounded
                        : Icons.warning_amber_rounded,
                    size: 18,
                  ),
                  label: Text(
                    isEmailVerified ? 'Email verified' : 'Email not verified',
                  ),
                ),
              ),
              if (!isEmailVerified && user != null) ...[
                const SizedBox(height: 8),

                TextButton.icon(
                  onPressed: () async {
                    await user.sendEmailVerification();

                    if (!context.mounted) return;

                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Verification email sent')),
                    );
                  },
                  icon: const Icon(Icons.mark_email_read_outlined),
                  label: const Text('Send verification email'),
                ),
              ],

              const SizedBox(height: 8),

              StreamBuilder<bool>(
                stream: UserRoleService.watchIsAdmin(),
                builder: (context, snapshot) {
                  final bool isAdmin = snapshot.data ?? false;

                  return Center(
                    child: Chip(
                      avatar: Icon(
                        isAdmin
                            ? Icons.admin_panel_settings_rounded
                            : Icons.local_fire_department_rounded,
                        size: 18,
                      ),
                      label: Text(isAdmin ? 'Admin' : 'Vedic Dharma Member'),
                    ),
                  );
                },
              ),

              const SizedBox(height: 24),

              buildProfileTile(
                icon: Icons.bookmark_rounded,
                title: 'Saved Resources',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const SavedResourcesScreen(),
                    ),
                  );
                },
              ),

              buildProfileTile(
                icon: Icons.auto_stories_rounded,
                title: 'My Prayer Sets',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const PrayerSetsScreen(),
                    ),
                  );
                },
              ),

              buildProfileTile(
                icon: Icons.trending_up_rounded,
                title: 'Learning Progress',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const LearningProgressScreen(),
                    ),
                  );
                },
              ),

              buildProfileTile(
                icon: Icons.settings_rounded,
                title: 'Settings',
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const SettingsScreen(),
                    ),
                  );
                },
              ),

              StreamBuilder<bool>(
                stream: UserRoleService.watchIsAdmin(),
                builder: (context, snapshot) {
                  final bool isAdmin = snapshot.data ?? false;

                  if (!isAdmin) {
                    return const SizedBox.shrink();
                  }

                  return buildProfileTile(
                    icon: Icons.admin_panel_settings_rounded,
                    title: 'Admin Panel',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const AdminPanelScreen(),
                        ),
                      );
                    },
                  );
                },
              ),

              const SizedBox(height: 12),

              FilledButton.icon(
                onPressed: () {
                  confirmSignOut(context);
                },
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Sign out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
