import XCTest
@testable import PersonalOS

@MainActor
final class Phase5DHabitsGoalsFocusTests: XCTestCase {

    private func makeDefaults(_ name: String) -> UserDefaults {
        let suiteName = "Phase5D.\(name).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }

    func testFocusSessionCoordinatorSingleSourceLifecycle() {
        let coordinator = FocusSessionCoordinator.shared
        coordinator.clearSession()
        XCTAssertFalse(coordinator.isActive)

        let habit = Habit(name: "تركيز عميق", icon: "timer", colorName: "blue")
        coordinator.startOrAttach(habit: habit, targetMinutes: 25, autoStart: false)
        XCTAssertEqual(coordinator.activeHabitID, habit.id)
        XCTAssertEqual(coordinator.targetMinutes, 25)
        XCTAssertEqual(coordinator.remainingSeconds, 25 * 60)
        XCTAssertTrue(coordinator.isPaused)

        coordinator.addMinutes(5)
        XCTAssertEqual(coordinator.totalSeconds, 30 * 60)
        XCTAssertEqual(coordinator.remainingSeconds, 30 * 60)

        coordinator.setPreset(minutes: 15)
        XCTAssertEqual(coordinator.targetMinutes, 15)
        XCTAssertEqual(coordinator.remainingSeconds, 15 * 60)

        coordinator.clearSession()
        XCTAssertNil(coordinator.activeHabitID)
    }

    func testHabitReflectionAndAdhkarPreservationGrantZeroXP() {
        let defaults = makeDefaults("HabitReflection")
        let habit = Habit(name: "أذكار الصباح", icon: "sun.max.fill", colorName: "amber")
        XCTAssertTrue(AdhkarPeriod.isAdhkarHabit(name: habit.name))

        let entry = ExecutionReflectionStore.record(
            entityID: habit.id,
            domain: .habit,
            dayKey: "2026-12-10",
            state: .skipped,
            presetReasons: [.forgot, .lowEnergy],
            note: "تخطي لليوم دون إلغاء العادة",
            defaults: defaults
        )
        XCTAssertEqual(entry.state, .skipped)

        let rewards = RewardEngine.evaluate(habits: [habit], tasks: [], goals: [], defaults: defaults)
        XCTAssertEqual(rewards.totalXP, 0)
    }
}
