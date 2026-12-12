# PERSONAL OS 2.0 — PRODUCT VISION

> **Master Reference**: [PERSONAL_OS_2_MASTER_BLUEPRINT.md](PERSONAL_OS_2_MASTER_BLUEPRINT.md)
> **Status**: Phase 0 (Foundation & Planning — Pending Owner Phase Selection)

## 1. Vision Statement
**Build your best self, one day at a time.**

Personal OS 2.0 transforms the current Personal OS (`MARKETING_VERSION = 1.0`, `AppSchemaV7`, `225` Swift files) from a collection of capable but fragmented modules into a unified, native Apple-ecosystem Life Operating System across **iPhone, iPad, and macOS**.

## 2. Core Life-Management Loop
Every module and interaction in Personal OS 2.0 serves a six-stage closed loop:
1. **Plan** — Daily Planner, Time Blocking, Calendar, Goal Breakdown, and Weekly Review.
2. **Execute** — Today Command Center, Quick Capture (`QuickComposerOverlay`), Focus Timer, and Routines.
3. **Track** — `ActivityProgressEngine` unifying Habits (simple, counted, duration, pages, lessons), Tasks, Reading, Adhkar, Sleep, Recovery, and Finance.
4. **Connect** — Explicit, ID-based relationships linking Tasks ↔ Goals, Habits ↔ Goals/Routines/Sleep, Books/Courses ↔ Personal Knowledge, and Savings Goals ↔ Finance.
5. **Analyze** — Unified Analytics Center with strict metric definitions (`PERSONAL_OS_MASTER_METRICS_CATALOG.md`) across Daily, Weekly, Monthly, Yearly, and Custom ranges.
6. **Improve** — Weekly/Monthly Review, Reward & Challenge Engine (`RewardTransaction`), and data-backed, non-speculative Insights.

## 3. Product Principles for 2.0
* **One System, Platform-Native Expressions**: One-handed ergonomics on iPhone, multi-column `NavigationSplitView` + Inspector on iPad, and desktop-grade workspace with keyboard shortcuts (`⌘N`, `⌘1..⌘5`, search, resizable windows) on macOS.
* **Single Source of Truth (SSOT)**: Domain stores (`HabitLog`, `DailyTask`, `ReadingSessionRecord`, `FinanceTransaction`, `SleepLog`, `Goal`) remain authoritative; `ActivityProgressEngine` and `ActivityLog` coordinate cross-domain progress without replacing domain history or capping reports at 1,500 ledger events.
* **Privacy & Safety by Default**: Sensitive modules (Recovery, Finance) respect `RecoveryPrivacySettings` and widget/notification redaction; unencrypted JSON exports show explicit warnings; no medical or causal claims are inferred without evidence.
* **Evidence-Driven Evolution**: Every phase is gated by owner approval, verifiable build/test criteria, and measured Instruments performance baselines.
