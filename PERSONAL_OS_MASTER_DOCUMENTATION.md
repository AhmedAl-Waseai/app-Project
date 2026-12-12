# Personal OS — Master Product, Design, Features & Technical Knowledge Base

> **Document Purpose:** Definitive product, UX/UI, and technical operational reference for **Personal OS**, derived directly from a full-codebase audit of `app Project`.  
> **Target Audience:** AI models, iOS/macOS engineers, product architects, UX/UI designers, QA reviewers, and product managers.  
> **Codebase Snapshot:** Xcode Project `app Project.xcodeproj` | Product Name: `Personal OS` (`PersonalOS.app`) | Bundle ID: `com.ahmedalwaseai.personalos` | SwiftData Schema: `AppSchemaV6`.

---

## Status Legend (Used Throughout This Document)

Every feature and capability in this knowledge base is tagged with one of the following verified statuses:

| Status | Meaning |
|---|---|
| **IMPLEMENTED** | Working functionality verified in the current source code (UI + logic + persistence). |
| **PARTIALLY IMPLEMENTED** | Core code exists, but important wiring, target configuration, or downstream parts are incomplete. |
| **UI ONLY** | Interface elements exist without verified complete underlying functionality. |
| **PLANNED** | Documented in roadmap/notes or stubbed in config, not yet implemented. |
| **NOT FOUND** | No evidence of this feature in the current codebase. |
| **NEEDS VERIFICATION** | Static evidence is insufficient to confirm runtime behavior without executing in Xcode. |

---

## PART 1 — PROJECT AUDIT & TECHNICAL ARCHITECTURE

### 1.1 Project Directory Structure

```text
app Project/
├── App/
│   ├── PersonalOSApp.swift          # @main entry point, WindowGroup, macOS Settings & MenuBarExtra, Cmd+1..6
│   ├── AppDelegate.swift            # UNUserNotificationCenterDelegate (iOS/macOS) for habit reminder actions
│   ├── AppRootView.swift            # Root shell: iOS TabView + QuickComposerOverlay; macOS Emerald Rail Sidebar
│   ├── AppSectionView.swift         # Maps AppSection enum cases to root Feature views
│   ├── AppSchema.swift              # Active SwiftData PersistentModel list (20 models)
│   ├── AppSchemaVersions.swift      # VersionedSchema V1..V6 + AppMigrationPlan (backfillV2 + lightweight V3..V6)
│   ├── AppModelContainer.swift      # Persistent ModelContainer opener (cloudKitDatabase: .none) + in-memory test helper
│   ├── AppConfig.swift              # Sync config (cloudKitContainerID = nil)
│   └── WidgetSync.swift             # Debounced (750ms) ModelContext.didSave -> WidgetSnapshot + WidgetCenter reload
├── Core/
│   ├── DesignSystem/                # 27 SwiftUI tokens, modifiers, charts, cards, rings, and Gallery
│   ├── Navigation/                  # AppSection, AppRouter, AppShell, GlassTabBar (legacy/preview)
│   ├── Shared/                      # WidgetSnapshot.swift (App Group: group.com.ahmedalwaseai.personalos)
│   └── Utilities/                   # AppSettings, AppLocale, DayKey, ArabicCount, DailyPriorityStore
├── Features/
│   ├── AppIntents/                  # PersonalOSIntents.swift (AddTaskIntent, CompleteHabitIntent, AppShortcuts)
│   ├── DailyTasks/                  # Models/, Logic/, DailyTasksView, AddEditTaskView, TaskRow, SummaryCard
│   ├── Dashboard/                   # DashboardView, TodayHeroCard, TodayFocusCard
│   ├── Finance/                     # Models/, Logic/, FinanceView, QuickEntry, Editor, Setup, MonthlyReport, SummaryCard
│   ├── Goals/                       # Models/, Logic/, GoalsView, GoalDetailView, GoalEditorView, Pickers, SummaryCard
│   ├── Groups/                      # Models/, Logic/, GroupsManagerView, GroupEditorView, GroupPicker, SectionHeader
│   ├── Habits/                      # Models/, Logic/, HabitsView, AddEditHabitView, HabitReportView, History, Timer, etc.
│   ├── Onboarding/                  # OnboardingView.swift (3-step RTL onboarding)
│   ├── Settings/                    # SettingsView, AppearanceCustomizationView, Backup/ (BackupService, Models, Document)
│   └── Sleep/                       # Models/, Logic/, SleepView, SleepChartsView, Editors, HabitLinkSheet, SummaryCard
├── Resources/
│   ├── Assets.xcassets/             # AppIcon + 4 alternate icons (Pine, Midnight, Amber, Plum), AccentColor, BrandBackground, BrandCard
│   └── PrivacyInfo.xcprivacy        # UserDefaults reason CA92.1; NSPrivacyTracking = false
├── Tests/
│   └── PersonalOSTests/             # 12 XCTest files covering logic, migrations, navigation, sleep, finance, stress
├── Tools/                           # make-icon.swift, run-logic-checks.sh, LogicChecks/main.swift
├── Widgets/                         # PersonalOSWidgets.swift + SETUP.md (not yet attached to an Xcode Widget target)
└── app Project.xcodeproj/           # project.xcproj (JSON-format Xcode project), workspace, schemes
```

### 1.2 Targets, Build Configuration & Deployment Targets

Verified from `app Project.xcodeproj/project.xcproj`:

| Property | `app Project` (Main App) | `PersonalOSTests` (Unit Tests) |
|---|---|---|
| **Product** | `PersonalOS.app` (`wrapper.application`) | `PersonalOSTests.xctest` (`wrapper.cfbundle`) |
| **Bundle ID** | `com.ahmedalwaseai.personalos` (Debug & Release) | `com.ahmedalwaseai.personalos.tests` |
| **Display Name** | `Personal OS` | — |
| **Supported Platforms** | `iphoneos`, `iphonesimulator`, `macosx`, `xros`, `xrsimulator` | `iphoneos`, `iphonesimulator`, `macosx` |
| **Device Family** | `1,2,7` (iPhone, iPad, visionOS) | `1,2` (iPhone, iPad) |
| **iOS Deployment Target** | `27.0` (Project default: `27.2`) | `27.0` |
| **macOS Deployment Target** | `27.0` | `27.0` |
| **Swift Version** | `5.0` (`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY = YES`) | `5.0` |
| **Sandboxing & Groups** | `ENABLE_APP_SANDBOX = YES`, `REGISTER_APP_GROUPS = YES` | — |
| **Development Localization** | `ar` (Arabic) | — |
| **HealthKit Usage Key** | `INFOPLIST_KEY_NSHealthShareUsageDescription` configured in Arabic | — |
| **Alternate App Icons** | `AppIconPine AppIconMidnight AppIconAmber AppIconPlum` (iOS) | — |
| **Widget Target** | **NOT FOUND** in `project.xcproj` (code exists in `Widgets/`, requires manual target creation per `Widgets/SETUP.md`) | — |

### 1.3 Persistence & Database Architecture

Personal OS uses **SwiftData** (`AppModelContainer.swift`) with an explicit `SchemaMigrationPlan` (`AppSchemaVersions.swift`) spanning 6 schema versions:

- **V1 (`1.0.0`):** `Habit`, `HabitLog`, `ItemGroup`, `DailyTask`.
- **V2 (`2.0.0` — Custom Migration `backfillV2`):** Introduced timezone-independent logical day keys (`DayKey`, `yyyy-MM-dd`) and `HabitSchedulePeriod` to preserve historical schedules, plus deduplication of `HabitLog` entries per `(habit, day)`.
- **V3 (`3.0.0` — Lightweight):** Added `Goal` and `GoalTaskLink` (ID-based linking to avoid altering `DailyTask`).
- **V4 (`4.0.0` — Lightweight):** Added `HabitConfig` (habit kinds & targets), `HabitProgressEntry` (daily counts & notes), and `TaskMeta` (task priorities).
- **V5 (`5.0.0` — Lightweight):** Added `SleepLog`, `SleepSchedule`, and `SleepHabitLink`.
- **V6 (`6.0.0` — Lightweight):** Added `FinanceAccount`, `FinanceCategory`, `FinanceTransaction`, `FinanceDayStatus`, `FinanceCategorizationRule`, `FinanceBudget`, and `FinanceObligation`.

**Database Error Handling (`PersonalOSApp.swift`):** If `AppModelContainer.open()` fails in production, the app **never** silently falls back to an in-memory store; it renders `DatabaseErrorView` with a retry button so user data is never masked or lost.

**Secondary `UserDefaults` Persistence Stores:** Several modular extensions store lightweight metadata outside SwiftData to avoid breaking frozen schemas:
- `DailyPriorityStore` (`dashboard.dailyPriorities.v1`): Pinned task/habit IDs for Dashboard Priorities.
- `TaskIconStore` (`task.icons.v1`): Manual SF Symbol overrides per task.
- `TaskPlanMetaStore` (`task.planMeta.<UUID>`): Optional task time & estimated duration.
- `HabitManagementPersistence` (`phase04.habit.meta.v1`): Habit archive flag, flexible weekly target, planned rest weekdays.
- `HabitReminderPersistence` (`phase07.habit.extraReminders.v1`): Additional daily reminder times per habit.
- `GoalRoutinePersistence` (`personalos.goals_routines.state.v1`): `GoalExtendedData` (measurable targets, milestones, linked habit IDs, history) and `Routine` / `RoutineDayLog`.
- `RewardPersistence` (`personalos.rewards.state.v1`): Peak XP, unlocked badges, achievement history, personal records.
- `AppSettingsKeys`: Theme, color identity, accent, text size, language, user display name, onboarding, busy-day key, gamification/garden toggles, quiet hours, section order, dashboard card order/visibility, app icon, finance setup.

### 1.4 Outdated Existing Documentation Warning

Several root markdown files (`README.md`, `REVIEW.md`, `DESIGN_ROADMAP.md`, `PHASE_HANDOFF.md`) reflect earlier project phases:
- `README.md` still states that Finance is a future vision and that the app is Arabic-only. **In reality**, both **Finance** (`AppSchemaV6`) and **Sleep** (`AppSchemaV5`), as well as **Arabic/English bilingual switching** (`AppLanguage`), are **IMPLEMENTED** in the current codebase.
- `GlassTabBar.swift` exists in `Core/Navigation/`, but `AppRootView.swift` on iOS currently uses a native `TabView` with `MinimizingTabBar` (`.tabBarMinimizeBehavior(.onScrollDown)` on iOS 26+), and macOS uses a custom Emerald Rail Sidebar (`macSidebarRail`).

---

## PART 2 — PRODUCT IDENTITY & VISION

### 2.1 Concise Product Definition (AI Starting Context)

> **Personal OS** is an Arabic-first (bilingual Arabic RTL / English LTR), local-first personal operating system built with SwiftUI and SwiftData for iPhone, iPad, and Mac. It unifies **Daily Tasks**, **Atomic Habits & Routines**, **Variable-Income Finance**, **Sleep & Recovery**, and **Long-Term Goals** into one cohesive workspace with a shared design system, local smart engines, and zero external data transmission.

### 2.2 Product Identity & Philosophy

- **What Personal OS Is:** A modular personal management environment where daily execution (tasks, habits, routines), personal well-being (sleep), financial cash flow (variable & fixed income, expenses, budgets), and long-term direction (goals) coexist in one native Apple-ecosystem app.
- **Problem It Solves:** Eliminates fragmentation across separate to-do apps, habit trackers, budget spreadsheets, and sleep logs—while specifically solving two underserved needs in Arabic-speaking markets:
  1. **Guilt-free, culturally aware habit building:** Supports Atomic Habits (identity, cue, 2-minute minimum version), prayer-time cue presets, "Busy Day" mode, pause/skip without breaking streaks, and non-punitive gamification.
  2. **Variable-income financial clarity:** Built from the ground up for daily, freelance, commission, and mixed earners (not just fixed monthly salaries), with bilingual Arabic/English + Yemeni/Gulf dialect natural-language entry.
- **Target Audience:** Arabic- and English-speaking individuals, freelancers, students, and professionals on iPhone, iPad, and Mac who want structured daily execution without cloud lock-in or subscription bloat.
- **How Modules Work Together:**
  - **Dashboard** aggregates today's tasks, habits, pinned priorities, nearest goal, finance summary, sleep summary, and `HabitSmartEngine.nextBestAction`.
  - **Tasks ↔ Goals:** Tasks link to Goals via `GoalTaskLink`, automatically driving Goal completion progress.
  - **Habits ↔ Goals:** Goals can link to Habits (`GoalExtendedData.linkedHabitIDs`) and Routines (`RoutineStep.linkedHabitID`) so completing a routine step can auto-complete its linked habit.
  - **Habits ↔ Sleep:** Habits can be linked to Sleep (`SleepHabitLink`) as wind-down, early wake, morning routine, or sleep-related habits, and surfaced after solving the Smart Challenge Alarm.
  - **Unified Reports Hub (`HabitReportView`):** Combines Habits, Finance, and Sleep analytics under one 3-tab report sheet.

### 2.3 Current Capabilities vs. Long-Term Vision

| Capability Area | Current Status | Notes |
|---|---|---|
| **Tasks, Habits, Routines, Goals** | **IMPLEMENTED** | Full CRUD, SwiftData persistence, smart engines, reports |
| **Sleep & Recovery + HealthKit Read** | **IMPLEMENTED** | Manual logs, schedules, charts, insights, Challenge Alarm, iOS HealthKit import |
| **Variable-Income Finance + Smart Entry** | **IMPLEMENTED** | 9 income patterns, 3-tier categorization, accounts, budgets, obligations, monthly report |
| **Gamification & Virtual Garden** | **IMPLEMENTED** | XP, levels, 8 badges, challenges, 5 garden stages (toggleable in Settings) |
| **Widgets (Home / Lock Screen)** | **PARTIALLY IMPLEMENTED** | Code ready (`PersonalOSWidgets.swift`, `WidgetSync.swift`), Xcode Widget target not yet added |
| **iCloud / CloudKit Sync** | **PLANNED** | `AppConfig.cloudKitContainerID = nil`; `cloudKitDatabase: .none` |
| **Learning & Collections Modules** | **PLANNED** | Mentioned in `README.md` vision; **NOT FOUND** in codebase |
| **Apple Watch App** | **NOT FOUND** | No Watch target; Apple Watch sleep data only enters via Apple Health on iOS |

---

## PART 3 — COMPLETE FEATURE INVENTORY

### 3.1 Home / Dashboard (`Features/Dashboard/`)

- **Status:** **IMPLEMENTED**
- **Main Screen:** `DashboardView.swift` (plus `TodayHeroCard.swift`, `TodayFocusCard.swift`).
- **iOS Structure (Daily Command Center):**
  1. `iPhoneWelcomeHeader`: Time-of-day Arabic greeting (`صباح الخير` / `نهارك سعيد` / `مساء الخير` / `ليلة هادئة`) + optional `userDisplayName`, Gregorian/Arabic date, Settings button, Notifications/Tasks bell with pending dot, Profile/Rewards avatar button, and Streak/XP pill.
  2. **7 Reorderable & Toggleable Cards (`DashboardCardID`):**
     - `dayDeck` (`iPhoneDayDeck`): Combined Tasks + Habits progress ring (`done/total`, `%`), separate Tasks & Habits progress bars, and `HabitSmartEngine.nextBestAction` banner.
     - `priorities` (`iPhonePrioritiesDeck`): Explicitly pinned tasks and habits (`DailyPriorityStore`), inline completion buttons, priority badges, overdue pills, and `+` menu to add priority task/habit.
     - `execution` (`iPhoneExecutionSurface`): Today's tasks (with inline quick-add) + 2-column grid of compact habit cards with mini progress rings.
     - `finance` (`DashboardFinanceSummaryCard`): Monthly net cash flow, confirmed income vs. expenses, quick `+ Income` / `+ Expense` buttons, tap to open Finance.
     - `goalRunway` (`iPhoneGoalRunway`): Nearest active goal with `CountdownRing`, `DeadlinePill`, progress bar, and next linked pending task.
     - `insights` (`iPhoneInsightGrid`): 2-tile grid — `weekRhythmTile` (7-day combined bar chart) and `deadlinesTile` (overdue vs. upcoming task counts).
     - `sleep` (`DashboardSleepSummaryCard`): Last night's sleep duration, target comparison, quick log button, tap to open Sleep (default position: **last**).
- **macOS Structure (Spatial Command Canvas):**
  - `macOSCommandHeader`: Greeting, streak/XP pill, Busy Day (`يوم مزدحم`) toggle, 4 quick-action pills (Task, Habit, Transaction, Sleep).
  - `macOSTelemetryStrip`: 5 adaptive KPI tiles (Unified Today Ring, Habits Momentum `/100`, Finance Net Cashflow, Sleep 7-Day Average, Active Goals).
  - `macOSAdaptiveWorkspace`: Switches between **3-column** (`>= 1040pt`), **2-column** (`720–1039pt`), and **1-column** (`< 720pt`) layouts using `MacWorkspaceSizeClass`.
- **Empty State:** Shows `iPhoneEmptyCanvas` (iOS) or `TodayHeroCard` + `getStartedCard` (macOS) with 3 launchpad tiles (Task, Habit, Goal) and a 3-step "How it works" guide.

---

### 3.2 Habits & Routines (`Features/Habits/`)

- **Status:** **IMPLEMENTED**
- **Main Screen:** `HabitsView.swift` | **Forms/Subviews:** `AddEditHabitView.swift`, `HabitRow.swift`, `HabitHistoryView.swift`, `HabitReportView.swift`, `HabitCalendarOverviewView.swift`, `FocusTimerView.swift`.
- **Habit Creation & Editing (`AddEditHabitView`):**
  - **6 Built-in Quick Templates:** Fajr prayer, 8 cups water, 20m reading, 30m walk/exercise, morning adhkar, early sleep before 11 PM.
  - **Smart Auto-Suggestion:** `HabitIcons.catalog` (50+ icons with Arabic/English keywords and normalized Arabic matching) auto-selects icon and color as the user types the habit name.
  - **4 Habit Kinds (`HabitKind`):**
    1. `done` (نعم / لا): Binary completion.
    2. `counted` (بعدد): Numeric target + custom unit (e.g., 8 cups); auto-completes `HabitLog` when `count >= targetCount`.
    3. `duration` (بمدة): Minute target; supports `FocusTimerView` / `HabitFocusTimerSheet` countdown timer.
    4. `negative` (تجنب عادة): Avoidance habit ("clean day" tracking with gentle reset option).
  - **Atomic Habits Fields:** `identity` ("أنا شخص..."), `cue` ("بعد ما..." with 7 prayer-time/routine quick chips), `minimumVersion` (2-minute rule shown in Busy Day mode).
  - **Scheduling:** Weekday picker (`1...7`, presets: Every day, Workdays, Weekend), historical `HabitSchedulePeriod` (editing schedule creates a new period from today without corrupting past reports), **Flexible Weekly Target** (`1...7` times/week via `HabitManagementPersistence`), and **Archive** toggle.
  - **Reminders (`HabitReminder`):** Primary time + unlimited `extraReminders`, local `UNUserNotificationCenter` scheduling up to 7 days ahead (respecting iOS 60-notification global budget), **Quiet Hours** filtering (`QuietHoursConfig`), interactive notification actions (`COMPLETE_HABIT`, `SNOOZE_15`, `SNOOZE_60`), and automatic refresh on completion/edit/archive/delete.
- **Tracking, Streaks & Calculations:**
  - `DayKey` (`yyyy-MM-dd`) prevents timezone/DST drift.
  - `currentStreak` & `bestStreak` skip unscheduled and paused/skipped days without breaking.
  - `HabitPause`: `pause(from:)`, `resume(on:)`, `skip(day:)` using sentinel `[0]` in `HabitSchedulePeriod`.
  - `isAtRisk` ("Don't miss twice" rule) + 1-tap `"عوّض"` (recover last missed scheduled day).
  - `HabitStrength` (Loop-style exponential moving average, `0.5^(1/13)` decay).
  - `HabitSmartEngine`: Momentum score (`0–100`, 60% 7-day + 40% 30-day), at-risk list, reminder conflict detection (`<= 15m` gap), and `nextBestAction`.
- **Routines (`HabitsRoutinesWorkspaceView`):**
  - Integrated into Habits via a segmented switcher (`العادات` | `الروتين`).
  - Supports Morning, Evening, and Custom routines with ordered `RoutineStep`s, durations, optional `linkedHabitID` (auto-completes linked habit when step is checked), skip step, and 3 built-in + custom reusable templates (`RoutineEngine`).
- **Undo & Edge Cases:** Deleting a habit shows an 8-second `UndoBanner` (`DeletedHabitSnapshot`) that restores the habit, its logs, config, progress entries, and schedule periods.

---

### 3.3 Goals (`Features/Goals/`)

- **Status:** **IMPLEMENTED**
- **Main Screen:** `GoalsView.swift` | **Subscreen:** `GoalDetailView.swift`, `GoalEditorView.swift`, `GoalRow.swift`, `GoalPickerView.swift`, `GoalTaskPickerView.swift`.
- **Capabilities:**
  - **Statuses (`GoalStatus`):** `active`, `paused`, `completed`, `archived`.
  - **Measurable Targets (`GoalMeasurableTarget`):** Optional numeric `targetValue`, `currentValue`, and `unit` (increment/decrement directly from Inspector or Detail view).
  - **Milestones (`GoalMilestone`):** Checklist of milestones inside `GoalExtendedData`, plus **Smart Breakdown** (`GoalSmartEngine.smallStepBreakdown`) that generates 4 actionable starter milestones for unlinked goals.
  - **Linked Tasks & Habits:** Tasks linked via `GoalTaskLink` (1 goal max per task, orphan pruning on appear); habits linked via `GoalExtendedData.linkedHabitIDs`.
  - **Combined Progress (`GoalSmartEngine.combinedFraction`):** Averages all active signals (measurable target fraction, milestone completion fraction, linked tasks fraction, and 7-day average of linked habits). Returns `1.0` if `goal.isCompleted`.
  - **Timelines:**
    - **iPhone:** Overview filter strip (`نشطة`, `متأخرة`, `مكتملة`) + vertical horizon-grouped cards (`متأخرة`, `هذا الأسبوع`, `هذا الشهر`, `لاحقاً`, `بلا موعد محدد`, `مكتملة`).
    - **macOS:** 5-tile KPI strip + data-driven horizontal Gantt-style visual timeline (`macOSVisualTimeline`) with `"خط اليوم"` vertical needle + live `GoalInspectorPane`.
  - **Goal History:** `GoalHistoryEvent` log tracks creation, status changes, and smart breakdowns.

---

### 3.4 Tasks (`Features/DailyTasks/`)

- **Status:** **IMPLEMENTED**
- **Main Screen:** `DailyTasksView.swift` | **Editor:** `AddEditTaskView.swift` | **Row:** `TaskRow.swift`.
- **Capabilities:**
  - **Creation:** Inline Quick-Add bar (with Today/Tomorrow selector on iOS) or full `AddEditTaskView` sheet.
  - **Fields:** `title`, `day` (normalized to `startOfDay`), `groupID`, `TaskPriority` (`none`, `low`, `medium`, `high` via `TaskMeta`), `isPriorityToday` pin (`DailyPriorityStore`), optional `reminderMinutes` & `estimatedMinutes` (`15/30/45/60m` via `TaskPlanMetaStore`), custom or auto-detected SF Symbol icon (`TaskIconLibrary`), and optional `Goal` link (`GoalTaskLink` with live goal-impact preview).
  - **Scopes & Filtering:** 5 scopes (`اليوم`, `متأخرة`, `قادمة`, `منجزة`, `الكل`), live debounced search (`140ms`), Group filter, Goal-linked toggle, and Sort (`الموعد` vs `الأحدث`).
  - **Overdue Handling:** Dedicated `متأخرة` section with 1-tap `"ترحيل الكل"` (carry over all overdue tasks to today).
  - **Undo:** 8-second `UndoBanner` (`DeletedTaskSnapshot`) restores task, priority, and goal link.
  - **macOS Inspector (`TaskInspectorPane`):** Inline completion, priority pin, quick priority segmented picker, quick reschedule chips (`اليوم`, `غداً`, `الأسبوع القادم`), goal picker, and timestamps.
- **Explicitly NOT FOUND in Tasks:**
  - **Subtasks:** **NOT FOUND** (no subtask model or property on `DailyTask`).
  - **Task Recurrence:** **NOT FOUND** (recurring items are modeled as `Habit`s, not `DailyTask`s).
  - **Task Local Notifications:** While `TaskPlanMetaStore` stores an optional `reminderMinutes` time, there is **no** `UNUserNotificationCenter` scheduler for `DailyTask` (reminders are only scheduled for `Habit` and `SleepSchedule`) — **PARTIALLY IMPLEMENTED** (time stored, no notification delivery).

---

### 3.5 Sleep Tracking (`Features/Sleep/`)

- **Status:** **IMPLEMENTED**
- **Main Screen:** `SleepView.swift` | **Subscreens:** `SleepLogEditorView.swift`, `SleepScheduleEditorView.swift`, `SleepChartsView.swift`, `SleepHabitLinkSheet.swift`, `DashboardSleepSummaryCard.swift`.
- **Capabilities:**
  - **Manual Logging (`SleepLogEditorView`):** Bedtime & wake-up pickers (handles midnight crossing and DST via `DayKey` anchored on wake-up day), net duration validation (`10m` min, `24h` max), overlap rejection against existing logs (`SleepValidationError.overlappingLog`), optional 1–5 star quality rating, notes, and multiple `SleepInterruption`s (merged intervals so overlapping awakenings aren't double-subtracted).
  - **Sleep Schedules (`SleepScheduleEditorView`):** Default schedule (`weekday == nil`, default `23:00 → 07:00`, 8h) plus per-weekday overrides (`1...7`), bedtime reminder toggle, and lead-time selector (`15/30/45/60` minutes).
  - **Reminders (`SleepReminderService`):** Schedules local notifications 7 days ahead (`sleep.bedtime.<dayKey>`) firing `bedtimeReminderLeadMinutes` before target bedtime.
  - **Analytics & Charts (`SleepAnalyticsService`, `SleepChartsView`):** Last night's summary + deltas vs. target (`bedtimeDelta`, `wakeDelta`, `durationDelta`), 7-day & 30-day averages, circular-mean consistency score (`0–100%`), goal achievement rate, average quality, 7/14/30-day charts, and 35-day calendar grid.
  - **Descriptive Insights (`SleepInsightsEngine`):** Unlocks after 3+ logged nights; compares bedtime consistency trends, weekday vs. weekend duration, goal achievement rate, and 15-day average shifts. Explicitly non-diagnostic.
  - **Smart Challenge Alarm (`SmartChallengeAlarmSheet`):** In-app wake-up puzzle (Easy/Medium/Hard arithmetic) + emergency phrase fallback (`"أنا مستيقظ"`), which then offers 1-tap auto-logging of last night's sleep up to now and displays linked morning habits and routines. *(Note: This is an in-app interactive challenge sheet, not a background OS alarm clock.)*
  - **Sleep ↔ Habits (`SleepHabitLink`):** Links habits with roles (`windDown`, `earlyWake`, `morningRoutine`, `sleepRelated`).
  - **Apple Health / HealthKit (`SleepHealthKitService`):**
    - **iOS:** Reads `HKCategoryType(.sleepAnalysis)` (last 30 days), groups samples with `<= 90m` gap into sessions, extracts `externalSourceName` (e.g., Apple Watch / iPhone), records `awake` intervals as `SleepInterruption`s, and stores `SleepStageSummary` (`inBed`, `asleepCore`, `asleepDeep`, `asleepREM`, `asleepUnspecified`, `awake`) **only** when HealthKit actually provides stage data. Deduplicates by `healthKitUUID` and skips overlaps with manual logs.
    - **macOS:** Gracefully reports unavailability and directs users to manual logging or backup import.

---

### 3.6 Finance / Money Tracking (`Features/Finance/`)

- **Status:** **IMPLEMENTED**
- **Main Screen:** `FinanceView.swift` | **Subscreens:** `FinanceQuickEntryView.swift`, `FinanceTransactionEditorView.swift`, `FinanceMonthlyReportView.swift`, `FinanceSetupSheet.swift`, `DashboardFinanceSummaryCard.swift`.
- **Income Patterns (`IncomePattern`):** Supports all 9 patterns without assuming a fixed salary: `fixedMonthly`, `daily`, `variableDaily`, `weekly`, `hourly`, `perJob`, `commission`, `multipleSources`, `mixed`.
- **Variable Income Capabilities (All Verified IMPLEMENTED):**
  - Recording different income amounts on different days and multiple entries per day (`FinanceTransaction` with `workType`, `jobsCount`, `hoursWorked`).
  - Explicit day statuses for days without income (`VariableDayStatusKind`: `earned`, `noWork`, `noIncome`, `notRecorded` stored in `FinanceDayStatus`).
  - Confirmation statuses (`FinanceConfirmationStatus`: `confirmed`, `expected`, `estimated` — only `confirmed` counts toward actual received income and account balances).
  - Monthly analytics (`FinanceAnalyticsEngine`): `confirmedIncome`, `expectedIncome`, `estimatedIncome`, `weeklyConfirmedIncome`, `earningDaysCount`, `noWorkOrZeroDaysCount`, `averageOnEarningDays`, `averageAcrossCalendarDays`, `highestEarningDay`, `lowestEarningDay`, `incomeBySource`, `compareMonths` (month-over-month deltas), `conservativeMonthlyBudgetEstimate` (`0.85 × min(last 3 months)` for variable earners), and `suggestedEmergencyReserveTarget` (`3 × max(current, prev expenses)`).
- **Accounts & Transfers (`FinanceAccount`):** 4 default accounts (`Everyday Wallet`, `Cash`, `Bank`, `Savings`), custom wallets/accounts, archiving, live balance calculation, and `transfer` transactions (excluded from income/expense totals).
- **Smart Categorization & Natural-Language Entry (All Verified IMPLEMENTED):**
  - `FinanceQuickEntryParser`: Parses Arabic, Arabic-Indic digits (`٠-٩`), English, and local Yemeni/Gulf cues (e.g., `"بنزين ٥٠٠٠"`, `"Petrol 5000"`, `"استلمت 15000 من عمل حر"`, `"تحويل 10000 للادخار"`), detecting type, amount, work type, and account cue.
  - `FinanceCategorizationEngine`: 3-tier local engine: (1) learned user rules (`FinanceCategorizationRule`, highest priority), (2) past transaction title matching, (3) 16 seeded bilingual categories + user custom categories with custom keywords.
  - **Learning from Corrections:** `FinanceStoreService.learnCategoryCorrection` extracts normalized keywords and creates/increments `FinanceCategorizationRule` whenever the user confirms or overrides a category.
- **Budgets, Obligations & Currency:**
  - Optional per-category monthly budgets (`FinanceBudget`) with usage % and over-budget flags.
  - Upcoming obligations (`FinanceObligation`) with paid/unpaid toggle.
  - Currency presets (`ر.ي`, `ر.س`, `د.إ`, `$`, `€`) or custom currency code (`AppSettingsKeys.financeCurrencyCode`).
- **Known Limitation:** `Finance*` models are **NOT** included in `BackupFile` v4 (`BackupModels.swift` / `BackupService.swift`).

---

### 3.7 Insights & Analytics (`HabitReportView.swift`, `SleepChartsView.swift`, `FinanceMonthlyReportView.swift`)

- **Status:** **IMPLEMENTED**
- **Unified Reports Hub (`HabitReportView`):** Accessible from Habits, featuring a 3-domain switcher (`العادات` | `المال` | `النوم`):
  - **Habits Analytics:** 7-day completion ring & weekly delta vs. prior 7 days, 6-week trend line chart (`ReportLineChart`), weekday average line chart, collapsible hierarchical breakdown (`Group` → `Habit` → `7-day/30-day rates`), 12-week heatmap (`ActivitySquaresGrid`), Bento 6-habit mini-cards, smart alerts (at-risk habits & reminder conflicts), automated Arabic insights, Annual Calendar Overview (`HabitCalendarOverviewView`), PDF/CSV export (`ReportExporter`), and Shareable Achievement Card (`ShareLink`).
  - **Finance Summary Tab + Full `FinanceMonthlyReportView`:** Net cash flow, category spending breakdown, variable income history, month-over-month comparison, budget performance.
  - **Sleep Tab + `SleepReportQuickSheet`:** Consistency ring, 7/14/30-day charts, 35-day calendar grid, descriptive insights.

---

### 3.8 Settings & Preferences (`Features/Settings/`)

- **Status:** **IMPLEMENTED**
- **Main Screen:** `SettingsView.swift` (2-column on macOS `>= 900pt`, grouped Form on iOS/compact macOS) + `AppearanceCustomizationView.swift`.
- **Available Settings:**
  1. **Appearance & Customization Hub (`AppearanceCustomizationView`):**
     - **Appearance Mode:** System / Light / Dark (`AppAppearance`).
     - **Welcome Display Name:** `userDisplayName` text field.
     - **Color Identity (`AppColorIdentity`):** 7 full themes (`emeraldTeal`, `crimsonNoir`, `aquaLagoon`, `velvetPlum`, `midnightSteel`, `forestPine`, `sunsetCrimson`).
     - **Optional Accent Override (`AppPalette`):** 8 palette colors or identity default.
     - **Text Size (`AppTextSize`):** Small, Default, Large, Larger (respects system Accessibility sizes without clamping down).
     - **Navigation Order:** Drag/button reorder of `AppSection`s (top 3 appear in iOS primary TabBar, rest in "More"; mirrored in macOS sidebar).
     - **Dashboard Cards Order & Visibility:** Reorder and toggle visibility of all 7 `DashboardCardID`s (prevents hiding all cards).
     - **App Icon (`AppIconOption`):** 5 icons (`Default Indigo`, `Deep Pine`, `Midnight`, `Warm Sunrise`, `Calm Plum`) via `UIApplication.setAlternateIconName` on iOS.
     - **Reset:** Reset layout or reset all appearance & customization.
  2. **Language (`AppLanguage`):** Instant Arabic (RTL) / English (LTR) segmented toggle. *(Note: Core navigation and settings support English, while some subviews retain Arabic-only strings.)*
  3. **Quiet Hours (`QuietHoursConfig`):** Enable/disable + start/end `DatePicker`s (supports overnight ranges); automatically refreshes habit reminders.
  4. **Gamification & Rewards:** Toggle XP/Badges (`gamificationEnabled`) and Virtual Garden (`virtualGardenEnabled`).
  5. **Backup & Restore (`BackupService`):** Export JSON (`PersonalOS-yyyy-MM-dd.json`) and idempotent additive JSON import (Groups, Habits, Logs, Periods, Progress, Tasks, Goals, Links, Routines, Rewards, Sleep).
  6. **About & Reset:** App version/build, Replay Onboarding, Reset Appearance.

---

### 3.9 Additional Modules & Integrations

1. **Groups (`Features/Groups/`):** **IMPLEMENTED** — `ItemGroup` with name, SF Symbol, color, `sortOrder`, `GroupSeeder` (seeds `صباحي`, `دراسي / عملي`, `مسائي` once), safe deletion (sets `groupID = nil` on habits/tasks).
2. **Gamification & Rewards (`RewardEngine`, `RewardsCenterView`):** **IMPLEMENTED** — Guilt-free XP (`+15` habit log, `+10` task, `+50` goal, `+20` half-day, `+15` full-day), levels (`1...99`), 8 permanent badges, daily milestones, weekly/monthly challenges, personal records, and 5-stage Virtual Garden.
3. **Onboarding (`OnboardingView.swift`):** **IMPLEMENTED** — 3-step full-screen (iOS) / sheet (macOS) RTL welcome flow.
4. **App Intents / Siri / Shortcuts (`PersonalOSIntents.swift`):** **IMPLEMENTED** — `AddTaskIntent` ("أضف مهمة") and `CompleteHabitIntent` ("أنجز عادة") via `AppShortcutsProvider`.
5. **macOS Menu Bar Extra (`MenuBarHabitsView`):** **IMPLEMENTED** — Quick checklist of up to 7 scheduled habits for today + remaining tasks count.
6. **Smart Quick Composer (`QuickComposerOverlay` in `AppRootView.swift`):** **IMPLEMENTED** — iOS Todoist-style floating composer with `QuickComposerSmartParser` (1,000+ Arabic/Yemeni/English keywords) that auto-detects Task, Habit, Finance (income/expense + amount), Sleep (hours), or Goal, plus customizable action pill order.
7. **Widgets (`Widgets/PersonalOSWidgets.swift`):** **PARTIALLY IMPLEMENTED** — Code for `systemSmall`, `systemMedium`, `accessoryCircular`, `accessoryRectangular` exists, but Xcode Widget Extension target is not yet created.

---

## PART 4 — COMPLETE NAVIGATION & MENU REFERENCE

### 4.1 Platform Navigation Architecture

- **iOS (`AppRootView.swift`):**
  - Native `TabView` with `.tabBarMinimizeBehavior(.onScrollDown)` (iOS 26+).
  - **Primary Tabs:** First 3 sections from `theme.primaryIOSSections` (default: `الرئيسية`, `المهام`, `العادات`) + `"المزيد"` toggle tab that swaps the bar to `theme.overflowIOSSections` (`المالية`, `النوم`, `الأهداف`) + prominent `+` tab (iOS 27+) opening `QuickComposerOverlay`.
  - **Global Page Island:** Floating glass capsule at top on `Finance`, `Sleep`, and `Goals` showing combined daily progress ring + section title.
  - *Note:* `GlassTabBar.swift` remains in `Core/Navigation/` for previews/design gallery but is not active in `AppRootView`.
- **macOS (`AppRootView.swift`):**
  - Custom **Emerald Rail Sidebar** (`macSidebarRail`, collapsible `224pt` ↔ `72pt`) with leaf logo, collapse button, glowing `+ إضافة جديدة` menu (`MacQuickAddOption`: Task, Habit, Goal, Finance, Sleep), ordered `AppSection` rows with live pending badges, and Settings button (`⌘,`).
  - `CommandMenu("تنقّل")` with `⌘1`–`⌘6` keyboard shortcuts for all 6 sections.
  - Independent `Settings` scene (`⌘,`) and `MenuBarExtra` ("Personal OS").

### 4.2 Hierarchical Navigation Tree

```text
Personal OS (AppRootView)
├── OnboardingView (first launch, fullScreenCover iOS / sheet macOS)
├── QuickComposerOverlay (iOS + tab) ──► Instant Save OR Full Editor Sheet
├── SettingsView (macOS Settings scene / sheet from Dashboard or Sidebar)
│   ├── AppearanceCustomizationView (NavigationLink)
│   └── File Exporter / Importer (JSON Backup)
│
├── 1. Dashboard (DashboardView)
│   ├── RewardsCenterView (.sheet)
│   ├── SettingsView (.sheet)
│   └── Quick Sheets: AddEditTaskView | AddEditHabitView | FinanceTransactionEditorView | SleepLogEditorView | GoalEditorView
│
├── 2. Tasks (DailyTasksView)
│   ├── AddEditTaskView (.sheet: Add / Edit)
│   │   └── GoalPickerView (.sheet)
│   ├── GroupsManagerView (.sheet) ──► GroupEditorView (.sheet)
│   ├── GoalsView (.sheet, showsCloseButton: true)
│   └── macOS TaskInspectorPane ──► GoalPickerView (.sheet)
│
├── 3. Habits (HabitsView)
│   ├── AddEditHabitView (.sheet: Add / Edit)
│   ├── HabitHistoryView (.sheet: Calendar + Progress + Notes)
│   ├── HabitFocusTimerSheet / FocusTimerView (.sheet)
│   ├── HabitReportView (.sheet: Habits | Finance | Sleep)
│   │   ├── HabitCalendarOverviewView (sub-tab)
│   │   ├── FinanceMonthlyReportView (.sheet)
│   │   └── PDF / CSV FileExporter + ShareLink
│   ├── GroupsManagerView (.sheet)
│   ├── RoutineEditorView (.sheet)
│   └── macOS Habits Inspector
│
├── 4. Finance (FinanceView)
│   ├── FinanceSetupSheet (.sheet)
│   ├── FinanceQuickEntryView (.sheet)
│   ├── FinanceTransactionEditorView (.sheet: Income / Expense / Transfer / Edit)
│   ├── FinanceMonthlyReportView (.sheet) ──► FinanceTransactionEditorView (.sheet)
│   └── Inline Wallets & Obligations Adders
│
├── 5. Sleep (SleepView)
│   ├── SleepLogEditorView (.sheet: Add / Edit) ──► Night Awakening (.sheet)
│   ├── SleepScheduleEditorView (.sheet)
│   ├── SleepHabitLinkSheet (.sheet)
│   ├── SleepReportQuickSheet (.sheet)
│   └── SmartChallengeAlarmSheet (.sheet)
│
└── 6. Goals (GoalsView)
    ├── GoalDetailView (NavigationLink)
    │   ├── GoalTaskPickerView (.sheet)
    │   └── GoalEditorView (.sheet)
    ├── GoalEditorView (.sheet: Add / Edit)
    ├── GoalTaskPickerView (.sheet)
    └── macOS GoalInspectorPane ──► GoalDetailView (NavigationLink)
```

---

## PART 5 — COMPLETE USER JOURNEYS

| # | Journey | Status | Starting Screen → Flow → Outcome |
|---|---|---|---|
| **1** | **First Launch** | **IMPLEMENTED** | `PersonalOSApp` opens `AppModelContainer` → `AppRootView` checks `hasCompletedOnboarding == false` → presents `OnboardingView` (3 pages) → user taps `"ابدأ الآن"` or `"تخطي"` → sets `onboarding = true` → lands on `DashboardView` empty canvas. |
| **2** | **Initial Setup** | **IMPLEMENTED** | From `DashboardView` empty canvas, user taps Task/Habit/Goal launchpad tile (or opens `SettingsView` → `AppearanceCustomizationView` to set `userDisplayName`, theme, language, and `FinanceSetupSheet` for income pattern & currency). |
| **3** | **Creating a Habit** | **IMPLEMENTED** | `HabitsView` / `DashboardView` / `+` → `AddEditHabitView` → choose template or type name (auto-suggests icon & color) → pick kind (`done`/`counted`/`duration`/`negative`), Atomic fields, weekdays, reminders → Save inserts `Habit`, seeds `HabitSchedulePeriod`, saves `HabitConfig` & `DailyPriorityStore`, schedules `HabitReminder`. |
| **4** | **Completing a Habit** | **IMPLEMENTED** | Tap `HabitCheckControl` on Dashboard, Habits, or macOS MenuBar → `HabitLogService.toggle` inserts `HabitLog` (or increments `HabitProgressEntry` for counted/duration) → `WidgetSync` refreshes snapshot → `HabitReminder` cancels today's remaining alerts; if all day's habits complete, `CelebrationBurstView` triggers. |
| **5** | **Reviewing Habit Progress** | **IMPLEMENTED** | Tap habit row → `HabitHistoryView` (calendar, notes, past-day repair) OR tap Report icon → `HabitReportView` (7-day ring, line charts, 12-week heatmap, hierarchical groups, PDF/CSV export). |
| **6** | **Creating a Goal** | **IMPLEMENTED** | `GoalsView` `+` → `GoalEditorView` → enter title, details, optional numeric target & unit, optional target date, link existing tasks or add inline new tasks → Save creates `Goal`, `GoalTaskLink`s, and `GoalExtendedData`. |
| **7** | **Adding Tasks to a Goal** | **IMPLEMENTED** | Via `GoalEditorView`, `GoalDetailView` → `GoalTaskPickerView`, or `AddEditTaskView` → `GoalPickerView`. `GoalLinkService.setGoal` ensures 1 goal per task and updates goal progress immediately. |
| **8** | **Completing Tasks** | **IMPLEMENTED** | Tap `CompletionButton` in `DashboardView`, `DailyTasksView`, `GoalDetailView`, or `GoalInspectorPane` → `DailyTask.toggle()` sets `isDone = true` and `completedAt = .now` → updates Dashboard ring, Goal progress, and Rewards XP. |
| **9** | **Reviewing Daily Progress** | **IMPLEMENTED** | `DashboardView` `iPhoneDayDeck` / `macOSTelemetryStrip` shows unified `done/total`, `%` ring, domain bars, 7-day `weekRhythmTile`, and `nextBestAction`. |
| **10** | **Using Reminders** | **IMPLEMENTED** | Enable reminder in `AddEditHabitView` or `SleepScheduleEditorView` → requests `UNUserNotificationCenter` permission → fires at scheduled time (outside Quiet Hours) → user can tap notification to deep-link to habit, or use Complete / Snooze 15m / Snooze 60m actions. *(Note: Tasks have no local notification scheduler.)* |
| **11** | **Logging Sleep** | **IMPLEMENTED** | `SleepView` `+` (or Dashboard Sleep card / Quick Composer `"نوم 7 ساعات"`) → `SleepLogEditorView` → set bedtime/wake-up, quality (1–5), night awakenings, notes → `SleepStoreService.createLog` validates & saves `SleepLog` → updates hero card, charts, and insights. |
| **12** | **Recording Income** | **IMPLEMENTED** | `FinanceView` `"إضافة دخل"` or Quick Entry (`"استلمت 15000 من عمل حر"`) → `FinanceQuickEntryParser` / `FinanceTransactionEditorView` → choose confirmed/expected/estimated, account, work type, jobs/hours → Save updates account balance & monthly summary. |
| **13** | **Recording Expenses** | **IMPLEMENTED** | `FinanceView` `"إضافة مصروف"` or Quick Entry (`"بنزين 5000"`) → auto-categorizes via `FinanceCategorizationEngine` → if user overrides category, `learnCategoryCorrection` saves a `FinanceCategorizationRule` → Save deducts from account balance & updates budgets. |
| **14** | **Reviewing Monthly Insights** | **IMPLEMENTED** | `FinanceView` → `"التقرير الشهري"` (`FinanceMonthlyReportView`) or `HabitReportView` → `"المال"` tab → view net cash flow, variable-income metrics, category breakdown, budget bars, and month-over-month comparisons. |
| **15** | **Changing Application Settings** | **IMPLEMENTED** | `SettingsView` (`⌘,` on Mac, gear icon on iPhone) → change language (`ar`/`en`), Quiet Hours, Rewards toggles, JSON Backup/Restore, or open `AppearanceCustomizationView` to switch `AppColorIdentity`, appearance mode, text size, tab order, dashboard card order, or iOS app icon. |

---

## PART 6 — VISUAL IDENTITY & DESIGN SYSTEM

### 6.1 Brand & Visual Identity

- **Design Language:** **"Oasis Mist & Deep Pine / Precision Ink & Quiet Surface"** — glassmorphic translucent surfaces (`.ultraThinMaterial` + adaptive tinted card fills) layered over subtle radial-glow canvas gradients, paired with `1pt` gradient hairline borders instead of heavy drop shadows.
- **Iconography:** SF Symbols throughout (`.semibold`/`.bold` weights), circular/squircle icon tiles (`AppRadius.iconTile = 9pt`), and 5 custom geometric app icon variants (`AppIcon`, `AppIconPine`, `AppIconMidnight`, `AppIconAmber`, `AppIconPlum`).
- **Direction:** Right-to-Left (`ar_SA` with Latin numerals `latn` for crisp numeric alignment) by default, with full Left-to-Right (`en_US`) support.

### 6.2 Color System (`AppColors.swift`, `AppPalette.swift`, `Assets.xcassets`)

#### Semantic & Module Accent Colors (`AppColors.swift`)

| Token | Hex (sRGB) | Purpose & Module Usage |
|---|---|---|
| `pineJade` | `#10B981` | Default identity primary accent (`emeraldTeal`) |
| `emberCoral` | `#F15D6B` | Today needle in timelines, badge indicators |
| `luminousAmber` | `#F59E0B` | Streaks, `"عوّض"` repair, approaching deadlines, warnings |
| `electricIndigo` | `#3B82F6` | Tasks module, priority pins, goal-linked task tags |
| `brightTeal` / `signalTeal` | `#0EB988` / `#16B994` | Habits module, momentum bars, active timeline tracks |
| `goalPlum` | `#9B59F0` | Goals module, goal runway card |
| `sleepIndigo` / `sleepLavender` | `#7C7AE6` / `#A098F0` | Sleep module, Sleep charts, Sleep summary card |
| `financeSage` / `financeGold` | `#10B981` / `#EAAD36` | Finance module, income/cashflow indicators, insights |
| `emerald` (`success`) | `#10B981` | Completed states, surplus, 100% progress |
| `crimson` (`danger`) | `#EF4444` | Overdue tasks/goals, expenses, destructive actions |

#### Asset Catalog Colors (`Assets.xcassets`)

| Asset | Light Hex | Dark Hex |
|---|---|---|
| `AccentColor` | `#0E7C66` | `#2BB89A` |
| `BrandBackground` | `#F4F5F2` | `#0D1111` |
| `BrandCard` | `#FFFFFF` | `#151B1B` |

#### 7 Full Color Identities (`AppColorIdentity` in `AppPalette.swift`)

Every identity dynamically adapts `screenBackground`, `screenGradient`, `cardBackground`, `cardStroke`, `rowSeparator`, `softMintText`, and `rainbowProgressColors`:

| Identity | Primary Accent | Secondary Accent (Dark) | Dark Background (Top → Bottom) | Light Background (Top → Bottom) |
|---|---|---|---|---|
| `emeraldTeal` *(Default)* | `#10B981` | `#22D3EE` | `#092A22` → `#061E18` → `#04130F` | `#E6F5EE` → `#F2FAF6` → `#E3F1EC` |
| `crimsonNoir` | `#DF2531` | `#FFFFFF` | `#000000` → `#1C0406` → `#080001` | `#FCECEE` → `#FDF6F7` → `#F7E8EB` |
| `aquaLagoon` | `#09D1C7` | `#80EE98` | `#213A58` → `#0C6478` → `#15919B` (65%) | `#E2F7F6` → `#F2FCFB` → `#E0F2FE` |
| `velvetPlum` | `#854F6C` | `#FBE4D8` | `#190019` → `#2B124C` → `#522B5B` | `#F5ECF4` → `#FBF6FA` → `#F7ECEA` |
| `midnightSteel` | `#9BA8AB` | `#CCD0CF` | `#06141B` → `#11212D` → `#253745` | `#E8EEF2` → `#F4F7F9` → `#E4EBF0` |
| `forestPine` | `#8EB69B` | `#DAF1DE` | `#051F20` → `#0B2B26` → `#163832` | `#E5F2EA` → `#F3F9F5` → `#E2EFE7` |
| `sunsetCrimson` | `#B51A2B` | `#FFA586` | `#161E2F` → `#242F49` → `#541A2E` | `#FDF0EC` → `#FFF8F5` → `#F9E8EC` |

### 6.3 Typography (`AppTypography.swift`, `AppLocale.swift`)

- **Font Families:** Apple system SF Pro / SF Arabic (`.default`) for text; SF Rounded (`.rounded`) with `.monospacedDigit()` for metrics and counters.
- **Semantic Roles:**
  - `screenTitle`: `Font.title2.bold()`
  - `sectionTitle`: `Font.title3.weight(.semibold)`
  - `rowTitle`: `Font.headline`
  - `body`: `Font.body`
  - `caption`: `Font.caption`
  - `metric`: `Font.system(.headline, design: .rounded).monospacedDigit()`
  - `metricLarge`: `Font.system(.largeTitle, design: .rounded, weight: .bold).monospacedDigit()`
- **Dynamic Type & Localization:** `AppTextSizeModifier` applies the user's in-app `AppTextSize` (`small`, `large` default, `xLarge`, `xxLarge`) while deferring to system `isAccessibilitySize` when enabled so accessibility users are never clamped down. Arabic locale (`ar_SA`) forces `numberingSystem = "latn"` for consistent Latin digits across Arabic RTL layouts.

### 6.4 Spacing, Radius & Layout System (`AppSpacing.swift`, `AppRadius.swift`, `ScreenStyle.swift`)

- **Spacing Scale (`AppSpacing`):**
  - `xs`: `4pt` | `sm`: `8pt` | `md`: `16pt` | `lg`: `24pt` | `xl`: `32pt`
  - `cardPadding`: `16pt`
  - `screenPadding`: `16pt` on iOS / `24pt` on macOS
- **Corner Radii (`AppRadius`):**
  - `activityCell`: `4pt` | `iconTile`: `9pt` | `control`: `10pt` | `card`: `14pt` | `hero`: `18pt` *(Note: Several newer iOS glass cards and capsules use `20pt–26pt` continuous radii directly in view code.)*
- **Elevation (`AppElevation`):**
  - `cardRadius`: `4pt` (`y: 1pt`) | `heroRadius`: `10pt` (`y: 4pt`) | `floatingRadius`: `12pt` (`y: 4pt`, opacity `0.14`).
- **Responsive Breakpoints (`MacWorkspaceSizeClass`):**
  - `.compact`: `< 720pt` (single-column fluid stack, inspector hidden)
  - `.medium`: `720pt ..< 1040pt` (2-column workspace + `300–330pt` inspector)
  - `.expanded`: `>= 1040pt` (3-column Dashboard / 2-pane split with `345–370pt` inspector)
- **Touch Targets & Motion:** iOS interactive controls use `44×44pt` minimum frames; `ProgressRing`, `CountdownRing`, and `CelebrationBurstView` respect `@Environment(\.accessibilityReduceMotion)`.

---

## PART 7 — TEST COVERAGE & KNOWN LIMITATIONS

### 7.1 Automated Test Suite (`Tests/PersonalOSTests/`)

12 XCTest files exist in `Tests/PersonalOSTests/`:
- `PersonalOSLogicTests.swift`: `DayKey`, schedules, streaks, `isAtRisk`, `DailyProgress`, `DailyTask`, `GroupBucketing`, undo snapshots, `HabitReminder`, `ArabicCount`, `WidgetSnapshot`, `HabitReport`, `ActivitySquaresGrid`, CSV export.
- `Phase03DataArchitectureTests.swift` – `Phase11Tests.swift`: Schema migrations, navigation, habits, goals, pause/strength/backup v1–v3, quiet hours, multi-reminders, `HabitSmartEngine`.
- `SleepModuleTests.swift`: Midnight/DST duration, overlap validation, interruptions, circular consistency, `SleepInsightsEngine`, HealthKit deduplication.
- `FinanceModuleTests.swift`: Variable daily income, zero-work days, Arabic/English `FinanceQuickEntryParser`, `FinanceCategorizationEngine`, learned rule overrides.
- `PerformanceAndStressTests.swift`: Stress benchmarks for data engines.

*(Runtime execution of `PersonalOSTests` is **NEEDS VERIFICATION** in Xcode on the target macOS/iOS SDKs.)*

### 7.2 Verified Known Limitations & Gaps

1. **Finance Not in JSON Backup:** `BackupFile` (v4) exports/imports Groups, Habits, Tasks, Goals, Routines, Rewards, and Sleep, but **omits** all `Finance*` models.
2. **Task Reminders Not Scheduled:** `AddEditTaskView` saves optional `reminderMinutes` in `TaskPlanMetaStore`, but no local notification is scheduled for tasks.
3. **Widget Target Missing in `.xcodeproj`:** `Widgets/PersonalOSWidgets.swift` is not wired to a Widget Extension target in `project.xcproj`.
4. **iCloud / CloudKit Disabled:** `AppConfig.cloudKitContainerID` is `nil` (`cloudKitDatabase: .none`).
5. **Partial English Localization:** `AppLanguage` switches `Locale` and `LayoutDirection`, and core chrome/Sleep/Finance are bilingual, but many Habits, Tasks, Goals, and Settings strings remain hardcoded in Arabic rather than `Localizable.xcstrings`.
6. **Legacy `GlassTabBar.swift`:** Present in `Core/Navigation/` and `project.xcproj`, but unused at runtime by `AppRootView`.

---

## PART 8 — FUTURE FEATURES (PLANNED / NOT YET IMPLEMENTED)

The following items are referenced in project notes (`README.md`, `DESIGN_ROADMAP.md`, `Widgets/SETUP.md`) or are logical next-stage extensions, and are **NOT** part of the current shipped feature set:

1. **iCloud / CloudKit Multi-Device Sync:** Enable CloudKit container (`iCloud.com.ahmedalwaseai.personalos`), handle default `ItemGroup` deduplication on merge, and make `Habit.logs` optional if required by CloudKit.
2. **Active Home Screen & Lock Screen Widget Target:** Add `PersonalOSWidgets` extension target in Xcode with App Group `group.com.ahmedalwaseai.personalos`.
3. **Learning Module:** Books, courses, skills, and learning sessions (`README.md` vision).
4. **Collections Module:** Personal belongings, devices, and accessories (`README.md` vision).
5. **Apple Watch Companion App:** Standalone watchOS app (`README.md` / `REVIEW.md` vision).
6. **Task Subtasks, Task Recurrence & Task Notifications:** Not present in `DailyTask`.
7. **Finance Backup Integration:** Include `FinanceAccount`, `FinanceCategory`, `FinanceTransaction`, `FinanceDayStatus`, `FinanceCategorizationRule`, `FinanceBudget`, and `FinanceObligation` in `BackupFile` v5.
