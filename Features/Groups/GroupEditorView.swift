import SwiftUI
import SwiftData

struct GroupEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var groups: [ItemGroup]

    private let group: ItemGroup?

    @State private var name: String
    @State private var icon: String
    @State private var colorName: String
    @FocusState private var nameFocused: Bool

    init(group: ItemGroup? = nil) {
        self.group = group
        _name = State(initialValue: group?.name ?? "")
        _icon = State(initialValue: group?.icon ?? GroupIcons.all[0])
        _colorName = State(initialValue: group?.colorName ?? AppPalette.blue.rawValue)
    }

    private var selectedColor: Color {
        AppPalette(rawValue: colorName)?.color ?? AppColors.accent
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: AppSpacing.md) {
                        ZStack {
                            Circle()
                                .fill(selectedColor.opacity(0.15))
                            Image(systemName: icon)
                                .font(.title2)
                                .foregroundStyle(selectedColor)
                        }
                        .frame(width: 54, height: 54)

                        Text(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                             ? "مجموعة جديدة"
                             : name)
                            .font(AppTypography.rowTitle)
                            .lineLimit(1)

                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, AppSpacing.xs)
                    .accessibilityElement(children: .combine)
                }

                Section("الاسم") {
                    TextField("مثال: رياضة", text: $name)
                        .focused($nameFocused)
                        .submitLabel(.done)
                }

                Section("الأيقونة") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 48), spacing: AppSpacing.sm)],
                              spacing: AppSpacing.sm) {
                        ForEach(GroupIcons.all, id: \.self) { symbol in
                            iconButton(symbol)
                        }
                    }
                    .padding(.vertical, AppSpacing.xs)
                }

                Section("اللون") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: AppSpacing.sm)],
                              spacing: AppSpacing.sm) {
                        ForEach(AppPalette.allCases) { item in
                            colorButton(item)
                        }
                    }
                    .padding(.vertical, AppSpacing.xs)
                }
            }
            .formStyle(.grouped)
            .navigationTitle(group == nil ? "مجموعة جديدة" : "تعديل المجموعة")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ", action: save).disabled(!canSave)
                }
            }
            .task {
                guard group == nil else { return }
                try? await Task.sleep(for: .milliseconds(300))
                nameFocused = true
            }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 500)
        #endif
    }

    private func iconButton(_ symbol: String) -> some View {
        let selected = icon == symbol
        return Button { icon = symbol } label: {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(selected ? Color.white : Color.primary)
                .frame(width: 44, height: 44)
                .background(selected ? selectedColor : Color.secondary.opacity(0.15), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(GroupIcons.title(for: symbol))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func colorButton(_ item: AppPalette) -> some View {
        let selected = colorName == item.rawValue
        return Button { colorName = item.rawValue } label: {
            Circle()
                .fill(item.color)
                .frame(width: 32, height: 32)
                .overlay {
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let group {
            group.name = trimmed
            group.icon = icon
            group.colorName = colorName
        } else {
            let nextOrder = (groups.map(\.sortOrder).max() ?? -1) + 1
            context.insert(ItemGroup(name: trimmed, icon: icon, colorName: colorName, sortOrder: nextOrder))
        }
        try? context.save()
        dismiss()
    }
}
