# Personal OS — Visual Identity & Layout Architecture ("Precision Ink & Quiet Surface")

> **Status: Implemented in Working Copy (Layout Reconstruction & Design Audit Complete).**
> Replaces the previous card-heavy/glow-heavy draft with a crisp, high-craft, platform-native productivity design system.

---

## 1. Core Philosophy & Design Principle

**Philosophy:** *Build your best self, one day at a time.*  
**Design Principle:** *Visual progress. Clear priorities. Effortless daily execution.*

Instead of wrapping every list item in a heavy 20pt-radius card with drop shadows ("card soup"), Personal OS uses:
- **Grouped Surface Containers (`appGroupedContainer()` / `.insetGrouped` / `.inset`)** with `0.5pt–1pt` hairline borders (`AppColors.cardStroke`, `AppColors.rowSeparator`).
- **Compact, High-Density Rows** with `44×44pt` touch targets on iPhone and multi-pane split + live Inspector workspaces on macOS.
- **Restrained Semantic Color** so overdue items, streaks, approaching deadlines, and goal progress stand out immediately without visual noise.

---

## 2. Color & Surface System (`AppColors.swift`, `AppRadius.swift`)

| Token | Role | Usage |
|---|---|---|
| `accent` | Active Brand (`AppTheme.current.accent`) | Primary buttons, active selections, links |
| `emberCoral` | Timeline Today Marker (`#E8414C`) | Vertical "اليوم" needle & nearest goal ring |
| `luminousAmber` | Streaks & Approaching (`#D97706`) | Streak flames, `"عوّض"` repair, <=3d deadlines |
| `electricIndigo` | Tasks & Focus (`#4F46E5`) | Task progress, linked goal tags |
| `brightTeal` / `signalTeal` | Habits & Momentum (`#0D9488`) | Habit progress, active timeline tracks |
| `emerald` (`success`) | Completion (`#059669`) | Completed tasks/habits, 100% goal rings |
| `crimson` (`danger`) | Overdue & Destructive (`#DC2626`) | Overdue badges, delete actions |
| `screenBackground` | Canvas (`BrandBackground`) | Light `#F6F7F9` / Dark `#111318` |
| `cardBackground` | Elevated Surface (`BrandCard`) | Light `#FFFFFF` / Dark `#191C24` |

**Geometry Tokens (`AppRadius.swift`):**
- `card`: `14pt` | `hero`: `18pt` | `control`: `10pt` | `iconTile`: `9pt` | `activityCell`: `4pt`

---

## 3. Platform Architecture

### macOS — Multi-Pane Native Workspace
- **Navigation:** `NavigationSplitView` sidebar (on the right in Arabic RTL) with `AppSection.allCases`, live pending badges, `Cmd+1..4` shortcuts, and Settings button.
- **Dashboard:** Compact KPI header strip (Overall %, Habits, Tasks, Active Goals) + 2-column asymmetric workspace (direct task & habit completion on the left/leading column; nearest goal with inline completable tasks + upcoming deadlines on the right/trailing column).
- **Habits:** 2-pane split (`Today / All / Unscheduled` filter + grouped list | Live Inspector with streaks, 7d/30d adherence, 49-day `ActivitySquaresGrid`, cue/identity/minimum version).
- **Tasks:** 2-pane split (Quick-Add + `Today / Overdue / Upcoming / Completed / All` + Group/Goal filters + Sort | Live Task Inspector with carry-over & `GoalPickerView` link).
- **Goals:** 2-pane workspace (Overview KPI strip + data-driven Gantt timeline with single outer `GeometryReader` + horizon-grouped list | Live Goal Inspector with countdown ring, inline completable linked tasks, `GoalTaskPickerView`, and `GoalDetailView` link).

### iPhone — One-Handed, Mobile-First Execution
- **Navigation:** Native `TabView` (`الرئيسية`, `العادات`, `المهام`, `الأهداف`).
- **Dashboard:** Compact `TodayHeroCard` + direct-action `عادات اليوم` (with `"يوم مزدحم"` toggle) + `أولويات اليوم والمهام` + `أقرب هدف` — zero redundant summary cards.
- **Habits:** Compact progress strip + `.insetGrouped` list of `HabitRow`s (`44×44pt` completion button, streak, `"عوّض"` repair, 7-day mini ring). Tap row for `HabitHistoryView`.
- **Tasks:** Compact progress strip + inline Quick-Add + `Today / Overdue / Upcoming / Completed / All` segmented filter + `.insetGrouped` `TaskRow`s with due date & goal pills.
- **Goals:** Compact overview strip (`نشطة / متأخرة / مكتملة`) + vertical time-horizon timeline (`متأخرة`, `هذا الأسبوع`, `هذا الشهر`, `لاحقاً`, `بلا موعد محدد`, `مكتملة`).

---

## 4. Phase 11 Visual Themes (`AppVisualTheme`: Classic, Frost, Aurora)

Three user-selectable visual themes live in `Core/DesignSystem/ThemeTokens.swift` and `Core/DesignSystem/AmbientBackground.swift`, switched from Settings → `"المظهر"` (`VisualThemePickerRow`) independently of Light / Dark / System `AppAppearance`:

| Theme | Ambient Canvas | Cards & Panels (`appCard` / `appGroupedContainer`) | Controls & Icons |
|---|---|---|---|
| **Classic** | Existing `AppColorIdentity` gradient + top-trailing radial glow | `.ultraThinMaterial` + `AppColors.cardBackground`, `14pt`/`18pt` radii | Classic `PrimaryButtonStyle`/`SecondaryButtonStyle`, `CompletionButton` ring, `IconTile` |
| **Frost** (REF-1) | Cool grey-blue canvas with soft radial white-blue light | Custom frosted surface: `.thinMaterial` + top-bright white/slate gradient, `28–30pt` radius, `1pt` top-edge white highlight, dual soft shadows (top-left light + bottom-right dark), inset pill fields | System `.buttonStyle(.glass)` / `.glassProminent`, interactive glass `CompletionButton`/`CountRingButton`, dual-layer `GlassIcon` |
| **Aurora** (REF-2) | Steel-blue canvas with blurred indigo, pink, and white ribbons (static when Reduce Motion is on) | Strong-blur translucent glass (`24–28pt` radius) with thin light border and adaptive dark/light ink contrast | System `.buttonStyle(.glass)` / `.glassProminent`, interactive glass `CompletionButton`/`CountRingButton`, dual-layer `GlassIcon` |
