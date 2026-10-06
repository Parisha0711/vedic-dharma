import 'package:vedic_dharma/screens/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:vedic_dharma/theme/app_colors.dart';
import 'package:flutter/cupertino.dart';
import 'package:vedic_dharma/screens/learn_screen.dart';
import 'package:vedic_dharma/screens/profile_screen.dart';
import 'package:vedic_dharma/screens/vedabot_screen.dart';

// Owns the four main signed-in sections and their shared navigation
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  // Tracks which main section is currently visible.
  int selectedIndex = 0;

  //Stores the four main navigation destinations
  final List<Widget> pages = const [
    HomeScreen(),
    LearnScreen(),
    VedaBotScreen(),
    ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Preserves each tab's state while displaying only selected tab.
      body: IndexedStack(index: selectedIndex, children: pages),
      // Provides persistent iOS-style navigation between main sections
      bottomNavigationBar: CupertinoTabBar(
        currentIndex: selectedIndex,
        onTap: (int newIndex) {
          setState(() {
            selectedIndex = newIndex;
          });
        },

        height: 58,
        activeColor: AppColors.saffron,
        inactiveColor: Theme.of(context).colorScheme.onSurfaceVariant,
        backgroundColor: Theme.of(
          context,
        ).colorScheme.surface.withValues(alpha: 0.94),
        border: Border(
          top: BorderSide(
            color: Theme.of(
              context,
            ).colorScheme.surface.withValues(alpha: 0.35),
          ),
        ),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.menu_book_rounded),
            label: 'Learn',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.auto_awesome_rounded),
            label: 'VedaBot',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_rounded),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
