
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
