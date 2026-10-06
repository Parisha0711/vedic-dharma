import 'package:vedic_dharma/main.dart';
import 'package:flutter/material.dart';
import 'package:vedic_dharma/screens/about_screen.dart';
import 'package:vedic_dharma/screens/privacy_screen.dart';
import 'package:vedic_dharma/screens/notifications_screen.dart';
import 'package:vedic_dharma/screens/saved_resources_screen.dart';
import 'package:vedic_dharma/services/app_settings_service.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  // Builds one settings row
  Widget buildSettingsTile({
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
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            buildSettingsTile(
              context: context,
              icon: Icons.dark_mode_rounded,
              title: 'Appearance',
              subtitle: 'Use system light or dark mode.',
              onTap: () {
                showModalBottomSheet(
                  context: context,
                  showDragHandle: true,
                  builder: (context) {
                    return SafeArea(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ListTile(
                            leading: const Icon(Icons.phone_iphone_rounded),
                            title: const Text('Use System Setting'),
                            trailing: appThemeMode.value == ThemeMode.system
                                ? const Icon(Icons.check_rounded)
                                : null,
                            onTap: () {
                              appThemeMode.value = ThemeMode.system;
                              AppSettingsService.saveThemeMode(
                                ThemeMode.system,
                              );
                              Navigator.pop(context);
                            },
                          ),
                          ListTile(
                            leading: const Icon(Icons.light_mode_rounded),
                            title: const Text('Light Mode'),
                            trailing: appThemeMode.value == ThemeMode.light
                                ? const Icon(Icons.check_rounded)
                                : null,
                            onTap: () {
                              appThemeMode.value = ThemeMode.light;
                              AppSettingsService.saveThemeMode(ThemeMode.light);
                              Navigator.pop(context);
                            },
                          ),
                          ListTile(
                            leading: const Icon(Icons.dark_mode_rounded),
                            title: const Text('Dark Mode'),
                            trailing: appThemeMode.value == ThemeMode.dark
                                ? const Icon(Icons.check_rounded)
                                : null,
                            onTap: () {
                              appThemeMode.value = ThemeMode.dark;
                              AppSettingsService.saveThemeMode(ThemeMode.dark);
                              Navigator.pop(context);
                            },
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),

            buildSettingsTile(
              context: context,
              icon: Icons.volume_up_rounded,
              title: 'Audio Preferences',
              subtitle: 'Set guided audio and instruction language.',
              onTap: () {
                showModalBottomSheet(
                  context: context,
                  showDragHandle: true,
                  builder: (context) {
                    return SafeArea(
                      child: StatefulBuilder(
                        builder: (context, setModalState) {
                          return Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SwitchListTile(
                                  value: guidedAutoplayPreference.value,
                                  title: const Text(
                                    'Autoplay guided prayer audio',
                                  ),
                                  subtitle: const Text(
                                    'Start full prayer-set audio automatically when selected.',
                                  ),
                                  onChanged: (bool value) {
                                    setModalState(() {
                                      guidedAutoplayPreference.value = value;
                                    });

                                    AppSettingsService.saveGuidedAutoplay(
                                      value,
                                    );
                                  },
                                ),

                                const Divider(),

                                ListTile(
                                  leading: const Icon(Icons.language_rounded),
                                  title: const Text(
                                    'Instruction Audio Language',
                                  ),
                                  subtitle: Text(
                                    instructionAudioLanguage.value ==
                                            InstructionAudioLanguage.hindi
                                        ? 'Hindi'
                                        : 'English',
                                  ),
                                ),

                                ListTile(
                                  leading: const Icon(
                                    Icons.record_voice_over_rounded,
                                  ),
                                  title: const Text('English'),
                                  trailing:
                                      instructionAudioLanguage.value ==
                                          InstructionAudioLanguage.english
                                      ? const Icon(Icons.check_rounded)
                                      : null,
                                  onTap: () {
                                    setModalState(() {
                                      instructionAudioLanguage.value =
                                          InstructionAudioLanguage.english;
                                    });

                                    AppSettingsService.saveInstructionAudioLanguage(
                                      InstructionAudioLanguage.english,
                                    );
                                  },
                                ),

                                ListTile(
                                  leading: const Icon(
                                    Icons.record_voice_over_rounded,
                                  ),
                                  title: const Text('Hindi'),
                                  trailing:
                                      instructionAudioLanguage.value ==
                                          InstructionAudioLanguage.hindi
                                      ? const Icon(Icons.check_rounded)
                                      : null,
                                  onTap: () {
                                    setModalState(() {
                                      instructionAudioLanguage.value =
                                          InstructionAudioLanguage.hindi;
                                    });

                                    AppSettingsService.saveInstructionAudioLanguage(
                                      InstructionAudioLanguage.hindi,
                                    );
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    );
                  },
                );
              },
            ),

            buildSettingsTile(
              context: context,
              icon: Icons.bookmarks_rounded,
              title: 'Saved & Offline',
              subtitle: 'Manage bookmarks and offline downloads.',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const SavedResourcesScreen(),
                  ),
                );
              },
            ),

            buildSettingsTile(
              context: context,
              icon: Icons.notifications_rounded,
              title: 'Notifications',
              subtitle: 'View personal reminders and app notifications.',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const NotificationsScreen(),
                  ),
                );
              },
            ),

            buildSettingsTile(
              context: context,
              icon: Icons.info_rounded,
              title: 'About Vedic Dharma',
              subtitle: 'App purpose, sources and credits.',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const AboutScreen()),
                );
              },
            ),

            buildSettingsTile(
              context: context,
              icon: Icons.privacy_tip_rounded,
              title: 'Privacy',
              subtitle: 'How your account and saved data are used.',
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const PrivacyScreen(),
                  ),
                );
              },
            ),

            const SizedBox(height: 12),

            OutlinedButton.icon(
              onPressed: () async {
                final bool? shouldReset = await showDialog<bool>(
                  context: context,
                  builder: (dialogContext) {
                    return AlertDialog(
                      title: const Text('Reset Preferences?'),
                      content: const Text(
                        'This will restore theme, language, and audio preferences to their defaults.',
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
                          child: const Text('Reset'),
                        ),
                      ],
                    );
                  },
                );

                if (shouldReset != true) {
                  return;
                }

                await AppSettingsService.resetPreferences();

                appThemeMode.value = ThemeMode.system;
                appLanguagePreference.value = AppLanguagePreference.english;
                guidedAutoplayPreference.value = false;
                instructionAudioLanguage.value =
                    InstructionAudioLanguage.english;

                if (!context.mounted) return;

                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Preferences reset')),
                );
              },
              icon: const Icon(Icons.restart_alt_rounded),
              label: const Text('Reset Preferences'),
            ),
          ],
        ),
      ),
    );
  }
}
