# Nerpa

A small daily health tracker for iPhone and Apple Watch. Nerpa tracks water and medication reminders (calorie code is kept but hidden in 1.0.3). Logging an entry should take a couple of seconds.

- iPhone: Today dashboard with quick-add, medications, hydration activity dashboard, month calendar with day log and settings (Quick Add amounts: up to four, 10–2000 ml, synced to the Watch; hydration reminders with night quiet hours and a midday break, appearance, export, delete-all).
- Apple Watch: Today rings with corner quick-add (your Quick Add amounts; the first three sit in the corners, a fourth below the fold), Digital Crown custom amounts, and today's doses with Taken/Skip.
- Widgets and complications: Today (small, medium and large — water + medications together), plus separate Hydration and Medications. Logging is in the app, not on the widget.
- Medication reminders and optional hydration reminders are local notifications (Taken / Snooze / Skip for doses; +100 / +250 / +500 for hydration). Hydration reminders start from your last drink.

The app uses only Apple frameworks: SwiftUI, SwiftData, HealthKit, WidgetKit, WatchConnectivity, UserNotifications, BackgroundTasks, App Intents and Charts. It has no third-party dependencies.

## Running

Requirements: Xcode 26+, the iOS 26 simulator, and the watchOS 26 simulator (`xcodebuild -downloadPlatform watchOS`).

```sh
open Nerpa.xcodeproj            # scheme "Nerpa" (iPhone + embedded Watch app), "NerpaWatch"

# Domain/unit tests: fast, run on macOS, no simulator needed
cd NerpaKit && swift test

# Everything, including UI tests
xcodebuild test -project Nerpa.xcodeproj -scheme Nerpa -destination 'platform=iOS Simulator,name=iPhone 17'
```

The project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen). The generated `Nerpa.xcodeproj` is committed, so you only need XcodeGen (`brew install xcodegen && xcodegen generate`) if you change targets or settings. XcodeGen is a development tool only and is not an app dependency.

Git hooks (no Node/Husky): `brew install lefthook && lefthook install`, or `scripts/install-hooks.sh`. `commit-msg` checks Conventional Commits; `pre-commit` runs `swift test`; `pre-push` builds the iOS app. GitHub Actions is not used for 1.0.3.

To run on a device, set your `DEVELOPMENT_TEAM` in `project.yml`. Then register the App Group `group.com.dru1dd.nouri` (bundle IDs and App Group intentionally keep the legacy `nouri` identifiers: they tie builds to the existing App Store Connect record and testers' data) (or rename it in `project.yml` and `NerpaStore.appGroup`) and enable HealthKit.

## Architecture

```text
NerpaKit/                     Swift package: everything shared by iPhone, Watch and widgets
  Domain/                     Pure value types and rules (no frameworks beyond Foundation)
    MedicationSchedule.swift  TimeOfDay, schedule → DoseOccurrence, DoseStatus
    DaySummary.swift          Daily totals, progress, activity feed, HydrationStats
    Beverage.swift, Formatting.swift
  Persistence/                SwiftData @Models + NerpaStore (the only SwiftData user)
  Sync/                       SyncRecord wire format, SyncEngine, WatchConnectivity transport
  Reminders/                  ReminderPlanner, HydrationReminderPlanner, ReminderScheduler
  Health/                     HealthService protocol + HealthKitService (iOS)
  App/AppModel.swift          @Observable façade used by both apps
  App/AddWaterIntent.swift    AppIntent for widgets / Shortcuts (store fallback if the app isn't running)
  Domain/Appearance.swift     Palette presets for rings
  UI/TodayRings.swift         Dual / single progress rings
Nerpa/                        iPhone app: App/AppDelegate wiring + SwiftUI views
NerpaWatch/                   Watch app: quick actions + medications
Widgets/                      One widget source set, compiled into both widget extensions
NerpaUITests/                 Critical-flow UI tests
```

**Data flow.** A view (or widget intent / notification action) calls an intent on `AppModel`, for example `addFluid(250)`. `AppModel` then:
1. writes through `NerpaStore`, which returns a `SyncRecord`,
2. publishes the record to the paired device,
3. mirrors it to HealthKit (iPhone),
4. reschedules reminders (medication and hydration),
5. reloads widget timelines and recomputes `today`, which views observe.

Views contain no business logic and never query SwiftData. Both apps use the same `AppModel`. Platform differences come from injected optional services: the Watch has no `HealthService`, and its `ReminderScheduler` only handles snoozes (`plansReminders: false`). Time comes from injected `now`/`calendar` closures, so tests are deterministic.

## Persistence decision

Nerpa keeps **SwiftData** as the local store, behind `NerpaStore`:

- App Group `group.com.dru1dd.nouri` shares one store between the iPhone app and iOS widgets (Watch has its own container with the same group ID on-device).
- Soft deletes + `updatedAt` support LWW sync and CloudKit-compatible schemas later (defaults on attributes, no unique constraints).
- In-memory containers power unit and UI tests.
- Alternatives (raw SQLite, Core Data stack rewrite, Realm) were rejected: they add dependencies or migration cost without fixing a demonstrated SwiftData failure mode.

## Hydration reminders

Interval + quiet hours (defaults: every 2 hours, quiet 22:00–08:00). The first reminder is `last drink + interval` (or `now + interval` if you haven’t drunk yet today). One-shot `hydrate.*` notifications share the pending budget with medication `dose.*` reminders (meds first). Today’s goal being met does not cancel tomorrow’s plan. Mid-day quiet hours leave morning and evening slots. Enabling reminders requests notification permission. Actions log water through `AppModel.addFluid`.

## Interactive widgets

Home Screen hydration buttons use `AddWaterIntent` (`AppIntent`). If the app process is running, the write goes through `AppModel` (Watch sync + HealthKit + timeline reload). If not, the widget writes `NerpaStore` in the App Group and reloads timelines; Watch sync and Health export happen the next time you open the iPhone app.

## Data model

| Entity | Purpose |
| --- | --- |
| `FluidEntry` | id, amountML, beverage, calories, timestamp. Soft drinks count toward hydration and calories. |
| `FoodEntry` | id, name, calories, timestamp. |
| `Medication` | id, name, dosage, unit, notes, isActive, schedule JSON. |
| `MedicationLog` | medicationID, doseKey, scheduledTime, takenAt, status. |
| `CaloriePreset` | Named calorie shortcuts. |
| `UserPreferences` | Goals, hydration reminder settings, onboarding, `caloriesEnabled`, appearance preset. |

Every synced entity has `updatedAt` and a soft-delete `deletedAt`.

## Notifications, sync, HealthKit, accessibility

Unchanged core design from prior releases: one-shot dose reminders with Taken/Snooze/Skip; event-based LWW WatchConnectivity sync; HealthKit export via `HKMetadataKeySyncIdentifier`; VoiceOver-friendly progress rows and Dynamic Type.

**Delete All Data** soft-deletes syncable entities, resets prefs, clears managed notifications, publishes deletions to the Watch, and optionally re-exports deletions to HealthKit (checkbox). **Export Data** writes a local JSON file.

## Localization

English (source), Russian, Ukrainian and Polish via String Catalogs. New UI strings should be filled in after a catalog-emitting build (`SWIFT_EMIT_LOC_STRINGS=YES`).

## Privacy

`PrivacyInfo.xcprivacy` in the iPhone and Watch apps: no tracking, no collected data types, UserDefaults `CA92.1`. See `docs/privacy.html`.

## Tests

- `NerpaKit/Tests` (Swift Testing, run on macOS): hydration, calories, schedules, reminders (dose + hydration), store, sync, AppModel (undo, edit, delete-all, reminder settings), HydrationStats.
- `NerpaUITests`: quick-add, undo, edit water/food, swipe-delete undo, medications, activity dashboard.

## Known limitations

- If the app isn't opened for a long time and background refresh isn't granted, the planned reminder window can run out.
- Medication / hydration times follow local wall-clock time after time-zone changes.
- Configuration is edited on the iPhone; the Watch mirrors it.
- Watch entries reach the iPhone when WatchConnectivity delivers them. No iCloud sync yet.
- Beverage calorie defaults are rough estimates.
- Automatic "missed" medication logs aren't stored.
- Privacy policy contact email still needs a real address before App Store submission.
- `DEVELOPMENT_TEAM`, App Store screenshots, and App Store Connect privacy labels are manual.

## Recommended next steps

1. CloudKit-backed SwiftData for multi-device backup.
2. Fill RU/UK/PL translations for newly emitted String Catalog keys after shipping this release.
3. App Store Connect: screenshots, privacy URL, support URL, age rating, TestFlight.
