# Play Console Accessibility Service Disclosure (FocusMeme)

Use this text for the **Prominent Disclosure** and **Google Play Console → App content → Accessibility API** declaration (covering `android:canRetrieveWindowContent="true"`):

## Core Purpose
FocusMeme is a digital-wellbeing and study-focus app. It uses Android's `AccessibilityService` API solely to:
1. Detect when a user opens an app that has exceeded its user-configured daily usage limit or is blocked during an active Pomodoro focus session, so FocusMeme can close the app and display a reminder meme.
2. Optionally display a non-blocking, non-touchable 5–8 second farewell meme strip when the user opens the system uninstall confirmation dialog for FocusMeme.

## Use of `canRetrieveWindowContent="true"`
- Window content (`rootInActiveWindow`) is inspected **strictly in memory and only while a known system package installer or home launcher uninstall sheet is in the foreground**, solely to check whether the uninstall dialog is for FocusMeme itself.
- FocusMeme **never** stores, logs, collects, or transmits window content, screen text, keystrokes, passwords, or personal data.
- FocusMeme **never** blocks, cancels, presses Home on, or intercepts taps on the system uninstall confirmation or cancel buttons.
- Users can disable the uninstall farewell meme at any time in **Settings → Uninstall farewell meme**.
