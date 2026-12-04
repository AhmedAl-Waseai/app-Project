# Personal OS — Spatial UI Engineering Audit

**Date:** 2026-12-03  
**Scope:** Uploaded SwiftUI project, all visible feature entry points and shared navigation/design infrastructure.  
**Implementation status:** Existing product-wide layout reconstruction retained; macOS Settings workspace improved in this pass.  
**Verification status:** Swift syntax parsing passed for 121 Swift source/test files. Xcode build, UI rendering, device-size and accessibility verification were not possible in this Linux environment.

## 1. Screen inventory and spatial composition

| Screen / workflow | Existing composition found in source | Spatial assessment | Follow-up |
|---|---|---|---|
| App shell — iPhone/iPad | Native `TabView`, one `NavigationStack` per tab, native tab bar | Correct mobile-first hierarchy; each section keeps its own navigation stack | Verify compact iPhone, large iPhone and iPad split/multitasking in Simulator |
| App shell — macOS | `NavigationSplitView`, metadata-driven sidebar, detail `NavigationStack`, live pending badges | Proper desktop navigation rather than enlarged phone tabs | Verify narrow, standard and full-screen windows; sidebar width and RTL placement |
| Dashboard — iPhone | Scrollable execution cockpit: daily progress, next action, tasks, habits, nearest goal | Prioritizes action and keeps secondary analytics below the fold | Test Dynamic Type and dense data; ensure quick-add does not crowd top controls |
| Dashboard — macOS | Width-driven compact / medium / expanded compositions; two or three content columns | Distinct desktop workspace; tasks, habits and goals receive separate spatial zones | Validate thresholds against actual window content width and RTL |
| Habits — iPhone | Compact progress strip, day/filter controls, grouped inset list, row-level completion | Dense but touch-friendly; avoids a card per habit | Verify 44pt target, long names, accessibility sizes and history navigation |
| Habits — macOS | Date strip + filters + grouped list, optional live inspector with adherence and activity | Master/detail pattern gives selected habit useful context | Verify inspector hide/show and narrow window fallback |
| Tasks — iPhone | Quick-add and progress, scope rail, grouped task list | Fast capture and execution; secondary filters are contextual | Verify scope rail at smallest width and keyboard/scroll interaction |
| Tasks — macOS | Adaptive list + optional task inspector, quick-add, scope/filter/sort | Productive desktop master/detail; inspector includes goal linking | Verify resizing with inspector visible and hidden |
| Goals — iPhone | Overview strip and horizon-grouped vertical timeline | Goal deadlines are spatially organized by time horizon | Test long goal titles, undated/completed groups and large text |
| Goals — macOS | Overview metrics, visual timeline, grouped list, live inspector | Dedicated desktop composition rather than a stretched phone screen | Validate timeline scaling for many goals and narrow widths |
| Settings — iPhone | Native grouped `Form` with platform controls | Familiar, accessible native settings hierarchy | Preserve single scrolling form |
| Settings — macOS | Updated to two independent grouped-form columns at 900pt content width; compact window falls back to one form | Uses wide desktop canvas for independent preference and operations groups | Validate focus/scroll behavior and column balance in Xcode |
| Habit editor/history/report/focus timer | Dedicated native sheets, history/report screens and focus timer | Specialized tasks retain their own presentation instead of being forced into dashboard cards | Manual end-to-end interaction and accessibility pass |
| Goal editor/detail/task picker | Dedicated editor/detail and relationship picker | Separates editing from overview; task-goal relationship has a focused surface | Verify deep navigation and empty states |
| Task editor/groups manager | Dedicated forms and group-management screens | Correctly treats configuration as secondary workflows | Review macOS window sizing and iPhone sheet heights |
| Onboarding | Dedicated first-run flow | Isolated from daily navigation | Verify both platforms, RTL/LTR and dismiss behavior |
| Widgets/App Intents | Widget snapshot and App Intent source present; widget target setup is documented separately | Capability exists in source but actual target integration must be confirmed in Xcode project | Do not advertise a working Widget extension until target, entitlements and runtime are verified |

## 2. Information architecture

Current top-level sections are Dashboard, Habits, Tasks and Goals. This is a sensible four-part model: Dashboard is the execution surface; the three domains remain independently discoverable. On macOS the sidebar is the appropriate primary navigation; on iPhone the native tab bar is appropriate. Settings remains a secondary destination.

The key cross-domain relationship currently present in source is task-to-goal linking and goal progress derived from linked work. Habit and task completion are surfaced together in Dashboard. Avoid adding duplicate progress stores or a new project layer until there is a clearly defined use case and migration plan.

## 3. Spatial rules currently encoded

- macOS feature workspaces classify their available detail width as compact (`<720pt`), medium (`720–1039pt`) or expanded (`>=1040pt`) in `Core/DesignSystem/ScreenStyle.swift`.
- Dashboard uses a one-column compact, two-column medium and three-zone expanded composition.
- Habits, Tasks and Goals use list/master-detail workspaces with inspectors hidden at compact widths.
- iPhone keeps native navigation and vertically scrollable, domain-specific compositions.
- Shared list rows are compact while primary touch actions retain comfortable hit areas.
- Settings now switches to two grouped columns at 900pt and keeps a one-form fallback below that width. iPhone always uses one native form.

These breakpoints are source-level design decisions, not claims that every physical device size has been visually certified.

## 4. Quality and risk assessment

### Strengths
- Platform-specific navigation: native iOS tabs and macOS sidebar.
- Screen compositions differ by task instead of repeating one card grid.
- Dashboard surfaces actions, not only summary metrics.
- Habits, Tasks and Goals each have selected-item inspectors on macOS.
- Existing feature and data layers remain separated; this pass did not modify SwiftData models or migrations.
- Arabic-first UI and English locale support are retained in the existing architecture.

### Risks / gaps that remain
- No Xcode installation or Apple SDKs are available in this execution environment. The configured deployment targets include iOS 27.2 and macOS 27.0, but their APIs and SDK compatibility cannot be certified here.
- Runtime validation is still required for iPhone SE/small, standard and large iPhone; iPad compact/expanded; macOS compact, medium, large and full screen.
- Light/Dark, RTL/LTR, Dynamic Type, VoiceOver, Reduce Motion, keyboard navigation, safe areas and scroll behavior need actual device/Simulator verification.
- The project contains Widget and App Intent source, but widget extension target setup is separately documented and must be checked in Xcode before treating widgets as shipped.
- Some secondary editors/reports still use conventional native forms or sheets; they should be evaluated by their actual task and not mechanically converted into multi-column layouts.

## 5. Changes made in this pass

- macOS Settings now uses a two-column workspace when its available width is at least 900pt:
  - Preferences: language/direction, appearance, accent, text size.
  - Daily operations: quiet hours, gamification, backup, about.
- Compact macOS windows fall back to the original single grouped form.
- iPhone keeps the original single native grouped form.
- No SwiftData schema, model relationship, business rule, reminder engine, App Intent, navigation route or user data was changed.

## 6. Verification record

| Check | Result |
|---|---|
| Parse each Swift file individually | **Passed:** 121 files, 0 parser failures (Swift 6.2.1 Linux) |
| Parse `SettingsView.swift` after layout change | **Passed** |
| Xcode project build (macOS Debug/Release) | **Not run:** `xcodebuild` is not installed |
| iOS Simulator build/test | **Not run:** Apple SDK and Simulator unavailable |
| Unit/UI tests | **Not run:** SwiftData / Apple frameworks unavailable |
| Runtime visual comparison | **Not run:** no Apple device/Simulator |
| Database migration/data safety | No model or schema changes made in this UI pass |

## 7. Recommended acceptance sequence

1. Open `app Project.xcodeproj` in the intended Xcode version and confirm SDK/deployment-target compatibility before changing any API.
2. Build macOS Debug and Release, then iOS Simulator.
3. Inspect all screens at compact, medium and expanded widths; specifically resize while inspectors are open.
4. Repeat in Light/Dark and Arabic RTL/English LTR.
5. Run Dynamic Type, VoiceOver, keyboard navigation, Reduce Motion, safe-area and scroll tests.
6. Run the full existing test suite and perform data-preservation checks against a backup before release.

## 8. Product surfaces that are not standalone modules

The source tree does not show dedicated top-level `Insights`, `Calendar`, or app-wide `Search` feature modules. Reporting exists within the Habits area (`HabitReportView`, `HabitCalendarOverviewView`, exporters), calendar-oriented selection exists in habit workflows, and searchable fields exist within feature screens. Notifications are implemented as habit reminders rather than a general notification center. App Intents source is present. These should not be described as fully independent product sections until implemented and tested as such.

`GlassTabBar.swift` remains in the source tree (including a design-gallery preview), but the live iOS root currently uses the native `TabView` and `MinimizingTabBar` modifier. The native tab implementation is the active navigation path; the glass component should be treated as a legacy/preview component, not as the shipped tab bar.
