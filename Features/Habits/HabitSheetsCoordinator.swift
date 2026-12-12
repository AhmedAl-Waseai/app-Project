import SwiftUI

enum HabitSheet: Identifiable {
    case add
    case edit(Habit)

    var id: String {
        switch self {
        case .add: "add"
        case .edit(let habit): habit.id.uuidString
        }
    }
}

/// منسق النوافذ المنبثقة لشاشة العادات لفصل منطق العرض عن منطق قائمة العادات.
struct HabitSheetsCoordinator: ViewModifier {
    let habits: [Habit]
    let groups: [ItemGroup]
    let selectedDay: DayKey

    @Binding var activeSheet: HabitSheet?
    @Binding var showsGroups: Bool
    @Binding var habitHistory: Habit?
    @Binding var focusHabit: Habit?
    @Binding var showsReport: Bool
    @Binding var showsAdhkar: Bool
    @Binding var showsLibrary: Bool
    @Binding var detailReportHabit: Habit?
    @Binding var bookReaderHabit: Habit?
    @Binding var bookProgressHabit: Habit?
    @Binding var sosHabit: Habit?
    @Binding var adhkarHabit: Habit?
    @Binding var showsRoutineEditor: Bool
    @Binding var editingRoutine: Routine?
    @Binding var routineStoreRevision: UUID

    func body(content: Content) -> some View {
        content
            .sheet(item: $activeSheet) { sheet in
                Group {
                    switch sheet {
                    case .add: AddEditHabitView()
                    case .edit(let habit): AddEditHabitView(habit: habit)
                    }
                }
                .appSheetPresentation()
            }
            .sheet(isPresented: $showsGroups) {
                GroupsManagerView()
                    .appSheetPresentation()
            }
            .sheet(item: $habitHistory) { habit in
                HabitHistoryView(habit: habit)
                    .appSheetPresentation()
            }
            .sheet(item: $focusHabit) { habit in
                FocusTimerView(habit: habit, day: selectedDay)
                    .appSheetPresentation()
            }
            .sheet(isPresented: $showsReport) {
                HabitReportView(habits: habits, groups: groups)
                    .appSheetPresentation()
            }
            .sheet(isPresented: $showsAdhkar) {
                AdhkarView()
                    .appSheetPresentation()
            }
            .sheet(isPresented: $showsLibrary) {
                MyLibraryView(showsCloseButton: true)
                    .appSheetPresentation()
            }
            .sheet(item: $detailReportHabit) { habit in
                PerHabitDetailReportView(habit: habit)
                    .appSheetPresentation()
            }
            .sheet(item: $bookReaderHabit) { habit in
                PDFBookReaderView(habit: habit)
                    .appSheetPresentation()
            }
            .sheet(item: $bookProgressHabit) { habit in
                BookProgressUpdateSheet(habit: habit)
                    .appSheetPresentation()
            }
            .sheet(item: $sosHabit) { habit in
                BadHabitSOSView(habit: habit)
                    .appSheetPresentation()
            }
            .sheet(item: $adhkarHabit) { habit in
                let configured = HabitSmartPersistence.profile(for: habit.id).adhkarPeriod
                AdhkarView(
                    initialPeriod: configured ?? AdhkarPeriod.matchingHabitName(habit.name),
                    linkedHabit: habit,
                    linkedDay: selectedDay
                )
                .appSheetPresentation()
            }
            .sheet(isPresented: $showsRoutineEditor, onDismiss: { routineStoreRevision = UUID() }) {
                RoutineEditorView(routine: editingRoutine, habits: habits) {
                    routineStoreRevision = UUID()
                }
                .appSheetPresentation()
            }
    }
}

extension View {
    func habitSheetsCoordinator(
        habits: [Habit],
        groups: [ItemGroup],
        selectedDay: DayKey,
        activeSheet: Binding<HabitSheet?>,
        showsGroups: Binding<Bool>,
        habitHistory: Binding<Habit?>,
        focusHabit: Binding<Habit?>,
        showsReport: Binding<Bool>,
        showsAdhkar: Binding<Bool>,
        showsLibrary: Binding<Bool>,
        detailReportHabit: Binding<Habit?>,
        bookReaderHabit: Binding<Habit?>,
        bookProgressHabit: Binding<Habit?>,
        sosHabit: Binding<Habit?>,
        adhkarHabit: Binding<Habit?>,
        showsRoutineEditor: Binding<Bool>,
        editingRoutine: Binding<Routine?>,
        routineStoreRevision: Binding<UUID>
    ) -> some View {
        modifier(
            HabitSheetsCoordinator(
                habits: habits,
                groups: groups,
                selectedDay: selectedDay,
                activeSheet: activeSheet,
                showsGroups: showsGroups,
                habitHistory: habitHistory,
                focusHabit: focusHabit,
                showsReport: showsReport,
                showsAdhkar: showsAdhkar,
                showsLibrary: showsLibrary,
                detailReportHabit: detailReportHabit,
                bookReaderHabit: bookReaderHabit,
                bookProgressHabit: bookProgressHabit,
                sosHabit: sosHabit,
                adhkarHabit: adhkarHabit,
                showsRoutineEditor: showsRoutineEditor,
                editingRoutine: editingRoutine,
                routineStoreRevision: routineStoreRevision
            )
        )
    }
}
