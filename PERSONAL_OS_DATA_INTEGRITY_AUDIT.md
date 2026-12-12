# PERSONAL OS — DATA INTEGRITY & BACKUP AUDIT

## 1. End-to-End Integration Audit (Scenarios A–F)

| Scenario | Entry Points Wired | Fixes Applied During Verification | Idempotency & Integrity Status |
| --- | --- | --- | --- |
| **A. Habit Execution** | `DashboardView`, `TodayFocusCard`, `HabitsView`, `HabitRow`, `HabitCheckControl`, `QuickComposerOverlay` (`AppRootView`), `PersonalOSApp` MenuBar, `PersonalOSIntents`, Notification action | Routed all remaining direct `habit.toggle` call sites through `ActivityProgressEngine.toggleHabit` / `markHabitCompleted` | `habit:<habitID>:<dayKey>` prevents duplicate `ActivityEvent` and duplicate `RewardTransaction` across all entry points |
| **B. Reading** | `PDFBookReaderView`, `BookProgressUpdateSheet`, `ActivityProgressEngine.recordReadingSession` | Routed `PDFBookReaderView.finishAndSaveProgress` and `BookProgressUpdateSheet.save` through `ActivityProgressEngine.recordReadingSession`; added auto-resolution of `LibraryBook` via `linkedHabitID` | Two sessions create 2 distinct `ReadingSessionRecord` & `HabitSessionRecord` entries, accumulate duration/pages, update `LibraryBook.currentPage` & linked `Goal`, and avoid duplicate ledger entries (`reading:<sessionID>`) |
| **C. Tasks & Goals** | `DailyTasksView`, `TaskRow`, `DashboardView`, `GoalsView`, `DeletedTaskSnapshot` | Routed all direct `task.toggle()` calls through `ActivityProgressEngine.toggleTask`; moved `GoalTaskLink` restoration into `DeletedTaskSnapshot.restore(in:)` | Toggling updates `DailyTask`, recalculates `GoalProgress`, reverts/reactivates `RewardTransaction` without duplicates, and preserves `GoalTaskLink` on delete+restore |
| **D. Adhkar** | `AdhkarView`, `AdhkarProgressStore`, `AdhkarHistoryStore`, `ActivityProgressEngine.completeAdhkarSession` | Wired `AdhkarView.tapCounter` and `completeLinkedHabit` to `ActivityProgressEngine.completeAdhkarSession` without `adhkar:<period>:<dayKey>` | Progress persists across restarts via `AdhkarProgressStore`; historical session upserts in `AdhkarHistoryStore`; XP and activity events tie strictly to each linked habit (`habit:<habitID>:<dayKey>`) so independent adhkar groups never collide |
| **E. Routine** | `HabitsView`, `GoalsView`, `RoutineEngine`, `ActivityProgressEngine` | Verified step toggle + linked habit sync + `routine:<routineID>:<dayKey>` ledger record/revert | Step completion marks linked habit and awards routine XP once when all steps complete; undo reverses both step and habit cleanly |
| **F. Recovery** | `BadHabitSOSView`, `BadHabitRecoveryModels`, `ActivityProgressEngine.recordRecoveryEvent`, `WidgetSync`, `HabitReminder`, `BackupService` | Added `BadHabitRecoveryEvent.Kind.cravingLogged`, `ActivityProgressEngine.recordRecoveryEvent`, Widget filtering, Notification masking, and opt-in `includeInBackup = false` default | `cravingLogged`, `urgeResisted`, and `slipLogged` update recovery stats, preserve prior clean history, hide private recovery details from Widgets, Lock Screen Notifications, `publicTimeline`, and shared backups without user consent, and apply `0` XP |

## 2. Backup & Restore Coverage Matrix (`BackupFile` v6)

| Persistent Store | Data Types | Exported (`BackupService.export`) | Restored (`BackupService.restore`) | Merge / Idempotency Key |
| --- | --- | --- | --- | --- |
| SwiftData Core | `ItemGroup`, `Habit`, `HabitLog`, `HabitSchedulePeriod`, `HabitProgressEntry`, `DailyTask`, `Goal`, `GoalTaskLink` | Yes | Yes (merge-only, preserves UUIDs) | `id` / composite `(habitID, dayKey)` |
| SwiftData Sleep | `SleepSchedule`, `SleepLog`, `SleepHabitLink` | Yes | Yes | `id` / `dayKey` |
| SwiftData Finance | `FinanceAccount`, `FinanceCategory`, `FinanceTransaction`, `FinanceDayStatus`, `FinanceCategorizationRule`, `FinanceBudget`, `FinanceObligation` | Yes | Yes | `id` / `key` / `dayKey` |
| Routines & Goals Ext | `Routine`, `RoutineDayLog`, `GoalExtendedData` (`GoalRoutinePersistence`) | Yes | Yes | `id` / key |
| Rewards | `RewardStoreState` (`RewardPersistence`) | Yes | Yes | Monotonic `peakXP` + `unlockedDates` |
| Smart Habits & Sessions | `SmartHabitProfile`, `DailyHabitSessionLog`, `HabitSessionRecord` (`HabitSmartPersistence`) | Yes | Yes | `habitID` / `id` |
| Library & Reading | `LibraryBook`, `ReadingSessionRecord` (`LibraryPersistence`) | Yes | Yes | `id` |
| Adhkar History | `AdhkarSessionRecord` (`AdhkarHistoryStore`) | Yes | Yes | `"\(period.rawValue)|\(dayKey)"` |
| Recovery (Privacy-Gated) | `BadHabitRecoveryProfile`, `BadHabitRecoveryEvent` (`BadHabitRecoveryPersistence`) | Yes (respects `privacy.includeInBackup`) | Yes | `habitID` / `event.id` |
| Unified Ledger | `ActivityEvent`, `RewardTransaction` (`ActivityLedgerPersistence`) | Yes (filters `.recovery` if `!privacy.includeInBackup`) | Yes | `eventKey` / `sourceEventKey` |
| Task/Habit Metadata | `TaskPlanMetaStore`, `DailyPriorityStore`, `TaskIconStore`, `HabitManagementPersistence` | Yes | Yes | `taskID` / `habitID` |
| Local PDF Files | Binary `.pdf` files in `Application Support/PersonalOSBooks/` (`PDFBookStorage`) | Metadata (`pdfFileName`) only; binary PDFs are local-only | Graceful missing-file check (`PDFBookStorage.exists`) | N/A (local file system) |

## 3. Verification Status in Current Environment

- **Implemented XCTest Suite:** `Tests/PersonalOSTests/UnifiedSystemIntegrationTests.swift` (registered in `PersonalOSTests` target) covering Scenarios A–F, Reward Ledger idempotency, Backup/Restore double-restore & missing-PDF safety, and `DayKey` timezone boundaries.
- **Executed Here:** `find App Core Features Tests -name '*.swift' -print0 | xargs -0 swiftc -parse` (`exit code: 0`), `project.xcproj` registration check (`189/189` Swift files registered), and `/tmp/quick_capture_tests` (`21 passed, 0 failed`).
- **Pending in Xcode:** `xcodebuild test` (`PersonalOSTests` including `UnifiedSystemIntegrationTests`) and Simulator UI verification were **not** executed in this CommandLineTools-only environment because `Xcode.app` is not installed here.
