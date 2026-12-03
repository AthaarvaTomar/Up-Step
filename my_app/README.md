# FocusMeme

An Android-first digital-wellbeing app built with **Flutter** and **Kotlin** that combines Pomodoro study sessions, per-app daily usage limits, and meme-based reminders when you open a blocked app.

## Features

- **Per-app daily limits & strict focus blocking:** Set daily minute caps or focus-only blocks. Lowering a limit applies immediately; raising or removing it takes effect at the next midnight.
- **Pomodoro study sessions:** Configurable focus/break/cycle schedules derived from absolute timestamps so enforcement continues even if the app is closed.
- **Low-battery Clock mode:** Pure-black, minute-updating full-screen timer with wake lock and periodic burn-in shift.
- **Native Android blocker:** `AccessibilityService` + `UsageStatsManager` enforce limits locally without needing network access at block time.
- **Sectioned meme sync:** Downloads memes from Firebase Storage by section (`limit_hit`, `strict_session`, `late_night`, `repeat_offender`, `uninstall_attempt`, `general`) with Wi-Fi-only sync and a 100 MB cache cap.
- **Daily stats & streak:** Tracks per-app usage, block counts, focus minutes by subject, and daily streaks, with optional Google account linking.

## Tech Stack

- **Flutter:** Riverpod, GoRouter, Material 3
- **Android (Kotlin):** `AccessibilityService`, `MethodChannel`, `VideoView` / `ImageDecoder`
- **Firebase:** Anonymous Auth + Google Sign-In linking, Cloud Firestore, Firebase Storage

## Getting Started

1. **Install dependencies:**
   ```bash
   cd my_app
   flutter pub get
   ```
2. **Configure Firebase:**
   Run `flutterfire configure` (or add your `google-services.json` under `my_app/android/app/`) and enable Anonymous Auth, Google Sign-In, Cloud Firestore, and Firebase Storage in the Firebase Console.
3. **Run on an Android device:**
   ```bash
   flutter run
   ```
   *(Enable Accessibility Service and Usage Access in **Settings → Permissions & setup** on a physical Android device.)*
4. **Run tests:**
   ```bash
   flutter test
   ```

## Project Structure

- `my_app/lib/` — Flutter UI, Riverpod providers, sync services, and `MethodChannel` bridge
- `my_app/android/app/src/main/kotlin/` — Native `AccessibilityService`, usage tracking, and meme overlay
- `my_app/test/` — Unit and widget tests
