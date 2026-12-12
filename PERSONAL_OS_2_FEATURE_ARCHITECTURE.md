# PERSONAL OS 2.0 — FEATURE ARCHITECTURE (12 UNIFIED MODULES)

> **Master Reference**: [PERSONAL_OS_2_MASTER_BLUEPRINT.md](PERSONAL_OS_2_MASTER_BLUEPRINT.md)
> **Prior Inventory**: [PERSONAL_OS_MASTER_FEATURE_ARCHITECTURE.md](PERSONAL_OS_MASTER_FEATURE_ARCHITECTURE.md)

## 1. Module Consolidation & Anti-Duplication Rules
* **Eliminate Duplicated Admin Views**: Merge duplicate `RoutinesWorkspaceView` entry points (currently in both `HabitsView` and `GoalsView`) into a single contextual Routine Manager; unify `HabitFocusTimerSheet` with `FocusTimerView`.
* **Decongest `HabitsView`**: Extract standalone experiences (Library, Adhkar, Recovery, Focus, Reports) out of `HabitsView`'s 12 `.sheet(` modifiers into their rightful modules and contextual flows.
* **Separate Creation vs. Logging**: Quick Capture and Habit rows must distinguish *creating a new habit* from *logging a session/partial progress on an existing habit*.

## 2. The 12 Core Modules of Personal OS 2.0
| # | Module | Purpose & Scope | Current State | 2.0 Enhancements & Integration |
| :-: | :--- | :--- | :--- | :--- |
| 1 | **Today / Dashboard** | Daily command center | **Implemented** (`DashboardView`, `TodayHeroCard`) | Adaptive Daily Overview, Daily Timeline, Priorities, Quick Actions, privacy-aware Personal Summary |
| 2 | **Habits** | Positive behavior & measurement engine | **Implemented** (`HabitsView`, `HabitReport`, `HabitCheckControl`) | Sessions, gradual targets, rest days, custom units, video/lesson/page tracking, pattern insights |
| 3 | **Tasks** | Execution & commitment management | **Implemented** (`DailyTasksView`, `TaskRow`, `TaskPlanMetaStore`) | Recurring tasks, subtasks, dependencies, priorities, duration estimates, deferral, history & undo |
| 4 | **Goals & Projects** | Long-term outcomes & milestones | **Implemented** (`GoalsView`, `GoalDetailView`, `GoalTaskLink`) | Milestones, breakdown, weighted composite progress, habit linking, completion forecast, delayed alerts |
| 5 | **Daily Planner & Calendar** | Time blocking & schedule synthesis | **Missing** (metadata stores only) | Time blocking, replanning, Daily/Weekly/Monthly/Agenda views aggregating existing dated items |
| 6 | **Wellbeing** | Sleep, Adhkar, Recovery, Focus, Reflection | **Partially Implemented** (separate views inside Habits/Tabs) | Unified Wellbeing hub; non-punitive Recovery; full Adhkar history; Sleep–habit correlation (no medical claims) |
| 7 | **Finance** | Income, budgets, obligations, savings | **Implemented** (`FinanceView`, `FinanceAnalyticsEngine`) | Confirmed vs. expected vs. estimated end-of-month forecast, currency conversion rules, linked savings goals |
| 8 | **Library & Learning** | Books, PDFs, Courses, Skills, Lessons | **Partially Implemented** (`PDFBookReaderView`, `LibraryModels`; no `MyLibraryView`) | Dedicated `MyLibraryView` (physical + PDF, shelves, reading sessions) + Courses/Skills/Lessons paths |
| 9 | **Personal Knowledge** | Notes, quotes, highlights, ideas | **Missing** | Linked Notes, Book Highlights, Quotes, Tags, Knowledge Collections connected to Books/Lessons/Goals |
| 10 | **Collections** | Personal items & asset inventory | **Missing** | Structured Collections & personal assets without duplicating Library/Finance |
| 11 | **Insights & Analytics** | Cross-domain metrics, reviews, rewards | **Partially Implemented** (`HabitReport`, `RewardEngine`, `ActivityLedgerPersistence`) | Unified Analytics Center (D/W/M/Y/Custom), Weekly/Monthly Review, event-sourced XP & Challenges |
| 12 | **Apple Integrations** | Widgets, Siri, Shortcuts, Watch, iCloud | **Partially Implemented** (`PersonalOSWidgets`, `PersonalOSIntents`) | Interactive Widgets, Live Activities (Focus/Timed), Watch target, CloudKit after schema readiness |

## 3. Cross-Module Relationship Map
* `Goals` ↔ `Tasks` (`GoalTaskLink`), `Habits` (`GoalHabitLink` in 2.0), `Finance` (`SavingsGoal` via stable IDs), `Learning` (Learning Goals).
* `Daily Planner & Calendar` → reads `DailyTask`, timed `Habit`, `Routine`, `FocusSession` (never duplicates records).
* `ActivityProgressEngine` → coordinates `HabitLog`, `DailyTask`, `ReadingSessionRecord`, `AdhkarSession`, `FocusSession`, `LearningProgress`, updating `Goal`, `WidgetSync`, and `RewardEngine`.
* `Personal Knowledge` ↔ `My Library` (Book highlights/quotes), `Learning` (Lesson notes), `Goals`/`Tasks` (reference links).
