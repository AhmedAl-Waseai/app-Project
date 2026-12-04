import SwiftUI
import SwiftData

/// منتقي مجموعة يُستعمل داخل نماذج الإضافة والتعديل في أي وحدة
struct GroupPicker: View {
    @Binding var selection: UUID?
    @Query(sort: \ItemGroup.sortOrder) private var groups: [ItemGroup]

    var body: some View {
        Picker("المجموعة", selection: $selection) {
            Label("بدون مجموعة", systemImage: "tray")
                .tag(UUID?.none)

            ForEach(groups) { group in
                Label(group.name, systemImage: group.icon)
                    .tag(UUID?.some(group.id))
            }
        }
    }
}
