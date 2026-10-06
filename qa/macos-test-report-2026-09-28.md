# Vedic Dharma macOS QA — 28 September 2026

Result: the app builds, signs, starts, and supports the tested reading/navigation flows. This is a broad smoke test, not a certification that every feature works. Two functional issues were confirmed.

## Confirmed issues

1. **VedaBot cannot answer.** The built-in “What can you do?” prompt returned: “I could not reach the VedaBot service right now. Please make sure the local VedaBot server is running and try again.” `lib/services/vedabot_service.dart:14` defaults to `http://127.0.0.1:8000`; a direct local connectivity check failed with `curl: (7) Failed to connect to 127.0.0.1 port 8000`. The server must be started, or the app built with a reachable VEDABOT_BASE_URL. One test question was added to the existing signed-in VedaBot conversation; it was not deleted.
2. **Calendar labels past events as upcoming.** On September 28, the “UPCOMING FESTIVALS AND REMINDERS” section included Guru Purnima dated September 25, 2026. The detail page confirmed that date. `lib/screens/festival_calendar_screen.dart:220` requests the entire visible month, and line 335 labels that list upcoming. Filter past dates or label it “Festivals this month.” This is a display/filtering issue; no claim about the correctness of the stored festival date itself was tested.

## Automated checks

- Previous clean, dependency restore, macOS release build, and deep/strict Apple Development signature verification passed.
- macOS release launch rebuilt successfully during this QA session.
- Added `test/app_behavior_test.dart` with 20 meaningful tests. Together with the two existing tests, all **22 passed**.
- Tested onboarding through login; empty and malformed login input; password visibility; missing-email reset validation without sending mail; navigation to registration and back; empty registration and mismatched passwords without creating an account; 375x667 rendering of onboarding/login/registration/about/privacy; isolated settings defaults/persistence/reset; legacy prayer data order; timing bounds; instruction/unsupported prayer steps; untitled mantra fallback.
- Existing PDF test verifies the bundled 161-page PDF.
- `dart analyze lib test`: **No issues found**.
- Initial narrow-layout failures used Flutter's artificial test font. Rerunning with the app's cached Inter font passed. Those are not confirmed app layout bugs. The font is saved under `test/fixtures/Inter-Regular.ttf` for repeatable tests.

## Live checks passed

- A single macOS app instance starts and restores the existing Google-authenticated session.
- Home and main navigation load; Firestore-backed mantra list and a mantra detail page show Sanskrit, transliteration, English, and source.
- Bhajan Library renders its empty state.
- Pronunciation practice opens, lists mantras, and displays the selected Gayatri verse.
- Calendar and festival detail load.
- Vedic Library lists the four Vedas and bundled book; Sandhya and Hawan opens and visibly renders PDF pages.
- Profile, saved resource listing, offline empty state, and Learning Progress load. Progress reports two saved mantras, zero saved bhajans, zero offline resources, and one personal prayer set.
- Prayer Sets lists personal and official sets. Morning Prayer opens, presents mode selection, and Book Mode resolves the stored mantra group into readable verses.

## Content gaps and unverified areas

Home has no featured daily mantra; Bhajan Library is empty; no additional uploaded PDFs or offline downloads were listed. These are observed content states, not necessarily software bugs.

Not verified end to end: new login/Google OAuth/account creation/password-reset delivery; recording/microphone access; successful reference-audio playback; guided and auto-guided audio progression; notification permission and scheduled delivery; creation/deletion/upload/admin mutations; bookmark/download writes and disconnected operation; search success (automation text entry was unreliable); Android/iOS device behavior; all screen sizes/accessibility modes. No credentials were requested and no account/admin records were deliberately edited.

## Test-environment incident

Launching a second copy while the first owned Firestore's cache caused an uncaught native exception: `FIRESTORE INTERNAL ASSERTION FAILED: Failed to open DB ... LevelDB error: IO error: lock .../main/LOCK: Resource temporarily unavailable (expected created.ok())`.

The duplicate test processes were stopped without deleting the database. Relaunching one instance succeeded, and its captured log showed no further runtime exceptions during the tested flows. This incident does not demonstrate a normal single-instance startup failure.

## Files and logs

Application source and signing configuration were not edited during this QA. Added test source, font fixture, and this report.

Logs are in `signing-backups/20260928-183025/`: `expanded-tests-real-font.log`, `analyze-expanded.log`, `runtime-test.log` (duplicate-instance failure), and `runtime-single-instance.log` (successful single instance). The earlier project configuration backup remains there.
