# Phase 03 — Data Architecture & Date Handling

## Assessment and gate report

**Status: Implemented in the working copy. macOS build and tests pass; the iOS Simulator test build succeeds, but iOS test execution and device-level checks remain outstanding.**

Update (2026-12-03, implementation): Phase 03 was implemented after the user explicitly
chose to start it despite the remaining Phase 02/Phase 01 manual checks. The implementation
adds `DayKey`, `HabitSchedulePeriod`, `HabitLogService`, a V1 → V2 migration with backfill
and dedupe, historical schedule resolution, injected clocks/calendars, time-zone/day-change
observers, and Phase 03 tests. See `PROJECT_PROGRESS.md` for the exact build/test results
and the remaining manual checks. The gate report and original audit below are kept for
traceability and are not a claim that the gate was formally cleared.

The sections below record the original gate findings and the technical plan. They are
kept for traceability; see `PROJECT_PROGRESS.md` for the current verification status.

Date of verification: 2026-12-03
Environment: Xcode 27.2 (27B52), Swift 6.4.2 toolchain, macOS arm64.

---

## 1. Phase gate verification

### 1.1 Phase 02 — Automated Testing: NOT COMPLETE

Evidence from the repository and build system:

- `xcodebuild -list` reports only one target: `app Project`. There is no unit-test or
  UI-test target.
- There is no `Tests/` directory and no `import XCTest` / `import Testing` anywhere in
  the source tree.
- The only automated checks are `Tools/LogicChecks/main.swift` and
  `Tools/run-logic-checks.sh`. That script:
  - compiles a hand-picked subset of source files with `swiftc -swift-version 5`;
  - hard-codes the absolute path `/Users/ahmed/Documents/untitled folder/app Project`;
  - is not connected to Xcode, a test plan, or CI;
  - is not run by `xcodebuild test`;
  - uses `Date.now` and `Calendar.current`, so it is not deterministic around midnight,
    month boundaries, DST, or time-zone changes;
  - covers only basic streak, schedule, group-bucketing, and progress behavior. It does
    not cover reports, reminders, persistence, migration, duplicate logs, widgets, or
    time zones.
- I ran it: all 13 checks pass, but that is a smoke test, not Phase 02.

**Conclusion: Phase 02 is incomplete and unverified. It must not be marked complete.**

### 1.2 Phase 01 — still not verified: BUILD FAILS

A macOS Debug build was run with:

```sh
xcodebuild -project "app Project.xcodeproj" \
  -scheme "app Project" \
  -configuration Debug \
  -destination 'platform=macOS' \
  -derivedDataPath /tmp/pos-dd \
  CODE_SIGNING_ALLOWED=NO build
```

Result: `** BUILD FAILED **` with two unique compile errors (8 diagnostic lines).
The same two errors also fail the iOS Simulator build
(`-destination 'generic/platform=iOS Simulator'`, exit 65):

1. `App/AppModelContainer.swift:32`
   `error: property 'localizedDescription' is not available due to missing import of defining module 'Foundation' [#MemberImportVisibility]`
2. `Features/AppIntents/PersonalOSIntents.swift:39`
   `error: cannot convert value of type 'String' to expected argument type 'IntentDialog'`
   (the same pattern exists at line 88)

Neither error is a Phase 03 design issue. Both are Phase 01 build blockers. In addition,
there is no evidence in the repository that the Phase 01 manual checks were performed:
notification budget/deep-link, persistent-store recovery, and macOS PDF/CSV save dialog.

`REVIEW.md` says the project builds on macOS and iOS. The actual Xcode 27.2 build
contradicts that statement. Documentation must be treated as stale until a real build
and the manual checks pass.

### 1.3 Gate decision

Do not start Phase 03. Fix Phase 01 build blockers, run the Phase 01 manual checks, then
create and verify a real Phase 02 test target. Only after that should Phase 03 begin.

---

## 2. Audit of the current data architecture

### 2.1 Model and storage map

| Model | Fields relevant to dates | Current meaning |
|---|---|---|
| `Habit` | `id: UUID`, `createdAt: Date`, `targetWeekdays: [Int]`, `reminderMinutes: Int?`, `logs: [HabitLog]` | `createdAt` is a raw instant. `targetWeekdays` is the *current* schedule only; it has no effective date and is applied to all history. Weekday values use `Calendar` numbering: 1 = Sunday … 7 = Saturday. |
| `HabitLog` | `id: UUID`, `date: Date`, `habit: Habit?` | `date` is normalized once in `init` with `Calendar.current.startOfDay(for:)`. It stores an absolute instant whose calendar day depends on the time zone used when it was created and when it is read. |
| `DailyTask` | `id: UUID`, `day: Date`, `isDone: Bool`, `completedAt: Date?`, `createdAt: Date` | `day` is normalized to local start of day in `init`. `completedAt` is an instant. |
| `ItemGroup` | `createdAt: Date` | Not part of habit history. |
| `HabitSchedulePeriod` | — | Does not exist. This is the missing historical-schedule model. |

Schema/migration state:

- `AppSchema.models` is the only model list.
- `AppSchemaV1` is the only versioned schema.
- `AppMigrationPlan` has `schemas = [AppSchemaV1.self]` and `stages = []`.
- Any structural change therefore requires a real V2 schema and migration. The current
  "lightweight migration" assumption is not yet backed by a versioned plan.

### 2.2 How dates are normalized

- `HabitLog.init(date:)`:
  `self.date = Calendar.current.startOfDay(for: date)`.
  This captures the device's current time zone at insert time. No time-zone identifier
  is stored with the record.
- `DailyTask.init(title:day:groupID:)`:
  `self.day = Calendar.current.startOfDay(for: day)`.
  Same time-zone capture problem.
- `Habit.createdAt` is not normalized. `existed(on:)` compares
  `startOfDay(createdAt) <= startOfDay(date)` every time.
- `HabitLog.date` is documented as "always start of day", but that is only true relative
  to the calendar/time zone in use when it was created.

### 2.3 How completion is calculated

- `isCompleted(on:)` scans the in-memory `logs` array and uses
  `Calendar.current.isDate(_:inSameDayAs:)`.
- `toggle(on:)` scans for matching logs. If any match, it deletes **all** matches.
  Otherwise it inserts one `HabitLog`.
- `currentStreak`, `bestStreak`, `isAtRisk`, `completion`, `dailyProgress`, reports,
  CSV export, and reminders all ultimately call `isCompleted` / `isScheduled` /
  `existed` with `Calendar.current`.
- `HabitReport` additionally calls `Date.now` and `Calendar.current` inside helper
  methods (`makeLast7Days`, `makeWeeks`, `makeItem`, `makeWeekdayAverages`,
  `ReportDay.weekday`), so even if a caller passes a date/calendar, parts of the report
  ignore it.

### 2.4 How scheduled weekdays are represented

- `targetWeekdays: [Int]` on `Habit` uses `Calendar.component(.weekday)` numbering.
- Empty array is treated as "every day" in `isScheduled` and `scheduleDescription`.
- `Weekday.ordered()` uses `calendar.firstWeekday` only for display order. The stored
  numbers themselves are absolute weekday numbers, so changing the first day of the week
  does not change semantics, only the order in the editor.
- The schedule is mutable in place. `AddEditHabitView.save()` writes
  `habit.targetWeekdays = days` directly. There is no record of when the schedule
  changed or what it was before.

### 2.5 How changing a schedule affects history

This is the central Phase 03 defect.

- `isScheduled(on:)` always reads the current `targetWeekdays`.
- Therefore, editing a habit from "every day" to "weekends only" immediately rewrites:
  - today's and future scheduled days;
  - last 7 / last 30 completion denominators;
  - current and best streaks;
  - the 12-week activity map;
  - weekday averages;
  - the hierarchical report;
  - CSV export;
  - reminder generation.
- Historical completions are not deleted, but they are reinterpreted against the new
  schedule. A day that was scheduled and missed last month can become "off" (and stop
  breaking a streak), or vice versa.
- `HabitHistoryView` uses the same current schedule to decide which past days can be
  toggled, so history editing is also retroactively controlled.
- Undo (`DeletedHabitSnapshot`) stores only the current `targetWeekdays`, so restoring a
  deleted habit cannot restore earlier schedule periods.

### 2.6 How duplicate `HabitLog` records can occur

There is no database uniqueness constraint and no logical day key.

Current serial behavior:

- `toggle` deletes all matching logs before inserting, so a simple on/off sequence in
  one context does not create duplicates.

Realistic duplicate paths:

1. **Concurrent contexts.** The UI uses `mainContext`; App Intents create a separate
   `ModelContext(container)` on `MainActor`. If a completion happens from Siri/Shortcuts
   while the UI toggles the same habit, both can fetch "no log", both insert, and both
   save.
2. **Time-zone drift.** A log stored as local midnight in one time zone can be seen as a
   different calendar day after the device time zone changes. A later completion on the
   "same" logical day can then insert a second log that `isDate(inSameDayAs:)` may or may
   not match.
3. **Undo restore.** `DeletedHabitSnapshot.restore` recreates one log per stored date. If
   the snapshot already contained duplicates, they are restored as duplicates.
4. **Future CloudKit/sync.** Once sync exists, two devices can insert the same logical
   completion independently.
5. **Manual/imported data.** There is no repair or dedupe pass.

Also note that orphan `HabitLog` records with `habit == nil` are possible if data is
manipulated outside the relationship API; cascade delete only covers habit deletion.

### 2.7 Time-zone and calendar correctness

What is already correct:

- Day arithmetic generally uses `Calendar.date(byAdding: .day, ...)`, not fixed 86,400
  second offsets. This is the right primitive for DST.
- `isDate(_:inSameDayAs:)` and `startOfDay(for:)` are calendar-aware.
- Reminder fire dates are built with calendar components and a non-repeating
  `UNCalendarNotificationTrigger`.

What is wrong or fragile:

1. **Absolute instants as logical days.** `HabitLog.date` and `DailyTask.day` are
   instants that happen to equal local midnight. They do not carry the time zone that
   gave them meaning. A device time-zone change can move a record to the previous or next
   calendar day.
2. **No injected clock/calendar.** Logic uses `.now` and `Calendar.current` internally.
   Tests cannot freeze "today"; reports can differ depending on when they are rendered.
3. **`ReportDay.weekday`** uses `Calendar.current` even when a different calendar was
   passed to the report.
4. **`HabitReportItem.days`** uses `calendar.isDateInToday(day)` instead of comparing to
   the report's reference day. A report generated with an injected date can still mark
   the real "today" as pending.
5. **`makeLast7Days`, `makeWeeks`, `makeItem`, `makeWeekdayAverages`** all read `.now`
   directly.
6. **`activitySquares`** uses `calendar.dateInterval(of: .weekOfYear, ...)`. The grid
   depends on `firstWeekday` and time zone, and the UI labels/columns must stay in sync.
7. **`TodayFocusCard` busy-day stamp** stores
   `Calendar.current.startOfDay(for: .now).timeIntervalSince1970` in `@AppStorage`.
   After a time-zone change, yesterday's stamp can equal today's start instant (or vice
   versa), so "busy day" can be wrongly on/off.
8. **`WidgetSnapshot.isFromToday`** uses `Calendar.current.isDateInToday(updatedAt)`.
   The snapshot has no logical day key.
9. **`HabitReminder`** identifiers use local year/month/day. On a time-zone change,
   pending requests keep their absolute fire instants and old identifiers until the app
   becomes active and calls `refreshAll`. There is no `NSSystemTimeZoneDidChange` /
   day-change observer.
10. **`DailyTask.isOverdue` / `isUpcoming`** compare a stored instant (`day`) to
    `startOfDay(now)`. If `day` was normalized in a different time zone, it can be
    off by one day.
11. **`HabitLog(date:)` and `toggle(on:)`** both normalize, but at different moments.
    A time-zone change between the two calls can produce a log that does not match the
    requested day.
12. **`HabitReminder.refreshAll` budget allocation** is order-dependent: habits are
    processed in query order and each can take up to 7 slots. With more than about eight
    reminder-enabled habits, later habits receive zero reminders. It also removes all
    owned pending requests before adding new ones; a crash in between loses reminders.
13. **DST itself** is mostly handled by `Calendar`, but because storage is local
    midnight instants, the same logical date can have different offsets across DST
    transitions. This is another reason to store a calendar day, not an instant.
14. **`Calendar.current` may be non-Gregorian.** On a device configured with the Islamic
    (Umm al-Qura) or another calendar, `Calendar.current.dateComponents([.year, .month,
    .day])` and `DateFormatter` with `calendar = Calendar.current` produce non-Gregorian
    dates. Reminder identifiers, CSV date columns, and any future `DayKey` derived from
    `Calendar.current` would then use that calendar. Storage and export should use a
    fixed Gregorian calendar; only display should follow the user's calendar preference.
15. **`HabitReminder.date(fromMinutes:)`** adds minutes to `startOfDay` with
    `date(byAdding: .minute, ...)`. On a spring-forward DST day, 08:00 wall-clock is not
    480 minutes after local midnight (it is 420 or 540 depending on the transition), so
    the time picker can show the wrong hour on that day. Use
    `date(bySettingHour:minute:second:of:)` or construct `DateComponents` instead.

### 2.8 Widget and report consistency

- `WidgetSync.refresh(in:)` uses the same `dailyProgress` / `progress` functions as the
  app, so at write time the numbers are consistent.
- The snapshot stores only aggregate counts and up to eight habit items. The widget
  cannot recompute history or schedule; it trusts the snapshot.
- `WidgetSnapshot` has `updatedAt` but no `dayKey`, so the widget's staleness check is
  time-zone-dependent.
- **The widget target does not exist in the Xcode project.** `Widgets/PersonalOSWidgets.swift`
  is not listed in `project.xcproj`; `Core/Shared/WidgetSnapshot.swift` is only a member
  of the app target; there is no `.appex` target and no `.entitlements` file for the App
  Group. `SharedConfig.appGroupID` is therefore not actually configured. The widget code
  and the README claim are ahead of the project configuration.
- Reports and the widget both depend on the current `targetWeekdays`, so the historical
  schedule defect propagates to both.

### 2.9 Other relevant observations

- `Habit.logs` is a relationship array. `isCompleted` is O(number of logs), and reports
  call it for many days × habits. This is acceptable for small data but will degrade.
- `HabitReport.report` computes roughly 84 days × habits plus weekday averages and group
  items; no caching. Fine for now, but tests should include a larger fixture.
- The project uses `SWIFT_VERSION = 5.0` with `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`
  and approachable-concurrency upcoming features. The `nonisolated struct` workaround in
  `WidgetSnapshot.swift` is a symptom of this mixed mode. Any Phase 03 type that crosses
  isolation boundaries should be `Sendable` and nonisolated where appropriate.
- `AppSchema.models` and `AppSchemaV1.models` are `nonisolated` static properties. Keep
  that pattern for V2.
- `AppModelContainer.open()` uses `cloudKitDatabase: .none`; iCloud is intentionally off.
  Do not add CloudKit in Phase 03.
- `README.md` says the app supports Arabic RTL and English; the current code pins Arabic
  (`AppLocale.arabic`, `.environment(\.layoutDirection, .rightToLeft)`) and has no
  English localization. Phase 03 should not change that.
- The `Tools/LogicChecks` executable is compiled with Swift 5 settings, while the app is
  compiled with the Xcode 27.2 default-isolation settings. It cannot catch actor-isolation
  or SDK API drift.

---

## 3. Phase 03 design (implemented in the working copy)

### 3.1 Canonical logical day (`DayKey`)

Introduce a small value type:

```swift
struct DayKey: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    let year: Int
    let month: Int
    let day: Int
    // "yyyy-MM-dd" for storage, sorting, and stable identifiers
}
```

Requirements:

- `DayKey(date:calendar:)` extracts year/month/day in the caller's calendar/time zone.
- `date(in:calendar:)` returns local midnight for display.
- `adding(days:)` and `weekday` use a fixed Gregorian calendar with a fixed time zone
  (UTC) so day arithmetic and weekday derivation never depend on DST or the device zone.
- Store day keys as `String` in SwiftData for portability and simple equality. A
  `String` is also easy to index later.
- Do not use `Date` as a logical day in new code. Keep `createdAt` / `completedAt` as
  instants for audit and ordering.

Add fields:

- `HabitLog.dayKey: String`
- `DailyTask.dayKey: String`
- `Habit.createdDayKey: String`
- `HabitSchedulePeriod.startDayKey: String`
- `WidgetSnapshot.dayKey: String`

For backward compatibility during the transition, `HabitLog.date` and `DailyTask.day`
can remain as legacy/display fields, but they must be derived from the day key, never
used as the source of truth.

### 3.2 Historical schedule model

Recommended: a separate `HabitSchedulePeriod` model.

```swift
@Model
final class HabitSchedulePeriod {
    var id: UUID = UUID()
    var habitID: UUID = UUID()
    var startDayKey: String = ""
    var weekdays: [Int] = []      // empty = every day, matching current semantics
    var createdAt: Date = Date.now
}
```

Why a separate model:

- Each schedule change is an immutable row; history cannot be rewritten by editing the
  habit.
- Easy to fetch all periods for a habit and resolve the active one.
- Easy to include in delete/undo snapshots.
- Avoids putting a growing encoded array on `Habit`.

Resolution:

```swift
func weekdays(on day: DayKey, periods: [HabitSchedulePeriod]) -> [Int] {
    periods
        .filter { $0.startDayKey <= day.storageKey }
        .max { $0.startDayKey < $1.startDayKey }?
        .weekdays ?? defaultWeekdays
}
```

- On create: insert one period starting at `createdDayKey` with the chosen weekdays.
- On edit: if the weekday set changed, insert a new period starting at the effective day.
  Never mutate or delete past periods.
- On delete: delete the habit's periods. The undo snapshot stores them and restores them.
- Migration: seed one period per existing habit at its `createdDayKey` using its current
  `targetWeekdays`. This preserves today's behavior for all history but cannot recover
  schedule changes made before the migration. That limitation must be stated in the
  release notes.

Effective-date decision (needs product sign-off):

- **Option A (recommended for UX):** edits take effect at the start of the current day.
  Today's list updates immediately; days before today are untouched. This does not
  rewrite historical completion data.
- **Option B (strict "future only"):** edits take effect at the start of tomorrow. Today
  keeps the old schedule until tomorrow. This is stricter but can confuse users who edit
  a habit and still see it scheduled today.

Either way, the past is never rewritten. The choice should be documented and tested.

Alternative (not recommended): store `scheduleHistory: [SchedulePeriod]` as a Codable
value on `Habit`. It is a smaller schema surface, but value semantics make undo,
migration, and per-day queries harder, and SwiftData does not index into the array.

### 3.3 `HabitLog` uniqueness

Application-level invariant, not a database-only constraint:

- Add `dayKey` to `HabitLog`.
- Centralize completion in one service, e.g. `HabitLogService`:
  - `logs(habitID:dayKey:context:)` fetch;
  - `toggle(...)`: if any log exists, delete all for that habit/dayKey; otherwise insert
    one; save;
  - `ensureSingle(...)`: used after any insert path.
- Make the UI and App Intents call the same service. Do not duplicate toggle logic in
  `Habit+Logic` and in intents.
- On migration/repair, group logs by `(habitID, dayKey)` and keep exactly one. Keeping
  one is safe because duplicates represent the same logical completion; log the number
  removed and never touch a distinct day.
- Do not rely solely on `@Attribute(.unique)`:
  - SwiftData does not support a composite unique constraint on `(habitID, dayKey)`.
  - A single synthesized `key = "\(habitID)|\(dayKey)"` property with `.unique` is
    possible, but its upsert/merge behavior and future CloudKit compatibility are not
    safe assumptions. CloudKit does not support unique constraints.
  - Keep the database schema free of unique constraints and enforce the invariant in one
    tested code path. If a unique key is added later, it must be a deliberate decision
    with migration and sync tests.

### 3.4 Time-zone and DST correctness

- Store logical days as `DayKey`; never derive a logical day from an absolute instant at
  read time.
- Inject `now`, `today`, `calendar`, and `timeZone` into all pure logic. Remove `.now`
  and `Calendar.current` from `HabitReport` helpers.
- Iterate days with `DayKey` + fixed Gregorian UTC arithmetic. No 86,400-second offsets.
- Format for display with the user's current calendar/time zone.
- Observe time-zone and day changes:
  - `NSSystemTimeZoneDidChange` (or `Notification.Name.NSSystemTimeZoneDidChange`);
  - `NSCalendarDayChanged` (or scene activation);
  - refresh reminders, widget snapshot, busy-day state, and visible reports.
- Busy day: store a `DayKey` string instead of an epoch timestamp. Migrate the old stamp
  if it maps to today; otherwise clear it.
- Widget: snapshot includes `dayKey`; staleness is `snapshot.dayKey == todayKey`, not
  `isDateInToday(updatedAt)`.
- Reminders:
  - Build a desired set of `(identifier, fireDate)` from resolved schedule periods.
  - Add/replace all desired requests first, then remove owned pending requests whose
    identifiers are not in the desired set. This avoids a crash window with no reminders.
  - Allocate the 60-request budget globally by earliest fire date, not per habit in query
    order, so one habit cannot starve the rest.
  - Re-run on time-zone/day change and on scene activation.
- `DailyTask` overdue/upcoming/carry-over use `DayKey` comparisons.

### 3.5 Migration plan (V1 → V2)

1. Add `AppSchemaV2` with:
   - `HabitLog.dayKey`, `DailyTask.dayKey`, `Habit.createdDayKey`;
   - new `HabitSchedulePeriod` model;
   - `WidgetSnapshot` is not a SwiftData model; its `dayKey` is a value change.
2. `AppMigrationPlan.schemas = [AppSchemaV1.self, AppSchemaV2.self]`.
3. Structural stage: `.lightweight` if all new properties have defaults and the new model
   is additive. Verify with a real V1 store, not just an in-memory fresh store.
4. Data backfill stage (custom `MigrationStage` or an idempotent post-open repair):
   - For each `Habit`: derive `createdDayKey` from `createdAt` using the device's current
     calendar/time zone at migration time; insert one `HabitSchedulePeriod` at that day
     with the current `targetWeekdays`.
   - For each `HabitLog`: derive `dayKey` from `date` in the current calendar/time zone;
     dedupe by `(habitID, dayKey)`.
   - For each `DailyTask`: derive `dayKey` from `day`.
   - Convert or clear the busy-day stamp.
5. Failure behavior: keep the existing `AppModelContainer.OpenResult` error screen and
   retry path. Never fall back to an in-memory store in production. Never delete the
   user's store.
6. Back up the store before migration in manual tests; run migration tests against a
   copied V1 store containing:
   - logs on DST transition days;
   - logs created under a different time zone;
   - duplicate logs for the same habit/day;
   - orphan logs with `habit == nil`;
   - habits with empty weekdays (daily);
   - habits created before their first log.

Important limitation: existing `HabitLog.date` values do not contain the time zone that
originally gave them meaning. Migration can only interpret them in the device's current
time zone. If the user has already changed time zones, some historical days may shift.
There is no way to recover the original intent from the current schema. Document this
honestly; do not claim perfect preservation.

### 3.6 Tests required before Phase 03 is accepted

Add a real test target (Swift Testing or XCTest) to the Xcode project. Use an in-memory
SwiftData container and a fixed clock/calendar. Suggested cases:

**DayKey**
- round-trip date → key → date;
- leap day;
- DST spring-forward and fall-back;
- same instant interpreted in `Asia/Riyadh`, `America/Los_Angeles`, `Europe/London`;
- weekday derivation independent of device zone.

**Habit existence and schedule**
- before / on / after `createdDayKey`;
- empty weekdays = every day;
- selected weekdays across week boundaries;
- schedule period before change, on effective day, after change;
- changing schedule does not change historical `isScheduled` results;
- creation period is used for dates before the first explicit change.

**Streaks and risk**
- today completed / today pending;
- yesterday missed;
- off days do not break a streak;
- creation-day boundary;
- logs before creation (legacy data);
- DST transition;
- best streak >= current streak.

**Completion and reports**
- last 7 / last 30 denominators use the schedule active on each day;
- previous 7 window does not overlap last 7;
- activity squares align with `firstWeekday`;
- weekday averages use the injected calendar;
- report generated with a fixed `today` does not depend on wall-clock time;
- CSV matrix uses historical schedule.

**Uniqueness**
- repeated toggle on/off leaves zero or one log;
- two independent contexts completing the same habit/day produce one log after service
  call;
- migration collapses pre-existing duplicates and preserves one record;
- undo restore does not duplicate logs;
- duplicate detection across a time-zone change.

**DailyTask**
- due/overdue/upcoming across day boundaries;
- carry-over across time-zone/DST;
- completedAt behavior.

**Reminders**
- pure `ReminderPlanner` candidate generation for 7 days;
- 60-request budget is allocated by earliest fire date and does not starve later habits;
- completed days and off days are skipped;
- time-zone change refreshes identifiers/times;
- desired-set reconciliation removes stale owned requests but preserves external ones.

**Migration**
- V1 fixture → V2: day keys, created day keys, seeded schedule periods, deduped logs,
  preserved completion dates, error path on corrupt store.

**Widget**
- snapshot `dayKey` staleness;
- widget and app produce the same counts for the same day.

The existing `Tools/LogicChecks` can remain as a fast smoke test, but it must not be
counted as Phase 02 coverage. It should be made deterministic or replaced by the test
target.

### 3.7 Suggested sequencing

1. **Close Phase 01** (not part of Phase 03):
   - add `import Foundation` to `AppModelContainer.swift`;
   - wrap App Intent dialog strings in `IntentDialog`;
   - build macOS and iOS Simulator;
   - run the Phase 01 manual checks and record actual results.
2. **Complete Phase 02**:
   - add a real test target;
   - cover current behavior (including the defects above as characterization tests);
   - run `xcodebuild test` on macOS and iOS Simulator;
   - update `PROJECT_PROGRESS.md` and `PHASE_HANDOFF.md` with exact results.
3. **Phase 03A — canonical day + uniqueness**:
   - `DayKey`, `dayKey` fields, V2 migration, dedupe service, deterministic tests.
4. **Phase 03B — schedule history**:
   - `HabitSchedulePeriod`, effective-date behavior, report/reminder/CSV/undo updates,
     tests.
5. **Phase 03C — time-zone/day-change behavior**:
   - observers, busy-day key, widget key, reminder reconciliation, tests.
6. **Manual verification matrix**:
   - create a habit, complete days, change schedule, confirm history unchanged;
   - change device time zone and confirm today/history/report/widget stay correct;
   - DST transition simulation;
   - duplicate completion via UI and Shortcut;
   - V1 store migration with backup and restore;
   - reminder budget with >8 habits;
   - PDF/CSV export after schedule changes.

### 3.8 Open decisions and risks

- **Effective date for schedule edits:** today vs tomorrow (product decision).
- **Legacy date fields:** keep `HabitLog.date` / `DailyTask.day` during transition, or
  remove them in V2? Keeping them reduces UI churn but risks two sources of truth.
  Recommendation: keep as deprecated derived fields for one release, then remove.
- **Migration ambiguity:** historical time-zone intent cannot be recovered. Document it.
- **SwiftData migration reliability:** relationships, new models, and backfill need a
  real-store test, not only an in-memory test.
- **Test target in Xcode 27.2's JSON project format:** adding a target may require Xcode
  UI or careful project-file editing. Verify `xcodebuild test` works before writing
  Phase 03 tests.
- **Performance:** `Habit.logs` scans and repeated report computation will need caching
  or indexed day keys if data grows.
- **CloudKit (future):** do not add unique constraints now; design the uniqueness
  service so it can later handle sync conflicts.
- **Widget:** the widget target and App Group are still missing. Phase 03 should not
  claim widget correctness until the extension is actually built.

---

## 4. Bottom line

- Phase 03 is implemented in the working copy: canonical `DayKey`, historical
  `HabitSchedulePeriod`, application-level log uniqueness with startup repair, injected
  clock/calendar logic, day/time-zone observers, and a tested V1 → V2 migration.
- macOS: 45 tests pass. iOS Simulator: the test build succeeds, but test execution is
  blocked by the missing simulator runtime.
- The Phase 02 gate was never formally completed; the user explicitly chose to proceed.
  Phase 01 manual checks (notification budget/deep-link, store recovery, PDF/CSV save) and
  the Phase 03 device-level checks remain outstanding.
- Known gaps: legacy log time-zone intent cannot be recovered during migration;
  `DailyTask.day` is still a local-midnight `Date`; uniqueness is application-level, not a
  database constraint; the widget extension/App Group is still not in the Xcode project.

**Recommended next action:** install an iOS Simulator runtime and run the suite there, then
complete the manual checks above with a backed-up store. Do not claim device-level
verification until those checks are actually performed.
