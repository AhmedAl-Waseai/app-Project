# Phase 11 Plan — Visual Themes (Frost, Aurora, Classic), System Glass Buttons & Glass Icons

> **Status:** Step 1 Audit Complete — **Awaiting Owner Approval before any Swift code edits.**
> **Scope:** Visual look only. Zero changes to features, SwiftData schemas/models, navigation structure, screen layouts, or information density.

---

## 0. Gate 0 Verification Record (Pre-Change Baseline)

Attempted Gate 0 commands in `/Users/ahmed/Documents/untitled folder/app Project`:

```sh
xcodebuild -version && xcodebuild -showsdks
# Result (exit 1):
# xcode-select: error: tool 'xcodebuild' requires Xcode, but active developer directory '/Library/Developer/CommandLineTools' is a command line tools instance

xcodebuild test -project "app Project.xcodeproj" -scheme "app Project" \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
# Result (exit 1):
# xcode-select: error: tool 'xcodebuild' requires Xcode, but active developer directory '/Library/Developer/CommandLineTools' is a command line tools instance
```

**Environment Findings:**
- `ls -d /Applications/Xcode*.app` returned no Xcode bundle; only `/Library/Developer/CommandLineTools` is available.
- `swift --version`: `Apple Swift version 6.4.2 (swiftlang-6.4.2.1.9 clang-2100.4.1.1)`, Target `arm64-apple-macosx27.0.0`.
- Installed SDKs: `MacOSX26.5.sdk`, `MacOSX27.2.sdk` (`/Library/Developer/CommandLineTools/SDKs/MacOSX27.2.sdk`).
- **Gate 0 Status:** macOS Debug/Release builds, iOS Simulator build, and `Phase09FeaturesTests` / `Phase10Tests` **could not be executed** here and are **NOT** claimed to have passed. Gate 0 must be run in Xcode 27.2 before accepting or shipping any Phase 11 code.

**Verified Deployment Targets (`app Project.xcodeproj/project.xcproj`):**
- `IPHONEOS_DEPLOYMENT_TARGET`: `27.0` (target) / `27.2` (project)
- `MACOSX_DEPLOYMENT_TARGET`: `27.0`

**Verified Glass APIs in `MacOSX27.2.sdk` (`SwiftUI.swiftinterface` / `SwiftUICore.swiftinterface`):**
- `View.glassEffect(_ glass: Glass = .regular, in shape: some Shape = DefaultGlassEffectShape())` (`@available(iOS 26.0, macOS 26.0, *)`)
- `GlassEffectContainer`, `glassEffectID(_:in:)`, `glassEffectTransition(_:)` (`@available(iOS 26.0, macOS 26.0, *)`)
- `Glass` variants: `.regular`, `.clear`, `.identity`, `.tint(_:)`, `.interactive(_:)`
- `PrimitiveButtonStyle.glass` (`GlassButtonStyle()`, `@available(iOS 26.0, macOS 26.0, *)`; `GlassButtonStyle(_ glass: Glass)` `@available(iOS 26.1, macOS 26.1, *)`)
- `PrimitiveButtonStyle.glassProminent` (`GlassProminentButtonStyle`, `@available(iOS 26.0, macOS 26.0, *)`)
- Note: `.glassEffect(.liquid, cornerRadius:)` does **not** exist and will not be used.

---

## 1. Current State Audit (Per Screen & Component)

### 1.1 Design System (`Core/DesignSystem/`)
| File | Current Implementation | Audit Notes |
|---|---|---|
| `AppTheme.swift` | `@Observable` singleton (`AppTheme.shared`) storing `accentName`, `colorIdentityRaw`, `appearanceName`, `textSizeName`, layout orders; `.appTheme(_:)` modifier applies `.tint`, `.preferredColorScheme`, `.appTextSize`. | Ready to host `visualThemeRaw` (`AppVisualTheme`) without touching SwiftData. |
| `AppColors.swift` | Reads `AppTheme.current.colorIdentity`; provides `screenBackground`, `screenGradient(for:)`, `cardBackground`, `secondarySurface`, `cardStroke`, `rowSeparator`, and semantic colors (`emerald`, `crimson`, `luminousAmber`, `electricIndigo`, `brightTeal`, `goalPlum`). | Hard-wired to `AppColorIdentity` surfaces; needs theme-aware token delegation for Frost & Aurora while preserving Classic. |
| `AppRadius.swift` | `iconTile = 9`, `activityCell = 4`, `card = 14`, `hero = 18`, `control = 10`; `AppElevation` shadow constants. | Frost needs `28–30pt` card radii and `20–24pt` control/pill radii; Aurora needs `24–28pt` panel radii; Classic keeps `14pt`/`18pt`. |
| `CardStyle.swift` | `CardStyle` (`.appCard()`) & `GroupedContainerStyle` (`.appGroupedContainer()`): `.ultraThinMaterial` + `AppColors.cardBackground`, gradient stroke, single accent shadow. `CardButtonStyle`: press scale `0.985`. | Single choke point for all cards/containers (~45 `.appCard()` and ~16 `.appGroupedContainer()` call sites). |
| `ScreenStyle.swift` | `AppScreenBackgroundModifier` (linear gradient + top-trailing radial glow), `SheetIslandHeader` (uses `AppGlassSurface` capsule/circle + `.buttonStyle(.plain)`). | `AppScreenBackgroundModifier` should delegate to `AmbientBackground`; `SheetIslandHeader` buttons can adopt system glass. |
| `ButtonStyles.swift` | Custom `PrimaryButtonStyle`, `SecondaryButtonStyle`, `DestructiveButtonStyle`, `FloatingAddButton` using `LinearGradient` + `.shadow()`. | Migrate to `.buttonStyle(.glassProminent)` (primary/destructive) and `.buttonStyle(.glass)` (secondary) for Frost/Aurora, with `#available(iOS 26.0, macOS 26.0, *)` fallbacks. |
| `CompletionButton.swift` | Custom `Circle()` fill + `strokeBorder` + checkmark, `28pt` visual inside `44×44pt` hit target. | Add interactive glass option (`.glassEffect(.regular.interactive(), in: Circle())`) for Frost/Aurora while keeping Classic's ring. |
| `IconTile.swift` | `Image(systemName:)` in `tint.opacity(0.12)` rounded square (`AppRadius.iconTile`). ~25 call sites across Dashboard, Habits, Tasks, Goals, SummaryCard. | Replace or theme-adapt with `GlassIcon` for Frost/Aurora (and optionally Classic if unified, or keep Classic tile). |
| `UndoBanner.swift` / `KeyboardSaveBar.swift` / `Chip.swift` / `FormField.swift` | `UndoBanner` uses `.regularMaterial` capsule; `KeyboardSaveBar` uses `.ultraThinMaterial`; `FormField` unused in production. | Adopt `appControlSurface()` / glass pills; add inset pill field style for Frost forms. |

### 1.2 Shell & Navigation (`App/AppRootView.swift`, `Core/Navigation/GlassTabBar.swift`)
- **iOS Root (`AppRootView`)**: Native `TabView` with `.tabBarMinimizeBehavior(.onScrollDown)` (iOS 26+), `Tab(..., role: .prominent)` for `+` (iOS 27+), `globalPageIsland` (uses `AppGlassSurface(shape: Capsule())` for Finance/Sleep), `QuickComposerOverlay` (uses `AppGlassSurface` on card & popover, `.buttonStyle(.plain)` on action pills).
- **macOS Root (`AppRootView`)**: Custom `macShellGradient` + `macSidebarRail` (`macSidebarGradient` + `MacSidebarActiveTabShape`) + `macIntegratedTopBar` (bell, gear, XP profile capsules using `AppColors.cardBackground` + `AppColors.cardStroke`).
- **Legacy `GlassTabBar.swift`**: Already uses `GlassEffectContainer(spacing: 10)` and `.glassEffect(.regular.interactive(), in: Capsule/Circle)` on iOS 26+ with `.ultraThinMaterial` fallback.

### 1.3 Feature Screens (`Features/`)
- **Dashboard (`DashboardView.swift`, `TodayHeroCard.swift`)**: `TodayHeroCard` uses custom `AppColors.cardBackground` + `AppGradient.oasisBackdrop` + `.ultraThinMaterial` stat chips; `DashboardView` uses `.appGroupedContainer()` and `AppGlassSurface` on header buttons; `IconTile` in quick-summary/priorities.
- **Habits (`HabitsView.swift`, `HabitRow.swift`, `HabitCheckControl.swift`, `HabitReportView.swift`, `HabitsReportCard.swift`, `HabitCalendarOverviewView.swift`)**: Progress strip + `.appCard()` on report/calendar cards, `.insetGrouped` list rows (`HabitRow` uses `AppColors.cardBackground`, `HabitCheckControl` uses `CompletionButton` / `CountRingButton` + `.buttonStyle(.plain)` `+1` and `timer` buttons).
- **Daily Tasks (`DailyTasksView.swift`, `TaskRow.swift`, `AddEditTaskView.swift`)**: `taskCommandDeck` with `.ultraThinMaterial` / `AppGlassSurface`, timeline `TaskRow` with `TaskIconBubble` + trailing `CompletionButton`, `.insetGrouped` / plain list.
- **Goals (`GoalsView.swift`, `GoalRow.swift`, `GoalDetailView.swift`, `GoalsSummaryCard.swift`, `GoalPickerView.swift`)**: Overview strip + Gantt/vertical timelines using `.appCard()` and `.appGroupedContainer()`, `CountdownRing` + `DeadlinePill`.
- **Settings (`SettingsView.swift`, `AppearanceCustomizationView.swift`)**: Grouped `Form` with `.appScreenBackground()`, horizontal `AppColorIdentity` preview cards, `AppPalette` grid, `AppAppearance` & `AppTextSize` segmented pickers, `AppIconOption` grid.
- **Finance & Sleep (`Features/Finance/`, `Features/Sleep/`)**: Use `.appCard()`, `.appGroupedContainer()`, and `AppGlassSurface` — will automatically inherit `appCard()` / `appGroupedContainer()` theme changes.

---

## 2. What the System Already Gives for Free (iOS 26+/27 & macOS 26+/27)

Do **not** rebuild system chrome:
1. **iOS `TabView` & Tab Bar**: Automatic floating Liquid Glass pill bar, scroll-edge minimization (`.tabBarMinimizeBehavior(.onScrollDown)`), and prominent `+` tab (`Tab(..., role: .prominent)`).
2. **Toolbars & Navigation Bars**: `ToolbarItem` buttons, `Menu`, `.searchable`, and back buttons automatically render in system Liquid Glass.
3. **Sheets & Popovers**: `.sheet` with `.appSheetPresentation()` gets system sheet chrome and corner radius; `Form` `.formStyle(.grouped)` gets system grouped inset styling.
4. **System Glass Buttons**: `.buttonStyle(.glass)` and `.buttonStyle(.glassProminent)` with `.tint(...)` provide refractive hover, press, and adaptive contrast out of the box.

---

## 3. Theme Architecture & Token List

### 3.1 Theme Model (`AppVisualTheme`)
Add `AppVisualTheme: String, CaseIterable, Identifiable, Sendable`:
- `case classic` ("كلاسيك" / "Classic") — Default/fallback preserving the current Oasis Mist / AppColorIdentity look 100%.
- `case frost` ("صقيع" / "Frost") — Inspired by REF-1.
- `case aurora` ("أورورا" / "Aurora") — Inspired by REF-2.

Persisted via `@AppStorage(AppSettingsKeys.visualTheme)` (`"appVisualTheme"`) and mirrored on `AppTheme` (`var visualThemeRaw: String`, `var visualTheme: AppVisualTheme`), observed immediately across all windows/scenes with **zero SwiftData changes**. `AppAppearance` (`.system`, `.light`, `.dark`) remains independent; all 3 visual themes support both Light and Dark modes.

### 3.2 Semantic Tokens (`Core/DesignSystem/ThemeTokens.swift`)
Each `AppVisualTheme` resolves a `ThemeTokens` struct (parameterized by `ColorScheme` and `accessibilityReduceTransparency`):
- **Canvas**: `canvasBase: Color`, `ambientHighlight: Color`, `ambientSecondary: Color`
- **Surfaces**: `cardFill: Color`, `cardTopTint: Color`, `cardBottomTint: Color`, `elevatedFill: Color`, `fieldFill: Color`, `fieldInnerShadow: Color`
- **Strokes & Dividers**: `cardTopHighlight: Color`, `cardStroke: Color`, `divider: Color`
- **Shadows**: `lightShadowColor: Color`, `lightShadowRadius: CGFloat`, `lightShadowOffset: CGSize`, `darkShadowColor: Color`, `darkShadowRadius: CGFloat`, `darkShadowOffset: CGSize`
- **Typography**: `primaryText: Color`, `secondaryText: Color` (high-contrast adaptive)
- **Geometry**: `cardRadius: CGFloat`, `heroRadius: CGFloat`, `controlRadius: CGFloat`, `fieldRadius: CGFloat`, `pillRadius: CGFloat`
- **Semantic Accents (preserved across all themes)**: `accent` (indigo default / theme accent), `emerald` (done), `goalPlum` (goals), `luminousAmber` (warning/streak), `crimson` (overdue/destructive only).

### 3.3 Unified Surface Modifiers (`CardStyle.swift`)
- `appCard(padding:cornerRadius:glowTint:)`: Switches on `theme.visualTheme` (and respects `accessibilityReduceTransparency`). Preserves all existing `.appCard()` call sites.
- `appControlSurface(shape:tint:interactive:)`: Unified modifier for pills, floating chips, inset controls, and small panels; switches between Classic (`AppColors.cardBackground`/material), Frost (raised pill with top highlight + dual soft shadows), and Aurora (translucent glass / `.glassEffect` when appropriate).
- `appFieldSurface()`: Inset pill surface with subtle inner shadow in Frost; clean secondary surface in Aurora/Classic.
- `appGroupedContainer()`: Delegates to the active theme's card surface recipe.

---

## 4. Per-Theme Surface Recipes & Hybrid Glass Decision

| Surface | Classic | Frost (REF-1) | Aurora (REF-2) |
|---|---|---|---|
| **Hybrid Strategy** | Existing `.ultraThinMaterial` + `AppColors.cardBackground` + system chrome glass. | **Custom frosted surface** for cards/panels (Material + top-bright white gradient + 1pt top-edge white highlight + dual soft shadows) + **system glass** for buttons/toolbars/tab bar. | **System glass** for chrome/buttons/tab bar; **test `.glassEffect(.regular, in:)` on large panels** over `AmbientBackground` in Step 5/6—keep only if contrast ≥ 4.5:1 and scrolling stays smooth, otherwise fall back to strong-blur custom frosted surface. |
| **Card Radius** | `14pt` (`hero: 18pt`) | `28pt` (`hero: 30pt`) | `24pt` (`hero: 28pt`) |
| **Card Fill (Light)** | `.ultraThinMaterial` + `lightCardSurface` | `.thinMaterial` + vertical gradient `white.opacity(0.86)` (top) → `white.opacity(0.58)` (bottom) | `.ultraThinMaterial` + cool tinted glass `white.opacity(0.28)` (or `.glassEffect`) |
| **Card Fill (Dark)** | `.ultraThinMaterial` + `darkCardSurface` | `.thinMaterial` + vertical gradient `slate.opacity(0.72)` (top) → `slate.opacity(0.48)` (bottom) | `.regularMaterial` + deep indigo-slate `Color(0.08,0.12,0.24).opacity(0.55)` |
| **Stroke / Highlight** | `1pt` accent gradient border | `1pt` top-edge luminous white (`0.95` light / `0.28` dark) fading to subtle cool grey (`0.12`) | `0.85pt` crisp light border (`white.opacity(0.45)` light / `0.24` dark) |
| **Shadows** | Single subtle accent shadow (`radius: 4–10`) | Dual soft shadows: top-left light (`white.opacity(0.75)` light, `(-3, -3)`, `r: 8`) + bottom-right faint dark (`black.opacity(0.08)` light / `0.32` dark, `(4, 6)`, `r: 14`) | Soft ambient depth shadow (`black.opacity(0.16)`, `(0, 8)`, `r: 18`) |
| **Form Fields** | System grouped row | Inset pill (`Capsule` / `16pt`) with subtle inner top shadow & cool tint | Translucent pill with thin light border |
| **Reduce Transparency** | Solid `BrandCard` / `screenBackground` | Solid `#FFFFFF` (light) / `#1E2533` (dark) with `1pt` border | Solid `#EBF2FA` (light) / `#131B2E` (dark) with `1pt` border |

---

## 5. Ambient Backgrounds (`Core/DesignSystem/AmbientBackground.swift`)

- **Classic**: Existing `AppScreenBackgroundModifier` (`AppColors.screenGradient(for:)` + top-trailing radial glow).
- **Frost (REF-1)**:
  - *Light*: Cool grey-blue canvas (`#DCE5F0` → `#E8EEF5`) with a soft radial white-blue light (`#F7FAFD`) centered top-leading.
  - *Dark*: Deep cool slate-blue (`#0F1520` → `#172030`) with a soft cool-blue radial glow (`#26364F`).
- **Aurora (REF-2)**:
  - *Light*: Steel-blue canvas (`#A8C4E0` → `#C6D8EC`) with soft blurred diagonal ribbons (indigo `#6366F1`, rose-pink `#EC4899`, soft white).
  - *Dark*: Vivid steel-blue / deep midnight backdrop (`#12223D` → `#1B365D`) with flowing blurred ribbons (electric indigo `#5B5FEF`, vibrant pink `#D946EF` / `#EC4899`, soft cyan-white).
  - *Performance & Reduce Motion*: Drawn with lightweight pre-blurred `Canvas` / `MeshGradient` or static `Ellipse` layers (`drawingGroup()`). Static when `accessibilityReduceMotion` is enabled; optional ultra-slow drift (`24s+` ease) only when Reduce Motion is off.

---

## 6. Buttons Migration Plan

All interactive buttons maintain a minimum **44×44pt** hit target on iOS (32pt min height on macOS).

| Control / Style | Frost & Aurora | Classic | OS Fallback (`< 26.0`) |
|---|---|---|---|
| **Primary CTA** (`PrimaryButtonStyle`, Save/Confirm) | `.buttonStyle(.glassProminent)` + `.tint(theme.accent)` | Keep gradient `PrimaryButtonStyle` (preserves Classic identity) | `.buttonStyle(.borderedProminent)` |
| **Secondary Action** (`SecondaryButtonStyle`, Cancel/Filter/Repair) | `.buttonStyle(.glass)` | Keep `SecondaryButtonStyle` | `.buttonStyle(.bordered)` |
| **Destructive Action** (`DestructiveButtonStyle`) | `.buttonStyle(.glassProminent)` + `.tint(AppColors.danger)` | Keep `DestructiveButtonStyle` | `.buttonStyle(.borderedProminent)` |
| **Completion & Count Rings** (`CompletionButton`, `CountRingButton`) | Interactive glass circle (`.glassEffect(.regular.interactive(), in: Circle())`) + gradient check/progress arc inside `44×44pt` frame | Keep current bordered ring | `.ultraThinMaterial` circle |
| **Toolbar & Nav Buttons** | System toolbar items (system draws Liquid Glass automatically) | System toolbar items | System toolbar items |
| **Sheet Island Header** (`SheetIslandHeader`) | `.buttonStyle(.glass)` / `.glassProminent` | Current `AppGlassSurface` | `.ultraThinMaterial` |

---

## 7. Glass Icon Style (`Core/DesignSystem/GlassIcon.swift`)

### 7.1 SwiftUI Vector Implementation
`GlassIcon(symbol: String, tint: Color, size: CGFloat = 28)` — vector, themeable, Dynamic Type friendly (scales with `@ScaledMetric`):
1. **Back Layer (Glowing Gradient Accent)**: Rounded square (`cornerRadius: size * 0.28`, continuous) filled with `LinearGradient([tint.opacity(0.95), tint.opacity(0.65)])`, slightly offset (`x: -1.5, y: 1.5`) with soft glow (`tint.opacity(0.32)`, `radius: size * 0.22`).
2. **Foreground Layer (Frosted Glass)**: Rounded square filled with `.ultraThinMaterial` + subtle white/tint gradient overlay, `1px` luminous white specular stroke along top-leading edges (`LinearGradient([.white.opacity(0.85), .white.opacity(0.15), .clear])`), and soft inner glow.
3. **Symbol Layer**: `Image(systemName: symbol)` using `.symbolRenderingMode(.hierarchical)` (or `.palette` where multi-tone helps) with consistent `.semibold` weight on a `24×24` base proportion.
4. **Classic Mode**: When `theme.visualTheme == .classic`, `IconTile` can retain its flat tinted square (or `GlassIcon` adapts cleanly) so Classic stays intact.

### 7.2 Required Icon Inventory (13+ Core Domains)
Consistent `.semibold` stroke weight and continuous rounded corners across:
1. **Home / Today**: `house.fill` / `sun.max.fill`
2. **Habits**: `repeat.circle.fill` / `checkmark.circle.fill`
3. **Tasks**: `checklist`
4. **Goals**: `target`
5. **Settings**: `gearshape.fill`
6. **Add**: `plus`
7. **Report / Analytics**: `chart.bar.xaxis`
8. **Group / Folder**: `folder.fill`
9. **Reminder / Bell**: `bell.fill`
10. **Note**: `note.text`
11. **Pause**: `pause.circle.fill`
12. **Flag / Priority**: `flag.fill`
13. **Backup**: `externaldrive.fill.badge.icloud` / `arrow.up.doc.fill`

**Adoption Scope:**
- **Use `GlassIcon`**: Habit & group icons, Dashboard summary cards, section headers, Settings rows, empty states, and the habit/task icon pickers.
- **Keep SF Symbols**: `TabView` tabs and toolbar items (system draws their Liquid Glass; use `.fill` variants for selected state and `.palette` rendering where helpful).
- **Future Bespoke Artwork Note**: If custom raster/vector artwork is commissioned later, export as SVG/PDF with separate `"accent"` and `"glass"` layers and template rendering (non-blocking for Phase 11).

---

## 8. Settings Theme Switcher (`AppearanceCustomizationView` & `SettingsView`)

- Add a **"المظهر" / Theme** section in `SettingsView` (directly accessible, and synced with `AppearanceCustomizationView`):
  - **Three tappable live-thumbnail theme preview cards** (`Classic`, `Frost`, `Aurora`), each rendering a miniature live preview of its ambient background, card surface, glass icon, and pill button.
  - **Existing Appearance picker** (`النظام / فاتح / داكن`) stays separate right alongside it.
  - Selecting a theme updates `theme.visualThemeRaw` immediately with `@AppStorage` persistence and zero restart on iPhone, iPad, and macOS (including separate Settings & MenuBar scenes via `.appTheme(theme)`).

---

## 9. Risks, Performance, Accessibility & Rollback Plan

### 9.1 Risks & Mitigations
1. **Legibility over Aurora Ribbons**: Saturated pink/indigo ribbons behind translucent panels can drop contrast below 4.5:1. *Mitigation*: Measure contrast over lightest and darkest ribbon regions; increase panel fill opacity / material thickness rather than altering text color.
2. **Scroll Frame Drops in 30+ Row Lists**: Applying `.glassEffect` or heavy blur on every `HabitRow` / `TaskRow` can drop frames. *Mitigation*: Profile with 30+ rows; keep blur/glass on **containers** (`appGroupedContainer`, command decks, hero cards) and use lightweight tinted fills on individual scrolling rows if needed.
3. **macOS Dual-Surface Clash**: `AppRootView` on macOS has a custom `macSidebarRail` and `macIntegratedTopBar`. *Mitigation*: Adapt `macSidebarGradient` and `macIntegratedTopBar` pills to read `ThemeTokens` for Frost/Aurora while keeping the exact layout and 72pt collapsed width.
4. **RTL Mirroring**: Ensure top-leading specular highlights, `GlassIcon` offset, `HabitCheckControl`, `HabitDayNoteField`, and horizontal theme cards mirror cleanly in Arabic RTL.

### 9.2 Rollback Plan
- Zero SwiftData schema or data model changes; `AppSettingsKeys.visualTheme` defaults to `.classic` (or can be switched back to Classic in 1 tap).
- Every step keeps the app buildable; no git commits are made until owner acceptance, so `git checkout -- .` cleanly reverts any step if needed.
