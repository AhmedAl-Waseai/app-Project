import SwiftUI
import SwiftData

struct HabitsView: View {
    var body: some View {
        ContentUnavailableView(
            "متتبّع العادات",
            systemImage: "checkmark.circle",
            description: Text("هذه واجهة مبدئية. سنبني هنا لاحقاً.")
        )
        .navigationTitle(AppSection.habits.title)
    }
}

#Preview {
    NavigationStack { HabitsView() }
        .modelContainer(AppModelContainer.make(inMemory: true))
}
