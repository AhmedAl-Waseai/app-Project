# Sleep Tracking Module — Technical & Integration Notes

## Implemented Architecture
- **Data Models (`Features/Sleep/Models/`)**:
  - `SleepLog`: Stores logical `dayKey` (`yyyy-MM-dd` wake-up day), `bedtime`, `wakeTime`, `durationMinutes`, optional `qualityRating` (1–5), `notes`, `source` (`manual` / `appleHealth`), `externalSourceName`, `healthKitUUID`, `interruptions`, and optional `stagesSummary` (populated only when HealthKit provides real stage samples).
  - `SleepSchedule`: Supports a default schedule (`weekday == nil`) and per-weekday overrides (`1...7`), plus bedtime reminder settings.
  - `SleepHabitLink`: Optional link between existing `Habit` items and sleep roles (`windDown`, `earlyWake`, `morningRoutine`, `sleepRelated`).
- **Schema & Safe Migration (`AppSchemaV5`)**:
  - `AppSchemaV4` was frozen with its explicit model list and `AppSchemaV5` adds `SleepLog`, `SleepSchedule`, and `SleepHabitLink` via `.lightweight` migration from V4.
  - `BackupModels.swift` & `BackupService.swift` bumped to version 4 with backward-compatible optional fields (`sleepLogs`, `sleepSchedules`, `sleepHabitLinks`) and deduplicated merge on restore.
- **Calculation, Validation & Analytics (`Features/Sleep/Logic/`)**:
  - `SleepCalculationService`: Handles midnight crossing, DST-safe wall-clock dates and elapsed UTC intervals, interruption merging, circular midnight-centered delta math, and rejects illogical or overlapping sleep windows.
  - `SleepAnalyticsService` & `SleepInsightsEngine`: Computes weekly/monthly averages, circular bedtime/wake consistency, goal achievement, 35-day calendar grid, and purely descriptive insights (no medical diagnoses).
- **UI & Navigation (`Features/Sleep/`, `AppSection.swift`, `DashboardView.swift`)**:
  - Added `.sleep` (`moon.stars.fill`) to `AppSection` between `habits` and `goals`, using Soft Indigo / Muted Lavender (`AppColors.sleepIndigo`, `AppColors.sleepLavender`).
  - Adaptive layouts for iPhone (quick logging & Last Night's Sleep) and macOS (multi-column workspace & historical charts).
  - Integrated `DashboardSleepSummaryCard` into `DashboardView` to show Last Night's Sleep and Tonight's Target Bedtime alongside Today's Plan without auto-modifying tasks.

## HealthKit & Platform Constraints (Deferred / Environment-Gated Items)
1. **Apple Developer Capability & Entitlement (`com.apple.developer.healthkit`)**:
   - `INFOPLIST_KEY_NSHealthShareUsageDescription` has been added to `app Project.xcodeproj/project.xcproj`.
   - `SleepHealthKitService` checks `HKHealthStore.isHealthDataAvailable()` and `NSHealthShareUsageDescription` at runtime and gracefully falls back to manual logging when unavailable (e.g., macOS, Simulator without Health data, or devices without HealthKit).
   - **Action needed in Xcode**: Before distributing or testing HealthKit on a physical iPhone, enable the **HealthKit** capability in Xcode (*Signing & Capabilities → + Capability → HealthKit*) so Xcode provisions `com.apple.developer.healthkit` with your Apple Developer team (`GFQ9PTDJ35`).
2. **macOS HealthKit Availability**:
   - HealthKit sleep import is scoped to `iOS` (`#if os(iOS) && canImport(HealthKit)`). On macOS, users log sleep manually or sync via Personal OS JSON Backup (v4).
3. **Full Xcode Build & XCTest Execution**:
   - This Mac environment has Apple Command Line Tools (`swiftc`) without the full `Xcode.app` bundle (`xcodebuild` / `SwiftDataMacros` / `XCTest` runner).
   - Pure-Swift sleep calculation, DST, midnight-crossing, overlap validation, circular consistency, and descriptive insights logic were compiled and verified via `swiftc` (`5/5` check groups passed).
   - `Tests/PersonalOSTests/SleepModuleTests.swift` is added and registered in `project.xcproj` for full `XCTest` + SwiftData `V4 → V5` migration verification inside Xcode.
