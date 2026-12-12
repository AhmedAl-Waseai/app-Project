import Foundation
import Observation
import SwiftData
import SwiftUI

/// منسق جلسة التركيز النشطة عبر التطبيق لتغذية `PersistentFocusBar` و`FocusTimerView`
/// من مصدر واحد بدون إنشاء محرك تركيز ثانٍ.
@MainActor
@Observable
final class FocusSessionCoordinator {
    static let shared = FocusSessionCoordinator()

    var activeHabitID: UUID? = nil
    var sessionTitle: String = ""
    var targetMinutes: Int = 15
    var totalSeconds: Int = 15 * 60
    var remainingSeconds: Int = 15 * 60
    var isPaused: Bool = true
    var day: DayKey = DayKey.today(calendar: .gregorian())
    var tint: Color
    var didComplete: Bool = false

    private init() {
        self.tint = AppColors.electricIndigo
    }

    private var tickerTask: Task<Void, Never>? = nil

    var isActive: Bool {
        activeHabitID != nil || (!sessionTitle.isEmpty && remainingSeconds > 0 && totalSeconds > 0 && !isPaused)
    }

    var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        let elapsed = max(0, totalSeconds - remainingSeconds)
        return min(max(Double(elapsed) / Double(totalSeconds), 0), 1)
    }

    func startOrAttach(
        habit: Habit,
        targetMinutes: Int,
        day: DayKey = DayKey.today(calendar: .gregorian()),
        autoStart: Bool = false
    ) {
        let safeMins = max(1, targetMinutes)
        if activeHabitID == habit.id && !didComplete {
            if autoStart && isPaused {
                resume()
            }
            return
        }
        stopTicker()
        self.activeHabitID = habit.id
        self.sessionTitle = habit.name
        self.targetMinutes = safeMins
        self.totalSeconds = safeMins * 60
        self.remainingSeconds = safeMins * 60
        self.day = day
        self.tint = habit.color
        self.didComplete = false
        self.isPaused = !autoStart
        if autoStart {
            startTicker()
        }
    }

    func startStandalone(title: String, minutes: Int = 25, tint: Color? = nil) {
        let safeMins = max(1, minutes)
        stopTicker()
        self.activeHabitID = nil
        self.sessionTitle = title
        self.targetMinutes = safeMins
        self.totalSeconds = safeMins * 60
        self.remainingSeconds = safeMins * 60
        self.day = DayKey.today(calendar: .gregorian())
        self.tint = tint ?? AppColors.electricIndigo
        self.didComplete = false
        self.isPaused = false
        startTicker()
    }

    func setPreset(minutes: Int) {
        let safeMins = max(1, minutes)
        stopTicker()
        isPaused = true
        didComplete = false
        targetMinutes = safeMins
        totalSeconds = safeMins * 60
        remainingSeconds = safeMins * 60
    }

    func addMinutes(_ minutes: Int) {
        let delta = max(1, minutes) * 60
        totalSeconds += delta
        remainingSeconds += delta
    }

    func reset() {
        stopTicker()
        isPaused = true
        didComplete = false
        remainingSeconds = totalSeconds
    }

    func togglePause() {
        if isPaused {
            resume()
        } else {
            pause()
        }
    }

    func pause() {
        isPaused = true
        stopTicker()
    }

    func resume() {
        guard !didComplete else { return }
        isPaused = false
        startTicker()
    }

    /// ينهي الجلسة الحالية ويسجل الوقت المنقضي بأمان عبر `ActivityProgressEngine` و`HabitSmartPersistence`.
    func finishAndClear(
        in context: ModelContext,
        habits: [Habit],
        incrementOneUnitOnSave: Bool = false
    ) {
        stopTicker()
        let elapsedSeconds = max(totalSeconds - remainingSeconds, 0)
        let elapsedMinutes = elapsedSeconds / 60

        if let habitID = activeHabitID, let habit = habits.first(where: { $0.id == habitID }) {
            let smartProfile = HabitSmartPersistence.profile(for: habit.id)
            let habitKind = HabitProgressService.kind(for: habit.id, in: context)
            let isPureDuration = smartProfile.executionMode == .duration
                || (habitKind == .duration && smartProfile.executionMode != .media && smartProfile.executionMode != .bookPages)

            if elapsedSeconds > 0 {
                let addMedia = (smartProfile.executionMode == .media && incrementOneUnitOnSave && didComplete) ? 1 : 0
                let addReps = (smartProfile.executionMode == .repetition && incrementOneUnitOnSave && didComplete) ? 1 : 0
                HabitSmartPersistence.recordSession(
                    for: habit.id,
                    on: day,
                    addSeconds: elapsedSeconds,
                    addMedia: addMedia,
                    addRepetitions: addReps
                )
            }

            if isPureDuration && elapsedMinutes > 0 {
                let current = HabitProgressService.count(for: habit.id, on: day, in: context)
                _ = ActivityProgressEngine.setCountedHabitProgress(
                    current + elapsedMinutes,
                    for: habit,
                    on: day,
                    source: "focusTimer",
                    in: context
                )
            } else if didComplete {
                if habitKind == .counted && incrementOneUnitOnSave {
                    _ = ActivityProgressEngine.incrementCountedHabit(
                        by: 1,
                        for: habit,
                        on: day,
                        source: "focusTimer",
                        in: context
                    )
                } else if habitKind == .done {
                    _ = ActivityProgressEngine.markHabitCompleted(
                        habit,
                        on: day,
                        source: "focusTimer",
                        in: context
                    )
                }
            }
            try? context.save()
            WidgetSync.refresh(in: context)
            Task { await HabitReminder.refresh(habit: habit) }
        } else if elapsedMinutes > 0 {
            _ = ActivityProgressEngine.recordFocusSession(
                title: sessionTitle.isEmpty ? "جلسة تركيز" : sessionTitle,
                durationMinutes: elapsedMinutes,
                linkedTaskID: nil,
                linkedHabitID: nil,
                now: day.date(),
                in: context
            )
            try? context.save()
        }

        clearSession()
    }

    func clearSession() {
        stopTicker()
        activeHabitID = nil
        sessionTitle = ""
        isPaused = true
        didComplete = false
    }

    private func startTicker() {
        stopTicker()
        tickerTask = Task { @MainActor [weak self] in
            while let self, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, !self.isPaused else { break }
                if self.remainingSeconds > 0 {
                    self.remainingSeconds -= 1
                    if self.remainingSeconds == 0 {
                        self.isPaused = true
                        self.didComplete = true
                        break
                    }
                } else {
                    break
                }
            }
        }
    }

    private func stopTicker() {
        tickerTask?.cancel()
        tickerTask = nil
    }
}
