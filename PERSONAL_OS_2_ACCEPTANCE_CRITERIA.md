# PERSONAL OS 2.0 — ACCEPTANCE CRITERIA & PERFORMANCE PLAN

> **Master Reference**: [PERSONAL_OS_2_MASTER_BLUEPRINT.md](PERSONAL_OS_2_MASTER_BLUEPRINT.md)
> **Prior Performance Doc**: [PERSONAL_OS_PERFORMANCE_AND_STORAGE_ROADMAP.md](PERSONAL_OS_PERFORMANCE_AND_STORAGE_ROADMAP.md)

## 1. Phase-by-Phase Acceptance Gates
* **Phase 0**: All 9 `PERSONAL_OS_2_*.md` documents + `PROJECT_PROGRESS.md` + `PHASE_HANDOFF.md` complete; zero code/schema changes; owner selects starting phase.
* **Phase 1**: Full `PersonalOSTests` suite passes in Xcode on macOS & iOS Simulator; zero duplicate XP on repeat/undo; orphan cleanup verified; Backup/Restore round-trip verified with unencrypted JSON warning and `RecoveryPrivacySettings` UI.
* **Phase 2–3**: Owner-approved navigation & UI mockups; `HabitsView` sheet count reduced; zero duplicated admin views; RTL, Light/Dark, Dynamic Type, VoiceOver, and Reduce Motion verified on iPhone, iPad, and macOS.
* **Phase 4–9**: Each new capability ships with unit/integration tests, strict metric definitions (`PERSONAL_OS_MASTER_METRICS_CATALOG.md`), and zero unapproved schema regressions.
* **Phase 10–11**: Instruments profiling passed; zero critical leaks; Migration & Backup/Restore stress tests passed; Release builds succeed on iOS, iPadOS, and macOS before bumping `MARKETING_VERSION` to `2.0.0`.

## 2. Performance, Memory & Storage Verification Matrix
| Metric / Scenario | Current Status | Target Verification Method |
| :--- | :--- | :--- |
| Swift Syntax (`swiftc -parse`, 225 files) | **Measured (Pass)** | `find ... \| xargs -0 swiftc -parse` |
| `CaptureParserTests` (25 tests, 2 suites) | **Measured (Pass in Xcode)** | Xcode Test Navigator |
| Full `PersonalOSTests` (`xcodebuild test`) | **Not Measured** (pending Mac run) | `xcodebuild test` on macOS & iOS Simulator |
| Dashboard Launch Time & Continuous Scroll (100+ habits, 100s tasks) | **Not Measured** (Estimated risk on large ledger) | Instruments: Time Profiler, SwiftUI View Body |
| RAM, Peak Memory, Memory Growth & Leaks | **Not Measured** | Instruments: Allocations, Leaks, Memory Graph |
| Large PDF Reader & Charts Memory | **Not Measured** | Instruments: Allocations during PDF page turns |
| Backup/Restore & Widget Refresh Overhead | **Not Measured** (Estimated O(N) snapshot scan) | Instruments: Time Profiler + CPU/Disk I/O |
| Battery & Background CPU Impact | **Not Measured** | Xcode Energy Organizer / Instruments |
