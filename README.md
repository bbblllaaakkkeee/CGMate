<div align="center">
  <img src="CGMate/cgmate-icon.icon/Assets/newicon-image.png" alt="CGMate App Icon" width="110" />
  <h1>CGMate</h1>
  <p><strong>A Liquid Glass iOS &amp; watchOS companion for Nightscout / Tidepool &amp; DIY AID apps (Trio, Loop, iAPS)</strong></p>

  <p>
    <img src="https://img.shields.io/badge/Platform-iOS%20%7C%20watchOS-blue?style=flat-square" alt="Platform" />
    <img src="https://img.shields.io/badge/UI-SwiftUI%20Liquid%20Glass-indigo?style=flat-square" alt="SwiftUI Liquid Glass" />
    <img src="https://img.shields.io/badge/Handoff-Trio%20%7C%20Loop%20%7C%20iAPS-10b981?style=flat-square" alt="AID Handoff" />
    <img src="https://img.shields.io/badge/Built%20with-Google%20Antigravity-f59e0b?style=flat-square" alt="Built with Google Antigravity" />
  </p>
</div>

<p align="center">
  <img src="docs/preview-ui.svg" alt="CGMate UI Preview" width="100%" />
</p>

> [!CAUTION]
> **Not Medical Advice &amp; AI-Assisted Project**
> - **Not Medical Advice**: CGMate is a personal diabetes data visualization and carb-estimation companion. It **does not** calculate or deliver insulin. Always verify all carb/macro estimates and insulin dosing decisions inside your pump or AID app (Trio, Loop, iAPS) and consult your healthcare team before making therapy changes.
> - **Built with AI (Google Antigravity)**: Portions of this app, its UI, and its meal/coach integrations were built and iterated with **Google Antigravity** (AI coding assistant). AI-generated code and AI food/coach estimates **can make mistakes**—review and test thoroughly on a spare device before relying on it day-to-day.

---

## Features

- **Home &amp; Live Glucose**: Current BG, trend arrow, full-width 4-hour sparkline, TIR ring, and customizable stat cards.
- **Live Activity &amp; Dynamic Island**: Real-time BG + trend arrow and Time in Range % on your Lock Screen and Dynamic Island.
- **Switchable Middle Tab (`Fuel &amp; Chat`)**:
  - 4 selectable Liquid Glass layouts in **Options → CGMate+ &amp; Trio Handoff → Middle Tab Layout** (*Fuel &amp; Chat*, *Ask CGMate*, *Plate &amp; Chat*, *Trio Co-Pilot*, or *Classic Messages*).
  - AI photo carb estimation, barcode scanning (OpenFoodFacts / USDA), saved Meal Library, and **Nearby Restaurant Recall** (`MapKit`).
  - Swipe left (red **Clear**) on any conversation to move it to **Recently Cleared** with swipe-to-restore.
- **Coach Sessions**: Multi-session AI diabetes coach with therapy change tracking, health/exercise event tags, and before/after TIR comparisons.
- **CGMate+ Home Cards** (all toggleable in **Options → CGMate+ &amp; Trio Handoff**):
  - Pre-Bolus Countdown Banner
  - Hypo / Rescue Carb Advisor
  - 2-Hour Meal Check-In
  - Pump Site &amp; CGM Sensor Age Tracker
  - 1-Tap Exercise &amp; Stress Chips
  - 7-Day Endo Snapshot Card (shareable)
- **DIY Insulin App Handoff**: Copies estimated carbs to your clipboard (or writes macros to a shared App Group for 1-tap auto-fill in Trio) and opens Trio, Loop, iAPS, Tai, or a custom URL scheme.
- **Apple Watch &amp; Widgets**: StandBy, Home Screen, and Watch complications.

## Building in Xcode

1. Open `CGMate.xcodeproj` in Xcode.
2. Under **Signing &amp; Capabilities** for each target (`CGMate`, `CGMateWidgetExtension`, `CGMateWatch`, `CGMateWatchWidgetExtension`), select your own **Apple Developer Team** with **Automatically manage signing** enabled.
3. *(Optional)* For shared App Group auto-fill with Trio, update the Trio App Group ID in `CGMate/CGMate.entitlements` and `CGMate/TrioHandoff.swift` to match your own Apple Developer Team ID (`group.org.nightscout.<YOUR_TEAM_ID>.trio.trio-app-group`). Without that, clipboard handoff still works out of the box.
4. Build &amp; run onto your iPhone. All Nightscout URLs and AI API keys are entered in-app and stored locally on-device in the iOS Keychain / UserDefaults.
