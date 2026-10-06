import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vedic_dharma/screens/onboarding_screen.dart';
import 'package:vedic_dharma/screens/login_screen.dart';
import 'package:vedic_dharma/screens/register_screen.dart';
import 'package:vedic_dharma/screens/about_screen.dart';
import 'package:vedic_dharma/screens/privacy_screen.dart';
import 'package:vedic_dharma/services/app_settings_service.dart';
import 'package:vedic_dharma/services/prayer_item_resolver.dart';
import 'package:vedic_dharma/models/prayer_set.dart';
import 'package:vedic_dharma/models/mantra.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final loader = FontLoader('QAInter');
    loader.addFont(
      Future.value(
        ByteData.sublistView(
          await File('test/fixtures/Inter-Regular.ttf').readAsBytes(),
        ),
      ),
    );
    await loader.load();
  });
  Future<void> show(
    WidgetTester tester,
    Widget page, {
    Size size = const Size(1000, 900),
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'QAInter'),
        home: page,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Onboarding moves through all pages and reaches login', (
    tester,
  ) async {
    await show(tester, const OnboardingScreen());
    expect(find.text('Daily Wisdom'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Learn Through Audio'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Ask VedaBot'), findsOneWidget);
    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Login rejects empty fields before contacting Firebase', (
    tester,
  ) async {
    await show(tester, const LoginScreen());
    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();
    expect(find.text('Please enter your email address'), findsOneWidget);
    expect(find.text('Please enter your password'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Login rejects malformed email and short password', (
    tester,
  ) async {
    await show(tester, const LoginScreen());
    await tester.enterText(find.byType(TextFormField).at(0), 'invalid');
    await tester.enterText(find.byType(TextFormField).at(1), '123');
    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();
    expect(find.text('Please enter a valid email address'), findsOneWidget);
    expect(
      find.text('Password must contain at least 6 characters'),
      findsOneWidget,
    );
  });
  testWidgets('Login password visibility toggles', (tester) async {
    await show(tester, const LoginScreen());
    expect(
      tester.widget<EditableText>(find.byType(EditableText).at(1)).obscureText,
      isTrue,
    );
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(
      tester.widget<EditableText>(find.byType(EditableText).at(1)).obscureText,
      isFalse,
    );
  });
  testWidgets('Password reset requires email without sending a message', (
    tester,
  ) async {
    await show(tester, const LoginScreen());
    await tester.tap(find.text('Forgot Password?'));
    await tester.pump();
    expect(find.text('Enter your email address first'), findsOneWidget);
  });
  testWidgets('Login opens registration and back returns to login', (
    tester,
  ) async {
    await show(tester, const LoginScreen());
    await tester.ensureVisible(find.text('Register'));
    await tester.tap(find.text('Register'));
    await tester.pumpAndSettle();
    expect(find.byType(RegisterScreen), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
  });
  testWidgets('Registration validates all empty fields', (tester) async {
    await show(tester, const RegisterScreen());
    await tester.tap(find.widgetWithText(FilledButton, 'Create Account'));
    await tester.pumpAndSettle();
    for (final text in [
      'Please enter your full name',
      'Please enter your email address',
      'Please enter your password',
      'Please confirm your password',
    ]) {
      expect(find.text(text), findsOneWidget);
    }
  });
  testWidgets(
    'Registration rejects mismatched passwords without creating account',
    (tester) async {
      await show(tester, const RegisterScreen());
      for (final entry in [
        'QA User',
        'qa@example.com',
        'local-test-only',
        'different',
      ].asMap().entries) {
        await tester.enterText(
          find.byType(TextFormField).at(entry.key),
          entry.value,
        );
      }
      await tester.tap(find.widgetWithText(FilledButton, 'Create Account'));
      await tester.pumpAndSettle();
      expect(find.text('Passwords do not match'), findsOneWidget);
    },
  );
  for (final entry in <String, Widget>{
    'login': const LoginScreen(),
    'registration': const RegisterScreen(),
    'onboarding': const OnboardingScreen(),
    'about': const AboutScreen(),
    'privacy': const PrivacyScreen(),
  }.entries) {
    testWidgets('${entry.key} fits a 375x667 viewport', (tester) async {
      await show(tester, entry.value, size: const Size(375, 667));
      expect(tester.takeException(), isNull);
    });
  }
  group('Local settings with isolated in-memory storage', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));
    test('Fresh settings use safe defaults', () async {
      expect(await AppSettingsService.loadThemeMode(), ThemeMode.system);
      expect(
        await AppSettingsService.loadLanguagePreference(),
        AppLanguagePreference.english,
      );
      expect(await AppSettingsService.loadGuidedAutoplay(), isFalse);
      expect(
        await AppSettingsService.loadInstructionAudioLanguage(),
        InstructionAudioLanguage.english,
      );
    });
    test('All theme and language options persist', () async {
      for (final mode in ThemeMode.values) {
        await AppSettingsService.saveThemeMode(mode);
        expect(await AppSettingsService.loadThemeMode(), mode);
      }
      for (final language in AppLanguagePreference.values) {
        await AppSettingsService.saveLanguagePreference(language);
        expect(await AppSettingsService.loadLanguagePreference(), language);
      }
      await AppSettingsService.saveGuidedAutoplay(true);
      expect(await AppSettingsService.loadGuidedAutoplay(), isTrue);
      await AppSettingsService.saveInstructionAudioLanguage(
        InstructionAudioLanguage.hindi,
      );
      expect(
        await AppSettingsService.loadInstructionAudioLanguage(),
        InstructionAudioLanguage.hindi,
      );
    });
    test(
      'Reset restores defaults and preserves unrelated stored data',
      () async {
        SharedPreferences.setMockInitialValues({
          'themeMode': 'dark',
          'languagePreference': 'hindi',
          'guidedAutoplay': true,
          'instructionAudioLanguage': 'hindi',
          'unrelated': 'keep',
        });
        await AppSettingsService.resetPreferences();
        expect(await AppSettingsService.loadThemeMode(), ThemeMode.system);
        expect(
          await AppSettingsService.loadLanguagePreference(),
          AppLanguagePreference.english,
        );
        expect(await AppSettingsService.loadGuidedAutoplay(), isFalse);
        expect(
          await AppSettingsService.loadInstructionAudioLanguage(),
          InstructionAudioLanguage.english,
        );
        expect(
          (await SharedPreferences.getInstance()).getString('unrelated'),
          'keep',
        );
      },
    );
  });
  test('Legacy prayer sets retain mantra order', () {
    final set = PrayerSet.fromMap('legacy', {
      'mantraIds': ['a', 'b'],
    });
    expect(set.items.map((i) => i.id), ['a', 'b']);
    expect(set.items.every((i) => i.type == 'mantra'), isTrue);
  });
  test('Prayer timing rejects unsafe imported ranges', () {
    final set = PrayerSet.fromMap('timing', {
      'transitionDelaySeconds': -10,
      'textStepDurationSeconds': 10000,
    });
    expect(set.transitionDelaySeconds, 0);
    expect(set.textStepDurationSeconds, 300);
  });
  test('Instruction and unsupported steps resolve without Firebase', () async {
    final steps = await PrayerItemResolver.resolvePrayerSetItems([
      const PrayerSetItem(
        type: 'instruction',
        id: '',
        instruction: ' Breathe slowly ',
      ),
      const PrayerSetItem(type: 'unknown', id: '', instruction: ''),
    ], preloadAudio: false);
    expect(steps.first.primaryText, 'Breathe slowly');
    expect(steps.first.isInstruction, isTrue);
    expect(
      steps.last.unavailableMessage,
      'Unsupported prayer item type: unknown',
    );
  });
  test(
    'Untitled mantra displays first meaningful verse without changing title',
    () {
      final mantra = Mantra.fromMap('verse', {
        'sanskritText': '\n  ॐ शान्तिः \n next line',
      });
      expect(mantra.displayTitle, 'ॐ शान्तिः');
      expect(mantra.title, isEmpty);
    },
  );
}
