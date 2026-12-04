# Personal OS — Design & Layout Reconstruction Roadmap

> **Status: Core Reconstruction Implemented (Dashboard, Habits, Tasks, Goals, Design System).**
> Xcode build/test verification and runtime visual inspection remain to be run on a Mac with Xcode installed.

---

## Completed Reconstruction Scope

| Step | Scope | Key Deliverables |
|---|---|---|
| **1. Design System** | `Core/DesignSystem/*` (`AppColors`, `AppRadius`, `CardStyle`, `ListRowStyle`, `TimelinePrimitives`) | Restrained "Precision Ink & Quiet Surface" palette, `appGroupedContainer()`, `appCompactRow()`, tighter `14pt` radii, refined `CountdownRing` & `DeadlinePill`. |
| **2. Dashboard** | `Features/Dashboard/DashboardView.swift`, `TodayHeroCard.swift` | Real daily command center with direct task/habit completion, `"يوم مزدحم"` toggle, nearest goal with inline linked tasks, macOS 2-column workspace, and compact iPhone flow. |
| **3. Habits** | `Features/Habits/HabitsView.swift`, `HabitRow.swift` | Compact `HabitRow`, iPhone `.insetGrouped` list with compact progress strip, macOS 2-pane split with live Inspector (7d/30d stats + 49-day `ActivitySquaresGrid`). Preserved `HabitLogService` & `"عوّض"`. |
| **4. Tasks** | `Features/DailyTasks/DailyTasksView.swift`, `TaskRow.swift` | Compact `TaskRow`, `Today/Overdue/Upcoming/Completed/All` scope picker, Group & Goal-linked filters, Sort, inline Quick-Add, macOS Task Inspector with `GoalPickerView`. Preserved `DeletedTaskSnapshot`. |
| **5. Goals** | `Features/Goals/GoalsView.swift`, `GoalRow.swift`, `GoalDetailView.swift` | Overview strip, data-driven macOS Gantt timeline (single outer `GeometryReader`) + live Inspector with inline linked tasks, iPhone horizon-grouped vertical timeline. Preserved `GoalLinkService` & `GoalTaskPickerView`. |

---

## Proposed SwiftData V4 Enhancements (Not Yet Implemented — Requires Approval)

1. **Task Priorities (`DailyTask.priorityRaw: Int`)**:
   - Currently `DailyTask` has no priority property (`id`, `title`, `day`, `isDone`, `completedAt`, `groupID`, `createdAt`).
   - **Proposal:** Add `AppSchemaV4` with `priorityRaw: Int = 0` (`none`, `low`, `medium`, `high`) using lightweight migration (default value `0` preserves all existing tasks without data loss).
2. **Goal Milestones (`GoalMilestone` model)**:
   - Currently `Goal` derives progress solely from `GoalTaskLink` -> `DailyTask`.
   - **Proposal:** Add `GoalMilestone` (`id`, `goalID`, `title`, `sortOrder`, `isCompleted`, `targetDate`) in `AppSchemaV4` with lightweight additive migration.

---

## Verification Gate (Pending Xcode Environment)
1. Build macOS Debug & Release + iOS Simulator `build-for-testing`.
2. Run full `PersonalOSTests` suite (68 tests).
3. Visually inspect Light/Dark mode, Arabic RTL, Dynamic Type, VoiceOver, and window resizing on macOS and iPhone Simulator.
