# PERSONAL OS — UNIFIED SYSTEM BLUEPRINT

## 1. Core Architecture

Personal OS routes user actions across all modules through a single coordination layer (`ActivityProgressEngine` in `Core/Progress/ActivityProgressEngine.swift`) backed by domain-owned sources of truth and an idempotent activity & reward ledger (`ActivityLedgerPersistence`).

```
User Action (Dashboard / Habits / DailyTasks / Goals / Reading / Adhkar / Recovery / Routine / Quick Capture / Siri / MenuBar)
  → ActivityProgressEngine
      ├── Domain Source of Truth (HabitLogService, HabitProgressService, DailyTask, LibraryPersistence, AdhkarHistoryStore, BadHabitRecoveryPersistence, RoutineEngine)
      ├── Goal & Routine Sync (GoalRoutinePersistence, GoalTaskLink, RoutineEngine.syncFromHabitCompletion)
      └── ActivityLedgerPersistence (ActivityEvent + RewardTransaction keyed by deterministic eventKey)
```

## 2. Single Source of Truth Matrix

| Domain | Primary Store | Coordinator Entry Point | Idempotency Key (`eventKey`) |
| --- | --- | --- | --- |
| Habits | `HabitLog` (`SwiftData`) via `HabitLogService` + `HabitProgressEntry` via `HabitProgressService` | `ActivityProgressEngine.toggleHabit` / `markHabitCompleted` | `habit:<habitID>:<dayKey>` |
| Daily Tasks | `DailyTask` (`SwiftData`) | `ActivityProgressEngine.toggleTask` | `task:<taskID>` |
| Reading | `ReadingSessionRecord` & `LibraryBook` (`LibraryPersistence`) + `HabitSessionRecord` (`HabitSmartPersistence`) + `HabitProgressService` | `ActivityProgressEngine.recordReadingSession` | `reading:<sessionID>` |
| Adhkar | `AdhkarProgressStore` + `AdhkarSessionRecord` (`AdhkarHistoryStore`) | `ActivityProgressEngine.completeAdhkarSession` | Tied directly to linked habit (`habit:<habitID>:<dayKey>`) |
| Routines | `RoutineDayLog` (`RoutineEngine`) | `RoutineEngine.toggleStep` + `ActivityProgressEngine` | `routine:<routineID>:<dayKey>` |
| Recovery | `BadHabitRecoveryPersistence` (`BadHabitRecoveryEvent`, `isPrivate: true`) | `ActivityProgressEngine.recordRecoveryEvent` | `recovery:<eventID>` (private, `0` XP) |
| Quick Capture | `DailyTask` / `Habit` / `FinanceTransaction` / `SleepLog` / `Goal` | `AppRootView.handleInstantQuickSave` | `quick_<domain>:<saveAttemptID>:<entityID>` |

## 3. Reward Integrity (`RewardEngine` + `ActivityLedgerPersistence`)

- **Core XP (`RewardEngine.evaluate` in `Features/Habits/Logic/Habit+Logic.swift`):** Evaluates `HabitLog` completions (`15` XP), `DailyTask.isDone` (`10` XP), `Goal.isCompleted` (`50` XP), consistency bonuses, and `AchievementBadge` unlocks, preserving `peakXP` monotonically.
- **Ledger Extra XP (`ActivityLedgerPersistence`):** Records `RewardTransaction` entries keyed by `sourceEventKey` with `.awarded` / `.reverted` status. `RewardEngine.evaluate` sums `.awarded` ledger transactions for `.reading`, `.adhkar`, `.routine`, `.focus`, and `.sleep` (excluding `.habit`, `.task`, and `.goal` to prevent double-counting against `rawXP`).
- **Undo & Re-completion:** `ActivityLedgerPersistence.revert(eventKey:)` removes the timeline event and transitions the matching `RewardTransaction` to `.reverted`; re-completing reactivates the existing transaction without creating duplicate ledger rows.
- **Recovery Isolation:** `ActivityProgressEngine.recordRecoveryEvent` always passes `xpAmount: 0` and `isPrivate: true`, ensuring neither cravings nor setbacks award or deduct XP or leak into `publicTimeline(includePrivate: false)`.
