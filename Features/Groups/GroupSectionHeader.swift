import SwiftUI

struct GroupSectionHeader: View {
    let group: ItemGroup?
    /// عندما تكون كل العناصر بلا مجموعة (وهي الحالة الشائعة) لا فائدة من عنوان
    /// «بدون مجموعة»، فنخفيه لتوفير مساحة.
    var hidesWhenOnlyUngrouped = false

    var body: some View {
        if hidesWhenOnlyUngrouped && group == nil {
            Color.clear.frame(height: 0)
        } else {
            header
        }
    }

    private var header: some View {
        SectionHeader(
            title: group?.name ?? "بدون مجموعة",
            systemImage: group?.icon ?? "tray",
            tint: group?.color ?? AppColors.secondaryText
        )
    }
}
