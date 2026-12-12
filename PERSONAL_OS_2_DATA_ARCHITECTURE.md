# PERSONAL OS 2.0 — DATA ARCHITECTURE & PERSISTENCE EVOLUTION

> **Master Reference**: [PERSONAL_OS_2_MASTER_BLUEPRINT.md](PERSONAL_OS_2_MASTER_BLUEPRINT.md)
> **Prior Data Docs**: [PERSONAL_OS_DATA_OWNERSHIP_AND_RELATIONSHIPS.md](PERSONAL_OS_DATA_OWNERSHIP_AND_RELATIONSHIPS.md), [PERSONAL_OS_MASTER_DATA_FLOW.md](PERSONAL_OS_MASTER_DATA_FLOW.md)

## 1. Single Source of Truth (SSOT) Strategy
* **Authoritative Domain Stores**:
  * Habits & Logs → `Habit`, `HabitLog`, `HabitSchedulePeriod`
  * Tasks & Goals → `DailyTask`, `Goal`, `GoalTaskLink` (and future `GoalHabitLink`, `TaskSubtask`, `GoalMilestone`)
  * Reading → `BookItem`, `ReadingSessionRecord`
  * Finance → `FinanceAccount`, `FinanceTransaction`, `FinanceBudget`, `FinanceObligation`, `FinanceSavingsGoal`
  * Sleep → `SleepLog`
* **Coordination Layer (`ActivityProgressEngine`)**:
  * Coordinates completions, partial sessions, undo/corrections, Goal progress sync, `WidgetSync.refresh(in:)`, and `RewardEngine`.
  * **Rule**: `ActivityLog` / `ActivityLedgerPersistence` (currently capped at 1,500 events) must NEVER replace or truncate domain historical records (`HabitLog`, `DailyTask`, `ReadingSessionRecord`). Historical analytics must query the domain stores directly.

## 2. UserDefaults → SwiftData Migration Plan
| Store Currently in `UserDefaults` / JSON | Keep in `UserDefaults`? | Target in 2.0 |
| :--- | :--- | :--- |
| `AppSettingsKeys` (Theme, Appearance, Locale, Text Size) | **Yes** (UI/local preferences) | Keep in `AppStorage`/`UserDefaults`; include in Backup Package |
| `QuickCaptureKeys` (Drafts, Quick Add customization) | **Yes** (UI preferences) | Keep in `UserDefaults`; include in Backup Package |
| `Routines` (`RoutineEngine` store) | **No** (Core domain data) | Migrate to SwiftData `Routine` + `RoutineItem` models |
| `Library` & `ReadingSessionRecord` (`LibraryPersistence`) | **No** (Core domain data) | Migrate to SwiftData `BookRecord` + `ReadingSession` (PDF binary in App Group/Files) |
| `Recovery` (`BadHabitRecoveryModels` store) | **No** (Core domain data) | Migrate to SwiftData `RecoveryProfile` + `RecoveryEvent` (with privacy flags) |
| `Adhkar` history (`AdhkarProgressStore`) | **No** (Core domain data) | Migrate to SwiftData `AdhkarSession` + replace string matching with explicit `adhkarCategoryRaw` |
| `Goal` extended metadata & `TaskPlanMetaStore` / `DailyPriorityStore` | **No** (Core domain data) | Migrate to SwiftData fields/models (`GoalMilestone`, `DailyTask` priority/duration/parent) |
| `RewardTransaction` & `ActivityLedgerPersistence` | **No** (Core audit ledger) | Migrate to SwiftData `RewardTransaction` + uncapped `ActivityRecord` |

## 3. Schema Evolution Governance (Independent from Marketing Version)
* **Current Schema**: `AppSchemaV7` (20 SwiftData models).
* **Version Independence**: Marketing version `2.0.0` does NOT reset `AppSchemaV7` to `V2`. Schema versions advance sequentially (`V8`, `V9`, `V10`...) only as approved.
* **Per-Migration Checklist**: Every schema stage requires: (1) explicit migration reason & model/field/relationship diff, (2) pre-migration automatic backup, (3) backward compatibility & deduplication tests, (4) rollback recovery path, and (5) CloudKit compatibility verification (optional attributes or defaults, no unique constraints incompatible with CloudKit).

## 4. Backup, Restore & Privacy Architecture
* **Backup Package (2.0)**: Include SwiftData models, persistent `UserDefaults` stores, `AppSettingsKeys`, `QuickCaptureKeys`, `AdhkarProgressStore`, `Recovery` (gated by `RecoveryPrivacySettings`), `RewardTransaction`, `ActivityRecord`, and actual PDF files/attachments.
* **Safety Features**: Backup Preview, Restore Preview, Merge with duplicate prevention, Version Compatibility check, Missing File handling, Optional AES-GCM/Passphrase Encryption, and an **explicit warning** before unencrypted JSON export.
* **CloudKit Gate**: Do NOT set `AppConfig.cloudKitContainerID` until schema migrations, UUID relationships, and Backup/Restore tests pass.
