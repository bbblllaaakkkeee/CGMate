# CGMate

An iOS & watchOS companion app for **Nightscout / Tidepool** and **DIY insulin dosing apps (Trio, Loop, iAPS)** — featuring a Liquid Glass UI, AI meal & barcode carb estimation, Coach sessions, Live Activities, and 1-tap carb handoff to Trio.

## Features

- **Home & Live Glucose**: Current BG, trend arrow, 4-hour sparkline, TIR ring, and customizable stat cards.
- **Live Activity & Dynamic Island**: Real-time BG + trend arrow and Time in Range % on your Lock Screen and Dynamic Island.
- **Fuel & Chat (Switchable Middle Tab)**:
  - 4 selectable Liquid Glass layouts in **Options → CGMate+ & Trio Handoff → Middle Tab Layout** (*Fuel & Chat*, *Ask CGMate*, *Plate & Chat*, *Trio Co-Pilot*, or *Classic Messages*).
  - Photo meal estimation, barcode scanning (OpenFoodFacts / USDA), saved Meal Library, and **Nearby Restaurant Recall** (`MapKit`).
  - Swipe-to-clear conversations with a **Recently Cleared** restore view.
- **Coach Sessions**: Multi-session AI diabetes coach with therapy change tracking, health/exercise event tags, and before/after TIR comparisons.
- **CGMate+ Home Cards** (all toggleable in **Options → CGMate+ & Trio Handoff**):
  - Pre-Bolus Countdown Banner
  - Hypo / Rescue Carb Advisor
  - 2-Hour Meal Check-In
  - Pump Site & CGM Sensor Age Tracker
  - 1-Tap Exercise & Stress Chips
  - 7-Day Endo Snapshot Card (shareable)
- **DIY Insulin App Handoff**: Copies estimated carbs to your clipboard (or writes macros to a shared App Group for 1-tap auto-fill in Trio) and opens Trio, Loop, iAPS, Tai, or a custom URL scheme.
- **Apple Watch & Widgets**: StandBy, Home Screen, and Watch complications.

## Building in Xcode

1. Open `CGMate.xcodeproj` in Xcode.
2. Under **Signing & Capabilities** for each target (`CGMate`, `CGMateWidgetExtension`, `CGMateWatch`, `CGMateWatchWidgetExtension`), select your own **Apple Developer Team** with **Automatically manage signing** enabled.
3. *(Optional)* If using shared App Group auto-fill with Trio, update the Trio App Group ID in `CGMate/CGMate.entitlements` and `CGMate/TrioHandoff.swift` to match your own Apple Developer Team ID (`group.org.nightscout.<YOUR_TEAM_ID>.trio.trio-app-group`). Without that, clipboard handoff still works out of the box.
4. Build & run onto your iPhone. All Nightscout URLs and AI API keys are entered in-app and stored locally on-device in the iOS Keychain / UserDefaults.

## Disclaimer

CGMate is a companion visualization and carb-estimation tool. It **does not** calculate or deliver insulin. Always verify carb estimates and dosing decisions in your insulin pump or AID app and consult your care team.
