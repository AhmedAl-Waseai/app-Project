
## Personal OS 2.0 — Phase 4: Daily Planner & Calendar (2026-12-10)

**Status: Phase 4 implemented & `swiftc -parse` passed (`PARSE_OK`, exit code `0`); `GlassTabBar`, `AppSection`, and `AppRootView` tab bar behavior preserved untouched.**

### What Was Completed in Phase 4
- **Daily Planner & Calendar Engine (`Features/Planner/DailyPlannerEngine.swift`):** Built `buildDayPlan`, `detectConflicts`, `buildMonthCalendar`, and `scheduleTask`/`unscheduleTask` on top of `TaskPlanMetaStore` and `Habit.reminderMinutes` without modifying `AppSchemaV7`. Tracks planned vs. completed minutes, Busy Day mode (`AppSettingsKeys.busyDayKey`), unscheduled queue, overlap conflicts, and multi-domain monthly summaries (Tasks, Habits, Finance Obligations, Sleep).
- **Daily Planner & Unified Calendar View (`Features/Planner/DailyPlannerView.swift`):** Cross-platform (iPhone + iPad + macOS) view with segmented mode switcher (`المخطط اليومي` | `التقويم الموحد`), day navigation, planned/completed/unscheduled metrics, conflict banner, scheduled timeline blocks with `ActivityProgressEngine` completion + slot picker sheet (`PlannerSlotPickerSheet`), unscheduled queue with one-tap scheduling, and monthly multi-domain calendar with Day Drilldown jump into the timeline.
- **Entry Points & Project Registration (`DashboardView.swift`, `DailyTasksView.swift`, `project.xcproj`):** Added `"المخطط"` entry in `DashboardView` (`executionHeader` + `macOSInteractiveCalendarCard`) and `DailyTasksView` (iPhone menu + macOS toolbar) without modifying the tab bar; registered `Planner/DailyPlannerEngine.swift`, `Planner/DailyPlannerView.swift`, and `Tests/PersonalOSTests/Phase4PlannerTests.swift` in `project.xcproj`.
- **Unit Tests (`Tests/PersonalOSTests/Phase4PlannerTests.swift`):** Added 5 unit tests covering `TaskPlanMetaStore` scheduling/unscheduling, overlap conflict detection, day plan summary & minute totals, multi-domain monthly calendar aggregation, and duration formatting.

### Next Gate
- Run `PersonalOSTests` (`⌘U`) in Xcode on Mac (including `Phase4PlannerTests`); await owner selection of **Phase 5** or the next desired phase.

---

## Personal OS 2.0 — Phase 3: Complete UI/UX Page Redesign — Tab Bar Preserved (2026-12-10)

**Status: Phase 3 page-level UI/UX refinements implemented & `swiftc -parse` passed (`exit_code: 0`); `GlassTabBar`, `AppSection`, and `AppRootView` tab bar behavior preserved untouched.**

### What Was Completed in Phase 3
- **Finance Privacy & Touch Targets (`Features/Finance/FinanceView.swift`):** Unified `hideAmounts` masking across the monthly surplus/deficit banner, macOS 7-day top category summary, variable daily tracker (`todayIncome`, `weeklyConfirmedIncome`, `averageOnEarningDays`), monthly spending breakdown, and obligations rows; expanded obligation completion button to `44×44pt`.
- **Daily Tasks Touch Targets (`Features/DailyTasks/DailyTasksView.swift`):** Upgraded `iPhoneTaskCapsuleRow` completion circle and ellipsis menu button to `44×44pt` hit targets.
- **Goals Empty-Filter State & Accessibility (`Features/Goals/GoalsView.swift`):** Added `iPhoneEmptyFilterCard` with a one-tap `"عرض كل الأهداف"` reset whenever an active `statsFilter` has zero matches, plus VoiceOver labels/hints/selection traits on `overviewMetric`.
- **Habits Quick Library & Filter Reset (`Features/Habits/HabitsView.swift`):** Surfaced a direct `"مكتبتي"` quick-access pill and `"إلغاء المجموعة"` filter reset pill in `dayStatusAndModeBar`, with `36pt` pill heights and a `44×44pt` view-mode toggle hit target.
- **Sleep Challenge Alarm Accessibility (`Features/Sleep/SleepView.swift`):** Enlarged difficulty pill hit targets (`minHeight: 34`) and added VoiceOver labels and `.isSelected` traits.

### Next Gate
- Run `PersonalOSTests` (`⌘U`) and visually verify Light/Dark, RTL, Dynamic Type, and VoiceOver in Xcode on Mac; await owner selection of **Phase 4 (Daily Planner & Calendar)** or the next desired phase.

---

## Personal OS 2.0 — Phase 2: Product Architecture & Structural Refactor (2026-12-10)

**Status: Phase 2 Complete (Part A implemented & `swiftc -parse` passed `PARSE_OK`; Part B Tab Bar / Navigation overhaul CANCELLED by owner decision).**

### Owner Decision — Navigation & Tab Bar Preserved
- Per explicit owner instruction, the existing `AppSection`, `AppRootView` tab bar, and `GlassTabBar` behavior (showing 4 primary icons and revealing the remaining sections upon interaction) are **preserved untouched**. No 5-tab replacement or tab-bar restructuring will be performed.
- Page-level improvements and redesigns proceed independently in **Phase 3** without altering the tab bar mechanics.

### What Was Completed in Phase 2 (Part A)
- **Decongested `HabitsView` (`Features/Habits/HabitSheetsCoordinator.swift`, `Features/Habits/HabitsView.swift`):** Extracted `HabitSheet` enum and 13 `.sheet(` modifiers into `HabitSheetsCoordinator` (`ViewModifier` + `.habitSheetsCoordinator(...)`).
- **Unified Routines Workspace (`Features/Routines/RoutinesWorkspaceView.swift`, `Features/Habits/HabitsView.swift`, `Features/Goals/GoalsView.swift`):** Merged duplicate `HabitsRoutinesWorkspaceView` (from `HabitsView`) and dead `RoutinesWorkspaceView` / `RoutineEditorView` (from `GoalsView`) into a single `Features/Routines/RoutinesWorkspaceView.swift` wired to `ActivityProgressEngine` and `WidgetSync.refresh(in: context)`.
- **Unified Focus Timer (`Features/Habits/FocusTimerView.swift`, `Features/Habits/HabitsView.swift`):** Removed duplicate `HabitFocusTimerSheet` from `HabitsView`; enhanced `FocusTimerView` with default `targetMinutes: Int = 15`, `day: DayKey`, quick preset pills (`[5, 15, 25, 45]`), and routed completion/elapsed updates through `ActivityProgressEngine` (`setCountedHabitProgress`, `incrementCountedHabit`, `markHabitCompleted`) + `WidgetSync.refresh(in: context)`.
- **Standalone Library Screen (`Features/Library/MyLibraryView.swift`, `Features/Habits/HabitsView.swift`, `Features/Habits/HabitSheetsCoordinator.swift`):** Created `MyLibraryView` (`AddEditLibraryBookSheet`, `QuickLibrarySessionSheet`) backed by `LibraryPersistence`, Goal/Habit linking, manual reading session logging via `ActivityProgressEngine.recordReadingSession`, and `PDFBookReaderView`; added `"مكتبتي"` entry in both iOS menu and macOS toolbar.
- **Project Registration (`app Project.xcodeproj/project.xcproj`):** Registered `HabitSheetsCoordinator.swift`, `Library/MyLibraryView.swift`, and `Routines/RoutinesWorkspaceView.swift`.

### Next Gate
- Run `PersonalOSTests` (`⌘U`) in Xcode on Mac to verify Part A, and await owner go-ahead for **Phase 3 (Complete UI/UX Page Redesign — preserving the existing tab bar)**.

---

## Personal OS 2.0 — Phase 1: Stability & Data Integrity (2026-12-10)

**Status: Phase 1 code & tests implemented in working copy; `swiftc -parse` passed (`PARSE_OK`). Full `xcodebuild test` (`PersonalOSTests`) & manual UI verification remain pending in Xcode on Mac (`Xcode.app` is not installed in this CommandLineTools-only environment).**

### What Was Completed in Phase 1
- **Backup Completeness (`BackupModels.swift`, `BackupService.swift`):** Added `BackupAppSettings` (optional on `BackupFile v8`) to export and merge-restore core `AppSettingsKeys` preferences (language, visual theme, appearance, text size, gamification, quiet hours, finance privacy lock/amounts, widget privacy, notification/adhkar sounds, adhkar reminders, weekly review rest day) without breaking v1–v8 compatibility.
- **Recovery Privacy UI & Unencrypted JSON Warning (`SettingsView.swift`):**
  - Added `"خصوصية التعافي"` (`recoveryPrivacySection`) wired to `BadHabitRecoveryPersistence.privacySettings()` / `savePrivacySettings(_:)` with all 4 toggles (`hideDetailsOnLockScreen`, `excludeFromPublicActivityFeed`, `includeInBackup`, `disableDetailedNotes`).
  - Added explicit `"تنبيه: ملف النسخة غير مشفّر"` confirmation alert before exporting plaintext JSON backups.
- **Phase 1 Integration Tests (`Tests/PersonalOSTests/UnifiedSystemIntegrationTests.swift`):**
  - Added `testPhase1_CountedHabitProgressAndUndoSyncsLedgerAndRewards`, `testPhase1_OrphanCleanupOnHabitGoalTaskDeletion`, and `testPhase1_BackupAppSettingsAndRecoveryPrivacyGating`.

### Pending Acceptance Gate for Phase 1
- Run `xcodebuild test` for the full `PersonalOSTests` suite on macOS and iOS Simulator in Xcode.
- Verify `"خصوصية التعافي"` toggles and the unencrypted JSON export warning in `SettingsView`.
- Owner acceptance before selecting **Phase 2 (Product Architecture & Navigation)** or another phase.

---

## Personal OS 2.0 — Phase 0: Foundation, Audit & Planning (2026-12-10)

**Status: Phase 0 Complete (Zero Code/Schema/Navigation Changes). Awaiting explicit owner selection of the starting phase (Phase 1 recommended).**

### Baseline Verified
- `MARKETING_VERSION = 1.0`, `CURRENT_PROJECT_VERSION = 1`, `PRODUCT_BUNDLE_IDENTIFIER = com.ahmedalwaseai.personalos`, `AppConfig.cloudKitContainerID = nil`, `225` Swift files, `AppSchemaV7` (20 models), `BackupFile.currentVersion = 7`.
- `PersonalOSWidgets` percentage localization warnings fixed (`WidgetCopy.percentText`), `swiftc -parse` passed (`PARSE_OK`), and Xcode `CaptureParserTests` (`25` tests in `2` suites) verified passing.

### Personal OS 2.0 Deliverables Created (9 New + 2 Updated)
1. `PERSONAL_OS_2_PRODUCT_VISION.md`
2. `PERSONAL_OS_2_MASTER_BLUEPRINT.md`
3. `PERSONAL_OS_2_FEATURE_ARCHITECTURE.md`
4. `PERSONAL_OS_2_NAVIGATION_PLAN.md`
5. `PERSONAL_OS_2_DATA_ARCHITECTURE.md`
6. `PERSONAL_OS_2_UI_UX_ROADMAP.md`
7. `PERSONAL_OS_2_DEVELOPMENT_PHASES.md`
8. `PERSONAL_OS_2_RELEASE_SCOPE.md`
9. `PERSONAL_OS_2_ACCEPTANCE_CRITERIA.md`

---

## Master Product Analysis, Architecture & P0 Integrity Batch (2026-12-10)

**Status: Completed full 8-document Audit Reconciliation, 32-module Product Discovery, 10 Master Architecture/Roadmap documents, and safe non-breaking P0 code fixes. `swiftc -parse` verified across all Swift files; full `xcodebuild` / `XCTest` / `Instruments` remain pending in Xcode (`Xcode.app` is not installed in this CommandLineTools-only environment).**

### Master Deliverables Created (10 New + 2 Updated)
1. `PERSONAL_OS_MASTER_DEVELOPMENT_BLUEPRINT.md` — Central hub & 8-Audit Reconciliation Table (`Already Fixed`, `Partially Fixed`, `Confirmed Current Issue`, `Needs Runtime Verification`, `No Longer Applicable`).
2. `PERSONAL_OS_MASTER_FEATURE_ARCHITECTURE.md` — 32-module discovery + Feature Placement Matrix (Keep/Move/Merge/Split/Create/Remove Duplicate/Integrate).
3. `PERSONAL_OS_NAVIGATION_AND_INFORMATION_ARCHITECTURE.md` — 5-pillar IA proposal + iPhone, iPad (`NavigationSplitView`), and macOS (`⌘K` + Multi-Window) designs (gated on owner approval).
4. `PERSONAL_OS_MASTER_DATA_FLOW.md` — Canonical `ActivityProgressEngine` pipeline, bypass audit, hybrid `RewardEngine` & Goal progress analysis.
5. `PERSONAL_OS_DATA_OWNERSHIP_AND_RELATIONSHIPS.md` — SSOT matrix (`AppSchemaV7` 20 models vs `UserDefaults`), Orphan Cleanup policy, and `AppSchemaV8`–`V10` migration plan (gated on owner approval).
6. `PERSONAL_OS_MASTER_METRICS_CATALOG.md` — Exact verified formulas across all 8 domains + Weekly Review & reporting gaps.
7. `PERSONAL_OS_BACKUP_AND_PRIVACY_ROADMAP.md` — Backup v7 coverage matrix, PDF/settings gaps, `RecoveryPrivacySettings` UI & encryption roadmap.
8. `PERSONAL_OS_UI_UX_PRODUCT_ROADMAP.md` — Visual identity audit, `HabitsView` 12-sheet cleanup, `MyLibraryView`, `Calendar` + `Daily Planner`, and `WeeklyReviewView`.
9. `PERSONAL_OS_PERFORMANCE_AND_STORAGE_ROADMAP.md` — Static query/storage audit explicitly separating *Measured*, *Estimated*, and *Not Measured*.
10. `PERSONAL_OS_MASTER_DEVELOPMENT_ROADMAP.md` — Phased P0–P3 execution plan with Approval Gates, Acceptance Criteria, and Rollback.

### Safe P0 Code Fixes Applied (No SwiftData Migration, No Navigation Overhaul)
- **`Features/AppIntents/PersonalOSIntents.swift` (`AddTaskIntent`):** Added `WidgetSync.refresh(in: context)` after `context.save()`.
- **`Core/Progress/ActivityProgressEngine.swift` & `Features/Habits/HabitCheckControl.swift`:** Added `setCountedHabitProgress` and `incrementCountedHabit` so counted/duration habit completions and resets sync through `ActivityProgressEngine`, `RoutineEngine`, `ActivityLedgerPersistence`, and `WidgetSync`.
- **Orphan Reference Cleanup on Delete:** Added `cleanupOrphansForDeletedHabit`, `cleanupOrphansForDeletedGoal`, and `cleanupOrphansForDeletedTask` in `ActivityProgressEngine`, wired into `HabitsView.delete`, `GoalsView.delete`, and `DailyTasksView.delete` alongside `WidgetSync.refresh(in: context)`.

## Phase 1 — Stability & Build Fixes (2026-12-10)

**Status: Code fixes applied in working copy; `swiftc -parse` passed (`exit code: 0`). Full `xcodebuild` verification (`macOS Debug`, `macOS Release`, `XCTest`, `iOS Simulator`) is BLOCKED in this environment because `Xcode.app` is not installed (`xcode-select -p` points to `/Library/Developer/CommandLineTools`).**

### Fixes Applied (plus previously resolved items verified in source)
- **`App/WidgetSync.swift:51`:** Replaced `HabitManagementPersistence.meta(for: habit.id).kind == .negative` with `HabitProgressService.kind(for: habit.id, in: context) == .negative`.
- **`Features/Habits/Logic/HabitReminder.swift:382`:** Removed the invalid `HabitManagementPersistence.meta(for:).kind` reference in `isPrivateRecoveryHabit`; now checks `isNegativeKind`, `HabitSmartPersistence.profile(...).executionMode == .recovery`, and `BadHabitRecoveryPersistence` profile/events before reading `hideDetailsOnLockScreen`.
- **`Features/Habits/BadHabitSOSView.swift:3, 61`:** Replaced `.modifier(AppGlassSurface(shape: Circle()))` with `.appControlSurface(shape: Circle())` from `Core/DesignSystem/CardStyle.swift` and normalized `import Combine`.
- **Verified Already Resolved in Working Copy:** `ActivityProgressEngine.swift:348` (`LibraryPersistence.loadBooks`), `HabitsView.swift:2182` (`case .done, .negative:`), and `UnifiedSystemIntegrationTests.swift` (`HabitProgressService.setConfig`, `GoalMeasurableTarget`).

### Pending Verification (Requires Xcode.app)
- macOS Debug Build
- macOS Release Build
- `PersonalOSTests` XCTest suite
- iOS Simulator Build

## Smart Quick Capture — Complete Redesign & Functional Enhancement (2026-12-09)

**Status: Implemented in working copy. `swiftc -parse` passed across all Swift files in `App Core Features Tests` (exit code 0), and standalone `swiftc` test binary verified 21/21 parser/matching assertions. `xcodebuild` / Simulator UI tests unavailable because `Xcode.app` is not installed (CommandLineTools only).**

### What Changed
- **Modular Quick Capture Architecture (`Core/Capture/QuickCaptureModels.swift`, `QuickComposerOverlay.swift`, `CustomizeQuickAddSheet.swift`):**
  - Replaced the duplicate in-file composer in `App/AppRootView.swift` with a shared cross-platform (`iPhone` + `iPad` + `macOS`) 5-zone adaptive modal: high-contrast Light/Dark surface (respecting `accessibilityReduceTransparency`), compact header (`إضافة سريعة`, auto/manual badge, customize, close), multiline RTL/LTR input with dynamic non-persisted examples and `QuickCaptureDraftStore`, unclipped `>= 44pt` type selector with manual lock + reset to auto, editable smart interpretation strip, 3-option duplicate banner, error retry banner, and keyboard/safe-area-safe action/save bar.
  - Added full customization sheet (`CustomizeQuickAddSheet`): default type (`تلقائي ذكي` or explicit), autofocus toggle, close-after-save toggle, show/hide labels & notes, show/hide & reorder types, action slot reordering, and reset to defaults.
  - Added macOS/iPad keyboard shortcuts (`⌘N` via `PersonalOSApp` `CommandGroup(replacing: .newItem)` wired to `AppShell.showsQuickComposer`, `⌘1..⌘5` type switching, `⌘E` full editor, `⌘↩`/`Return` instant save, `Esc` dismiss) and integrated `QuickComposerOverlay` + `UndoBanner` into `AppRootView`'s macOS shell.
- **Smart Parsing & Habit Session Separation (`Core/Capture/CaptureParser.swift`, `Features/Goals/Logic/SmartGoalParser.swift`):**
  - Added `forcedKind` support to `CaptureParser.parse(_:defaultKind:forcedKind:)` so manual type overrides are respected and fields are parsed for the chosen type.
  - Added `HabitMatchCandidate` and `CaptureParser.matchExistingHabit(for:cleanTitle:habits:)` to distinguish logging a session/completion on an existing habit (`HabitSmartPersistence.addIndividualSession`, `HabitProgressService.increment`, `ActivityProgressEngine.markHabitCompleted`) from creating a new habit.
  - Improved `cleanFinanceTitle` (strips leading fillers like `"مصروف "` when an item name remains), `detectSleepWindow` (handles `"نمت الساعة 11 واستيقظت 7"` and `"غفوة 45 دقيقة"` without multi-item splitting), and `SmartGoalParser` (`"خلال شهرين"` -> `2` months, `"نصف سنة"` / `"6 أشهر"` -> `6` months).
- **Save Validation, Idempotency & Undo (`App/AppRootView.swift`):**
  - `handleInstantQuickSave` is now `async -> QuickCaptureSaveResult`: enforces `> 0` finance amounts before inserting, prevents duplicate saves via `saveAttemptID`, rolls back on `context.save()` failure while keeping the draft intact for retry, and provides full single/multi-item Undo.
- **Project & Tests (`app Project.xcodeproj/project.xcproj`, `Tests/PersonalOSTests/CaptureParserTests.swift`):**
  - Registered `QuickCaptureModels.swift`, `CustomizeQuickAddSheet.swift`, and `QuickComposerOverlay.swift` under `Core/Capture`.
  - Expanded `CaptureParserTests.swift` to cover `forcedKind`, `matchExistingHabit`, sleep midnight crossing & naps, goal deadlines (`خلال شهرين`), and English inputs.

## UI/UX Design Audit & Complete Layout Reconstruction (2026-12-03)

**Status: Implemented in working copy. `swiftc -parse` passed on all 14 modified files (`PARSE_OK`). Full `xcodebuild` / runtime visual inspection unavailable in CommandLineTools-only environment.**

### What Was Audited & Fixed
- **Eliminated Card Soup:** Replaced heavy `.appCard()` wrappers on individual list rows (`HabitRow`, `TaskRow`, `GoalRow`) with compact, scannable rows inside `.insetGrouped` / `.inset` lists and `appGroupedContainer()` surfaces, paired with tighter `14pt` radii and `1pt` hairlines (`AppColors.swift`, `AppRadius.swift`, `CardStyle.swift`, `ListRowStyle.swift`, `TimelinePrimitives.swift`).
- **Dashboard (`DashboardView.swift`, `TodayHeroCard.swift`):** Rebuilt as an interactive daily command center. Users can complete both tasks and habits directly from Dashboard, toggle `"يوم مزدحم"` inline, and inspect/complete tasks linked to the nearest goal. Removed redundant `SummaryCard`s.
- **Habits (`HabitsView.swift`, `HabitRow.swift`):** Compacted `HabitRow` while preserving `44×44pt` completion targets, streaks, and `"عوّض"` repair. Replaced the oversized top `HabitsReportCard` with a compact progress strip + `"التقرير"` button. Added a macOS 2-pane workspace with a live Inspector (`7d`/`30d` adherence, `ActivitySquaresGrid`, identity/cue/minimum version).
- **Tasks (`DailyTasksView.swift`, `TaskRow.swift`):** Added `Today / Overdue / Upcoming / Completed / All` scope filtering, Group filter, Goal-linked filter, Sort (`الموعد` / `الأحدث`), compact Quick-Add, and a macOS Task Inspector with `GoalPickerView` integration.
- **Goals (`GoalsView.swift`, `GoalRow.swift`, `GoalDetailView.swift`):** Added a Goals Overview strip, horizon-grouped vertical timeline on iPhone (`متأخرة`, `هذا الأسبوع`, `هذا الشهر`, `لاحقاً`, `بلا موعد محدد`, `مكتملة`), and a macOS 2-pane Gantt + Inspector workspace (removing nested `GeometryReader` inside `ForEach`).
- **Preserved:** All SwiftData schemas (`AppSchemaV1..V3`), `HabitLogService`, `HabitReminder`, `GoalLinkService`, `GoalProgress`, `TaskGoalAssignment`, `GoalPickerView`, `GoalTaskPickerView`, and `DeletedTaskSnapshot` / `DeletedHabitSnapshot` undo flows.

## Phase 09 — Missing features, batch 1 (2026-12-03)

**Status: written, NOT compiled and NOT tested.** No Xcode was available; only brace-balance checks were run. Build and run `Phase09FeaturesTests` before trusting any of this.

- **Pause / skip day / resume** (`Habits/Logic/Habit+Pause.swift`): reuses `HabitSchedulePeriod` with the sentinel weekday `[0]` (no real weekday is 0), so there is **no SwiftData schema change** and history is untouched. UI: context menu + swipe in `HabitsView`, badge and resume button in `HabitRow`.
- **Habit strength** (`Habits/Logic/HabitStrength.swift`): Loop-style exponential score, shown as "قوة N%" in `HabitRow`.
- **Backup export/import** (`Settings/Backup/*`, section in `SettingsView`): one JSON file; import is merge-only (never deletes), matches groups by id or name, skips links to missing goals/tasks.
- New files registered in `project.xcproj`; tests in `Tests/PersonalOSTests/Phase09FeaturesTests.swift`.

Not done yet: counted habits (needs a new additive entity, V4), weekly-frequency habits, per-day notes, task priority, Widget target, Apple Health, English.

## Phase 10 — Batch 2 + design pass (2026-12-03)

**Status: written, NOT compiled and NOT tested.** (Phase 09 was confirmed running on macOS and iPhone from the owner's screenshots: the "قوة N%" label renders.)

**Schema V4** (additive only): new entities `HabitConfig`, `HabitProgressEntry`, `TaskMeta`, all keyed by id with no SwiftData relationships. `AppSchemaV3.models` is now an explicit frozen list of the 7 old models (it used to alias `AppSchema.models`, which would have changed its hash). Lightweight V3→V4 stage added. Back up from Settings before first launch on real data.

- **Counted habits** — `HabitProgressService`, `HabitCheckControl` (ring "3/8", tap +1, long-press −1/reset), type/target/unit section in `AddEditHabitView`. `HabitLog` stays the source of truth for "done"; a log is inserted when count ≥ target and removed below it. `HabitLogService.toggle` syncs the count, so Siri, history and the macOS inspector keep working.
- **Day notes** — `HabitDayNoteField` in `HabitHistoryView`.
- **Task priority** — `TaskPriority`, `TaskMeta`, picker in `AddEditTaskView`, flag in `TaskRow`, tie-break sort by priority within the same due day, preserved through undo.
- **Backup v2** — carries counted config, progress/notes and task priority; v1 files still import.
- **Undo** of habit delete restores config and progress.
- **Design** — single default accent (indigo) on every platform (the asset catalog accent was orange-red on macOS and the iOS fallback was system blue); goals use plum instead of red; inline titles on iPhone; compact list section spacing; the "بدون مجموعة" header hides when it is the only group; row selection tint only on macOS (iPhone highlighted the first row permanently); tab bar minimizes on scroll (iOS 26+).

Not done: weekly-frequency habits ("3 times a week"), Widget extension target (needs Xcode target creation; see Widgets/SETUP.md), Apple Health, English.
Tests added: `Phase10Tests.swift`; Phase03/Phase08 migration tests now open with V4.


## Spatial UI engineering follow-up (2026-12-03)

**Status: Source-level audit completed; Settings macOS layout improved. Runtime acceptance remains pending.**

- Added `SPATIAL_UI_AUDIT.md` with the screen inventory, current platform compositions, information architecture assessment, risks and verification record.
- Updated `Features/Settings/SettingsView.swift`: wide macOS settings windows now use two grouped-form columns (preferences / operations) at 900pt available width; narrower macOS windows fall back to one form; iPhone remains a single native grouped form.
- No SwiftData models, schema versions, relationships, business logic, navigation destinations, reminders or user data were changed.
- Swift 6.2.1 Linux parser check passed individually for 121 Swift files with zero syntax failures.
- Xcode build, Apple SDK API validation, Simulator/device visual checks and runtime tests were not possible because this environment is Linux and `xcodebuild` is absent. Do not treat the source parser check as a build.

## Appearance consistency correction (2026-12-03)

**Status: source edits applied; syntax parser passed. Xcode build/runtime verification remains unavailable in this Linux environment.**

- Added a shared `appTheme(_:)` scene-root modifier so the selected accent, Light/Dark appearance and text scale are applied consistently to the main window, independent macOS Settings window and menu-bar window.
- Removed accent/appearance/text-size values from the root `.id(...)` identity. Changing a theme no longer intentionally recreates the entire app content tree and risks resetting navigation or local view state; the day-boundary refresh token remains the identity trigger.
- Aligned the default accent preview swatch with `AppColors.pineJade` rather than the platform-dependent `Color.accentColor` fallback.
- No data models, schema versions, persistence formats or business rules changed.
- Re-parsed every Swift source file with Swift 6.2.1 on Linux; see the delivery note for the exact file count. This is a syntax check, not an Apple SDK build.

## iPhone dashboard — today's priorities deck (2026-12-04)

**Status: iOS and macOS builds succeed (`BUILD SUCCEEDED`). Runtime/device visual acceptance still pending (no iOS Simulator runtime in this environment).**

- Split «أولويات اليوم» out of the tasks box into its own prominent indigo card directly under the day deck. It mixes explicitly pinned tasks and habits, shows pending/done progress, type badges, habit time/cue/identity/streak, task priority/goal/overdue/completion time, and direct completion circles.
- Added an explicit «من أولويات اليوم» toggle to both `AddEditTaskView` and `AddEditHabitView`; opening either form from the priorities deck pre-enables it.
- Pin storage is a lightweight UserDefaults sidecar (`DailyPriorityStore`) keyed by UUID, so the frozen SwiftData schema and existing stores are untouched. Stale pins are ignored by filtering against current tasks/habits.
- Restored the execution surface tasks zone to a normal compact «مهام اليوم» list; priorities no longer replace it. Long-press any task/habit row to pin or unpin it.
- Pins are not yet included in backup JSON exports.

## iPhone tasks page — command surface (2026-12-04)

**Status: iOS and macOS builds succeed (`BUILD SUCCEEDED`). Runtime/device visual acceptance still pending.**

- Replaced the iPhone tasks top stack (quick-add card + separate scope rail + divider) with one `taskCommandDeck`: quick add, sliding scope capsules with counts, and a 3pt progress line inside a single 18pt-radius surface.
- Replaced the inset-grouped card list with a dense plain list: slim sticky section headers, custom rows with 44pt completion circle, priority dot, pinned-to-priorities flag, group chip, goal chip, relative date/overdue pill, completion time, and a subtle edit chevron.
- `اليوم` now separates pending tasks from a collapsible `N مهام منجزة اليوم` footer; overdue tasks stay a distinct crimson section with one-tap rollover.
- `قادمة` is grouped by day (`غداً`, `بعد غد`, then weekday/date) instead of a flat list.
- Added an active-filter rail (goal/group/sort) with one-tap removal and reset; the toolbar menu and search are unchanged.
- Rows support pin/unpin to «أولويات اليوم» from the context menu and leading swipe, alongside edit/delete/rollover.
- macOS workspace, TaskRow, sheets, undo banner, search, and all model/persistence behavior remain untouched.

## iPhone chrome polish — top island, completion rings, dead space (2026-12-04)

**Status: iOS and macOS builds succeed (`BUILD SUCCEEDED`). Device visual acceptance pending.**

- Removed the page-section logo from the global glass island (`AppRootView.globalPageIsland`); the island is now title + progress ring only, applied to every page. The ring uses a gradient stroke and soft glow.
- Rebuilt `CompletionButton` as a bordered ring: subtle inner fill + gradient border when pending, gradient fill + white check + halo when done, 28pt visual inside the 44pt hit target. Applies to tasks, habits, goals, and dashboard rows.
- Tasks page: replaced the `VStack { deck; List }` layout with `List { … }.safeAreaInset(edge: .top)` so the command deck no longer causes a duplicated nav/search inset and the large empty band above «اليوم» disappears.
- Scope counter pills now have a visible border and tinted count capsules when unselected, and a gradient capsule with shadow when selected.
- Deck progress `done/total` became a bordered capsule badge with an icon instead of plain text.

## Creative task rows + task icon suggestions (2026-12-04)

**Status: iOS and macOS builds succeed (`BUILD SUCCEEDED`). Device visual acceptance pending.**

- Added `TaskIconLibrary` / `TaskIconStore` / `TaskVisualResolver` (`Features/DailyTasks/Models/TaskIconLibrary.swift`): a 17-icon Arabic/English keyword library, UUID→symbol storage in `tasks.icons.v1` (UserDefaults sidecar, no schema change), and a resolver that prefers explicit icon → group icon/color → title suggestion → default.
- Tasks page rows rebuilt as timeline cards: a vertical rail with the task icon bubble (color + border), a soft tinted card, title/meta, and the completion ring at the trailing edge. Connectors join consecutive rows inside each section.
- `TaskRow` (goals + macOS) now shows the icon bubble and moves completion to the trailing edge.
- Dashboard rows (priority deck, iPhone plan, shared tasks section) now use the same icon bubble + trailing completion ring.
- Add/Edit task form gained an «الأيقونة» picker: automatic suggestion from the title plus all library icons; saved per task.
- Long-press task menu gained an «الأيقونة» submenu to change or reset the icon without opening the editor.

## Phase 11 — Visual themes: Frost, Aurora and Classic, with glass buttons and glass icons (2026-12-06)

**Status: Implemented in working copy. `swiftc -parse` passed across all Swift files (`ALL_SWIFT_PARSE_OK`). `xcodebuild` (macOS Debug/Release, iOS Simulator, `Phase09FeaturesTests`, `Phase10Tests`) could not be run in this CommandLineTools-only environment (no Xcode.app installed).**

### What Was Implemented
- **Theme Architecture (`AppVisualTheme`, `ThemeTokens`, `AmbientBackground`):**
  - Added `AppVisualTheme` (`classic`, `frost`, `aurora`) in `Core/Utilities/AppSettings.swift`, persisted via `AppSettingsKeys.visualTheme` and observed through `AppTheme` (`Core/DesignSystem/AppTheme.swift`), with zero SwiftData changes.
  - Added `Core/DesignSystem/ThemeTokens.swift` with Light, Dark, and `accessibilityReduceTransparency` tokens for Classic, Frost (REF-1), and Aurora (REF-2).
  - Added `Core/DesignSystem/AmbientBackground.swift` and wired `ScreenStyle.swift` (`appScreenBackground()`) and `AppColors.swift` to it; Aurora ribbons respect `accessibilityReduceMotion`.
  - Updated `CardStyle.swift` (`appCard()`, `appGroupedContainer()`, `appControlSurface()`, `appFieldSurface()`) so all cards, grouped containers, pills, and day-note fields adapt to the active theme.
- **Settings Switcher (`Features/Settings/VisualThemePicker.swift`, `SettingsView.swift`, `AppearanceCustomizationView.swift`):**
  - Added a `"المظهر"` section with three live-thumbnail theme preview cards (`Classic`, `Frost`, `Aurora`) alongside the independent `AppAppearance` (`النظام / فاتح / داكن`) segmented picker.
- **Shell & Buttons (`AppRootView.swift`, `GlassTabBar.swift`, `ScreenStyle.swift`, `ButtonStyles.swift`, `CompletionButton.swift`, `HabitCheckControl.swift`, `UndoBanner.swift`, `EmptyStateView.swift`):**
  - Upgraded `SheetIslandHeader`, `PrimaryButtonStyle`, `SecondaryButtonStyle`, `DestructiveButtonStyle`, `FloatingAddButton`, `CompletionButton`, and `CountRingButton` to system glass (`.buttonStyle(.glass)`, `.glassProminent`, `.glassEffect(.regular.interactive(), in:)`) for Frost/Aurora with `< 26.0` fallbacks and `44×44pt` hit targets, while keeping Classic intact.
- **Glass Icons (`Core/DesignSystem/GlassIcon.swift`, `IconTile.swift`, `TaskIconLibrary.swift`, `HabitRow.swift`):**
  - Implemented `GlassIcon(symbol:tint:size:)` as a dual-layer vector SwiftUI view (offset glowing gradient back layer + frosted glass foreground with 1px top-leading white specular stroke + hierarchical/palette SF Symbol).
  - Wired `IconTile`, `TaskIconBubble`, `HabitRow`, and `EmptyStateView` to render `GlassIcon` in Frost and Aurora.
- **Hybrid Glass Decision:**
  - System glass for chrome/controls (tab bar, toolbars, sheets, menus, `.buttonStyle(.glass)` / `.glassProminent`, `CompletionButton`, `CountRingButton`).
  - Custom frosted surface (`Material` + vertical gradient + 1pt top specular highlight + dual soft shadows) for **Frost** cards/panels and inset pill fields.
  - Strong-blur frosted glass surface for **Aurora** cards/panels (to guarantee 4.5:1 text contrast over vivid indigo/pink ribbons and smooth 30+ row scrolling), while chrome/controls use system glass.

## Unified System Development — Activity & Progress Engine Wiring (2026-12-09)

**Status: Implemented in working copy. All 188 `.swift` files are registered in `app Project.xcodeproj/project.xcproj` and pass `swiftc -parse` (exit code `0`). `xcodebuild` / Simulator tests could not be run (no `Xcode.app` installed; CommandLineTools only).**

### What Was Completed
- **Project Registration (`app Project.xcodeproj/project.xcproj`):**
  - Registered `Core/Progress/ActivityProgressEngine.swift` (under `Core/Progress`), `Features/Habits/Models/LibraryModels.swift` (under `Features/Habits/Models`), and `Features/DailyTasks/Logic/TaskReminderService.swift` (under `Features/DailyTasks/Logic`) — `188/188` Swift files registered, `0` unregistered.
- **Single Source of Truth Wiring (`ActivityProgressEngine`):**
  - Routed all remaining direct `task.toggle()` and `habit.toggle(...)` call sites through `ActivityProgressEngine.toggleTask`, `ActivityProgressEngine.toggleHabit`, and `ActivityProgressEngine.markHabitCompleted` across:
    - `App/AppRootView.swift` (notification action completion)
    - `App/PersonalOSApp.swift` (macOS MenuBarExtra)
    - `Features/Dashboard/DashboardView.swift` (9 task & habit completion/repair sites)
    - `Features/Dashboard/TodayFocusCard.swift`
    - `Features/DailyTasks/DailyTasksView.swift` & `Features/DailyTasks/TaskRow.swift`
    - `Features/Habits/HabitsView.swift`, `Features/Habits/HabitRow.swift`, & `Features/Habits/AdhkarView.swift`
    - `Features/Goals/GoalsView.swift`
    - `Features/AppIntents/PersonalOSIntents.swift`
- **Verification:**
  - `grep` across `App/` and `Features/` confirmed `0` remaining UI/Intent callers bypassing `ActivityProgressEngine`.
  - `find App Core Features Tests -name '*.swift' -print0 | xargs -0 swiftc -parse` → exit code `0`.
  - Standalone `swiftc` test binary (`/tmp/quick_capture_tests`) → `21 passed, 0 failed`.

## Unified Engine Completion & Integration Verification (2026-12-10)

**Status: End-to-end engine wiring and integration XCTests implemented in working copy. `swiftc -parse` passed (`exit code: 0`). Live `xcodebuild test` remains pending in Xcode (CommandLineTools-only environment).**

### What Was Completed
- **Reading Integration (`PDFBookReaderView.swift`, `BookProgressUpdateSheet.swift`, `ActivityProgressEngine.swift`):**
  - Routed PDF reader and manual book progress sheet saves through `ActivityProgressEngine.recordReadingSession`, with automatic `LibraryBook` lookup via `linkedHabitID` so reading sessions update books, habits, goals, and the idempotent activity/reward ledger together.
- **Adhkar Integration (`AdhkarView.swift`):**
  - Wired `tapCounter` and `completeLinkedHabit` through `ActivityProgressEngine.completeAdhkarSession` so progress persists, `AdhkarHistoryStore` records one session per `(period, dayKey)`, and repeated notifications remain idempotent.
- **Recovery Integration (`BadHabitRecoveryModels.swift`, `BadHabitSOSView.swift`, `ActivityProgressEngine.swift`):**
  - Added `BadHabitRecoveryEvent.Kind.cravingLogged` and `ActivityProgressEngine.recordRecoveryEvent` (`isPrivate: true`, `xpAmount: 0`), routing `BadHabitSOSView` resistance and slip actions through the unified engine while keeping historical clean days and privacy intact.
- **Task-Goal Restore (`DeletedTaskSnapshot.swift`, `DailyTasksView.swift`):**
  - Moved `GoalTaskLink` restoration directly into `DeletedTaskSnapshot.restore(in:)` so restoring a deleted task always preserves its goal relationship.
- **Integration XCTest Suite & Audit Docs:**
  - Created and registered `Tests/PersonalOSTests/UnifiedSystemIntegrationTests.swift` covering Scenarios A–F, Reward Ledger idempotency, double backup restore, missing PDF safety, and `DayKey` timezone boundaries.
  - Added `PERSONAL_OS_UNIFIED_SYSTEM_BLUEPRINT.md` and `PERSONAL_OS_DATA_INTEGRITY_AUDIT.md`.

## Personal OS 2.0 — Phase 5: Tasks & Goals Intelligence (2026-12-10)

**Status: Implemented in working copy (`AppSchemaV7` frozen, tab bar preserved). `swiftc -parse` passed (`PARSE_OK`, exit code `0`). Live `xcodebuild test` remains pending in Xcode.**

### What Was Completed
- **Tasks Intelligence (`Features/DailyTasks/Logic/TaskIntelligenceEngine.swift`, `TaskRow.swift`, `AddEditTaskView.swift`):**
  - Added subtasks (`TaskSubtask`), smart recurrence rules (`TaskRecurrenceFrequency`), and task dependencies (`blockedByTaskIDs`) with BFS cycle detection (`wouldCreateCycle`).
  - Wired `ActivityProgressEngine.toggleTask` to spawn the next recurring occurrence once per cycle (carrying over group, subtasks reset to incomplete, priority, time/duration metadata, and goal link).
  - Wired `ActivityProgressEngine.cleanupOrphansForDeletedTask` to clean up `TaskIntelligencePersistence` and remove dangling dependency references.
- **Goals Intelligence (`Features/Goals/Logic/GoalIntelligenceEngine.swift`, `GoalDetailView.swift`, `GoalsView.swift`):**
  - Added `GoalSignalWeights` (`الذكي`, `متوازن`, `التنفيذ`) normalized across active signals and `GoalCompletionForecast` (daily velocity, estimated completion date, remaining days, and `GoalPaceStatus`).
  - Added the completion forecast & weight preset UI to `GoalDetailView` (iOS & macOS) and updated `GoalsView` progress calculations to use `GoalIntelligenceEngine.weightedFraction`.
- **Tests & Project Registration (`Tests/PersonalOSTests/Phase5IntelligenceTests.swift`, `app Project.xcodeproj/project.xcproj`):**
  - Added 4 unit tests covering subtasks, dependency cycle detection, recurring task spawning idempotency, and weighted goal forecast.

## Personal OS 2.0 — Phases 6–10: Library, Analytics, Wellbeing, Finance/Collections & AppIntents (2026-12-10)

**Status: Implemented in working copy (`AppSchemaV10` frozen, tab bar preserved). `swiftc -parse` passed across `App Core Features PersonalOSWidgets Tests` (`PARSE_OK`, exit code `0`). Live `xcodebuild test` remains pending in Xcode.**

### What Was Completed
- **Phase 6 (`Features/Library/LearningKnowledgeEngine.swift`, `MyLibraryView.swift`):** Courses/lessons tracking, notes/highlights/quotes linked to books/courses/goals/habits, and full-text knowledge search (`LearningKnowledgeStore`).
- **Phase 7 (`Features/Analytics/AnalyticsCenterEngine.swift`, `AnalyticsCenterView.swift`):** Unified D/W/M/Y/Custom analytics snapshots and non-automatic weekly/monthly review workflow.
- **Phase 8 (`Features/Wellbeing/WellbeingIntelligenceEngine.swift`, `WellbeingCenterView.swift`):** Focus session logging, non-punitive recovery tools, Adhkar history, sleep–habit patterns, and evidence-backed insights.
- **Phase 9 (`Features/Finance/Logic/FinanceExpansionEngine.swift`, `Features/Collections/CollectionsEngine.swift`, `CollectionsView.swift`):** Savings-to-goal ID linking, confirmed/expected/estimated cashflow forecasts, multi-currency conversion, and collections/assets organization.
- **Phase 10 (`Features/AppIntents/PersonalOSIntents.swift`):** Added `CompleteTaskIntent`, `LogFocusSessionIntent`, and `TodaySummaryIntent` routed through `ActivityProgressEngine`, `WellbeingIntelligenceEngine`, and `WidgetSync.refresh`.
- **Integration, Orphan Cleanup & Tests (`ActivityProgressEngine.swift`, `DashboardView.swift`, `Phase6To10Tests.swift`, `project.xcproj`):** Wired goal/habit orphan cleanup across all new stores, exposed the 4 new centers via Dashboard → `"المراكز"`, added `Phase6To10Tests`, and registered all 9 new files in `project.xcproj`.

## Personal OS 2.0 — Phase 11: Version 2.0 Release Readiness (2026-12-10)

**Status: Implemented in working copy (`MARKETING_VERSION = 2.0.0`, `CURRENT_PROJECT_VERSION = 2`, `BackupFile.currentVersion = 9`, `AppSchemaV10` frozen, tab bar preserved). `swiftc -parse` verified; live `xcodebuild test` and Instruments profiling remain pending in Xcode.**

### What Was Completed
- **Phases 6–9 Backup & Merge Restore (`BackupModels.swift`, `BackupService.swift`):** Added optional v9 backup fields and non-destructive merge restore for `learningCourses`, `knowledgeEntries`, `analyticsReviews`, `focusSessions`, `financeSavingsGoalLinks`, `financeCurrencyRates`, and `collections` while preserving v1–v8 compatibility.
- **Release Version Bump (`project.xcproj`):** Bumped `MARKETING_VERSION` to `"2.0.0"` and `CURRENT_PROJECT_VERSION` to `"2"` for `app Project`, `PersonalOSTests`, and `PersonalOSWidgetsExtension`.
- **Release Readiness Tests (`Tests/PersonalOSTests/Phase11ReleaseReadinessTests.swift`):** Added round-trip + idempotency backup tests for Phases 6–9 sidecars and scale/performance checks on `AnalyticsCenterEngine` and `DailyPlannerEngine`.
