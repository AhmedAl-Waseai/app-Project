# PERSONAL OS 2.0 — DEVELOPMENT PHASES (PHASE 0–11)

> **Master Reference**: [PERSONAL_OS_2_MASTER_BLUEPRINT.md](PERSONAL_OS_2_MASTER_BLUEPRINT.md)
> **Governance**: The owner explicitly selects the starting phase and approves each phase gate. No phase begins without owner approval.

| Phase | Title | Core Objectives | Dependencies | Complexity | Readiness |
| :-: | :--- | :--- | :--- | :--- | :--- |
| **Phase 0** | **Current State & 2.0 Foundation** | Full codebase/doc audit, 2.0 architecture & scope, zero code changes | None | Medium | **Active (Complete)** |
| **Phase 1** | **Stability & Data Integrity** | Full XCTest verification in Xcode, `ActivityProgressEngine` + `RewardEngine` idempotency, Backup v7+ completeness & JSON warning, `RecoveryPrivacySettings` UI, Integration Tests A–F | Phase 0 | Medium | **Ready (Recommended Start)** |
| **Phase 2** | **Product Architecture & Navigation** | Decongest `HabitsView` (12 sheets), merge duplicate `RoutinesWorkspaceView` & `FocusTimer`, integrate `MyLibraryView`, platform-native Navigation (iPhone 5-tab, iPad/macOS `NavigationSplitView`) after mockup approval | Phase 1 | Large | Ready after Phase 1 + IA Gate |
| **Phase 3** | **Complete UI/UX Redesign** | Holistic redesign of Dashboard, Habits, Tasks, Goals, Quick Capture, Library, Wellbeing, Settings across iPhone, iPad, macOS (after design mockup approval) | Phase 2 | Very Large | Blocked on Phase 2 + Design Gate |
| **Phase 4** | **Daily Planner & Calendar** | Time Blocking, Daily/Weekly/Monthly/Agenda Calendar over existing items, replanning, conflict detection | Phase 2 (and Schema plan) | Large | Blocked on Phase 2 |
| **Phase 5** | **Tasks & Goals Intelligence** | Recurring tasks, subtasks, dependencies, milestones, weighted composite goal progress, completion forecast | Phase 1 + Schema V8+ | Large | Blocked on Phase 1 + Schema Gate |
| **Phase 6** | **Library, Learning & Personal Knowledge** | Full `MyLibraryView`, Courses/Skills/Lessons, Notes/Highlights/Quotes linked to Books/Goals | Phase 2 + Schema V8+ | Large | Blocked on Phase 2 + Schema Gate |
| **Phase 7** | **Analytics & Weekly Review** | Unified Analytics Center (D/W/M/Y/Custom), strict metrics formulas, Weekly/Monthly Review with non-automatic suggestions | Phase 1 + Domain SSOT | Large | Blocked on Phase 1 |
| **Phase 8** | **Wellbeing & Productivity Intelligence** | Focus Center, non-punitive Recovery tools, Adhkar history, Sleep–habit patterns, evidence-backed Insights | Phase 2 + Phase 7 | Medium | Blocked on Phase 2 & 7 |
| **Phase 9** | **Finance & Collections Expansion** | Savings Goal ID links, confirmed/expected/estimated forecasts, multi-currency conversion, Collections & Asset organization | Phase 1 + Schema V8+ | Large | Blocked on Phase 1 + Schema Gate |
| **Phase 10** | **Apple Ecosystem** | Interactive Widgets, Live Activities, Siri/Shortcuts via `ActivityProgressEngine`, Apple Watch target, CloudKit sync | Phase 1 + Schema CloudKit Readiness | Very Large | Blocked on Phase 1 & Schema/Backup Gates |
| **Phase 11** | **Version 2.0 Release Readiness** | Final UI/Accessibility audit, Instruments performance profiling, Migration & Backup/Restore stress tests, Release builds (iOS/iPadOS/macOS), Marketing Version `2.0.0` | All 2.0 Core Phases | Large | Final Release Gate |

## Alternative Starting Points
1. **Phase 1 (Recommended)**: Establishes verified Xcode tests, Backup/Privacy safety, and Reward ledger integrity before any UI/schema/navigation changes.
2. **Phase 2 (Alternative)**: Possible only if you prefer immediate IA/Navigation mockups and `HabitsView` decongestion first; carries higher regression risk without Phase 1 XCTest & Backup/Privacy verification.
3. **Phase 4 / 5 / 6 (Not Recommended First)**: Building new Planner, Goals Intelligence, or Library/Learning features before decongesting `HabitsView` and locking SSOT/Schema governance increases technical debt and merge conflicts.
