# PERSONAL OS 2.0 — RELEASE MANAGEMENT & SCOPE

> **Master Reference**: [PERSONAL_OS_2_MASTER_BLUEPRINT.md](PERSONAL_OS_2_MASTER_BLUEPRINT.md)
> **Phases Plan**: [PERSONAL_OS_2_DEVELOPMENT_PHASES.md](PERSONAL_OS_2_DEVELOPMENT_PHASES.md)

## 1. Version Separation Policy
* **App Marketing Version**: Currently `1.0` (`MARKETING_VERSION` in `project.xcproj`). Target for release: `2.0.0`. **Do NOT bump to `2.0.0` mid-development**; bump only in Phase 11 (Release Candidate) after scope sign-off and full test pass.
* **Build Number**: `CURRENT_PROJECT_VERSION` (currently `1`), incremented sequentially for internal/TestFlight builds.
* **SwiftData Schema Version**: Currently `AppSchemaV7`. Independent from app marketing version; evolves sequentially (`V8`, `V9`...) only via approved migrations.
* **Bundle Identifier**: `com.ahmedalwaseai.personalos` (preserved unless explicitly changed).

## 2. Version 2.0.0 Core Scope (Must-Have for Launch)
* **Phase 1**: Full Xcode test pass, `ActivityProgressEngine` + `RewardTransaction` idempotency, Backup/Restore v7+ completeness & JSON warning, `RecoveryPrivacySettings` UI.
* **Phase 2**: Unified 12-module IA, `HabitsView` decongestion, removal of duplicate `RoutinesWorkspaceView` & `FocusTimer`, platform-native iPhone/iPad/macOS navigation.
* **Phase 3**: Cohesive UI/UX redesign across Dashboard 2.0, Habits, Tasks, Goals, Quick Capture, Wellbeing, Finance, Library, and Settings (RTL, Light/Dark, Accessibility).
* **Phase 4 (Core)**: Daily Planner & Calendar (Time Blocking + Daily/Weekly/Agenda over existing tasks/habits/routines).
* **Phase 5 (Core)**: Recurring Tasks, Subtasks, Milestones, Habit-to-Goal linking, weighted Goal progress.
* **Phase 6 (Core)**: `MyLibraryView` + PDF Reader + Reading Sessions + Book Notes/Highlights.
* **Phase 7**: Unified Analytics Center + Weekly Review 2.0.
* **Phase 11**: Release Readiness (Instruments profiling, Accessibility, Migration & Backup verification, iOS/iPadOS/macOS Release builds).

## 3. Version 2.0 Optional Scope (Include if Phase Gates Complete Smoothly)
* Full Learning system (Courses, Skills, Learning Paths) & standalone Personal Knowledge graph (Phase 6 expansion).
* Finance multi-currency conversion & Collections module (Phase 9).
* Interactive Widgets & Live Activities (Phase 10 partial).

## 4. Version 2.1 Backlog (Safe to Defer Post-2.0.0)
* Standalone **Apple Watch** target (Phase 10).
* **iCloud / CloudKit Sync** (if CloudKit schema compatibility & conflict-resolution stress tests require extra soak time).
* Advanced ML/statistical cross-domain pattern correlations (Phase 8 advanced).
