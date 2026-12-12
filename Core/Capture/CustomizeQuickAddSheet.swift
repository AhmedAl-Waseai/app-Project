import SwiftUI

/// شاشة تخصيص الإضافة السريعة: إظهار/إخفاء الأنواع، إعادة الترتيب، النوع الافتراضي،
/// السلوك بعد الحفظ، التركيز التلقائي، وإعادة التعيين للافتراضي.
struct CustomizeQuickAddSheet: View {
    @AppStorage(QuickCaptureKeys.showLabels) private var showActionLabels = true
    @AppStorage(QuickCaptureKeys.showDescription) private var showDescription = false
    @AppStorage(QuickCaptureKeys.actionOrder) private var actionOrderRaw = QuickCaptureKeys.defaultActionOrderRaw
    @AppStorage(QuickCaptureKeys.visibleTypes) private var visibleTypesRaw = QuickCaptureKeys.defaultVisibleTypesRaw
    @AppStorage(QuickCaptureKeys.typeOrder) private var typeOrderRaw = QuickCaptureKeys.defaultTypeOrderRaw
    @AppStorage(QuickCaptureKeys.defaultType) private var defaultTypeRaw = "auto"
    @AppStorage(QuickCaptureKeys.autoFocus) private var autoFocus = true
    @AppStorage(QuickCaptureKeys.closeAfterSave) private var closeAfterSave = true

    @Environment(\.dismiss) private var dismiss

    private var orderedTypes: [QuickComposerChoice] {
        let parsed = typeOrderRaw
            .split(separator: ",")
            .compactMap { QuickComposerChoice(rawValue: String($0)) }
        let missing = QuickComposerChoice.allCases.filter { !parsed.contains($0) }
        return parsed.isEmpty ? QuickComposerChoice.allCases : parsed + missing
    }

    private var visibleSet: Set<QuickComposerChoice> {
        let parsed = Set(visibleTypesRaw.split(separator: ",").compactMap { QuickComposerChoice(rawValue: String($0)) })
        return parsed.isEmpty ? Set(QuickComposerChoice.allCases) : parsed
    }

    private var currentActionOrder: [QuickAddActionSlot] {
        let parsed = actionOrderRaw
            .split(separator: ",")
            .compactMap { QuickAddActionSlot(rawValue: String($0)) }
        let missing = QuickAddActionSlot.allCases.filter { !parsed.contains($0) }
        return parsed.isEmpty ? QuickAddActionSlot.allCases : parsed + missing
    }

    var body: some View {
        NavigationStack {
            List {
                Section("السلوك العام") {
                    Picker("النوع الافتراضي عند الفتح", selection: $defaultTypeRaw) {
                        Text("تلقائي ذكي").tag("auto")
                        ForEach(QuickComposerChoice.allCases) { choice in
                            Label(choice.title, systemImage: choice.systemImage)
                                .tag(choice.rawValue)
                        }
                    }

                    Toggle("التركيز التلقائي على لوحة المفاتيح", isOn: $autoFocus)
                    Toggle("إغلاق النافذة تلقائياً بعد الحفظ", isOn: $closeAfterSave)
                    Toggle("إظهار عناوين الأزرار", isOn: $showActionLabels)
                    Toggle("إظهار حقل الملاحظة", isOn: $showDescription)
                }

                Section("الأنواع الظاهرة والترتيب") {
                    ForEach(orderedTypes) { choice in
                        let isVisible = visibleSet.contains(choice)
                        HStack(spacing: 12) {
                            Image(systemName: choice.systemImage)
                                .foregroundStyle(choice.tint)
                                .frame(width: 24)

                            Text(choice.title)
                                .font(.body.weight(.medium))

                            Spacer()

                            #if os(macOS)
                            HStack(spacing: 4) {
                                Button {
                                    moveType(choice, direction: -1)
                                } label: {
                                    Image(systemName: "chevron.up")
                                }
                                .buttonStyle(.borderless)
                                Button {
                                    moveType(choice, direction: 1)
                                } label: {
                                    Image(systemName: "chevron.down")
                                }
                                .buttonStyle(.borderless)
                            }
                            #endif

                            Toggle("", isOn: Binding(
                                get: { isVisible },
                                set: { newValue in
                                    toggleVisibility(choice, visible: newValue)
                                }
                            ))
                            .labelsHidden()
                            .disabled(isVisible && visibleSet.count <= 1)
                        }
                    }
                    .onMove { from, to in
                        var updated = orderedTypes
                        updated.move(fromOffsets: from, toOffset: to)
                        typeOrderRaw = updated.map(\.rawValue).joined(separator: ",")
                    }
                }

                Section("ترتيب الأزرار السريعة") {
                    ForEach(currentActionOrder) { slot in
                        HStack(spacing: 12) {
                            Image(systemName: slot.systemImage)
                                .foregroundStyle(AppColors.accent)
                                .frame(width: 24)
                            Text(slot.title)
                            Spacer()
                        }
                    }
                    .onMove { from, to in
                        var updated = currentActionOrder
                        updated.move(fromOffsets: from, toOffset: to)
                        actionOrderRaw = updated.map(\.rawValue).joined(separator: ",")
                    }
                }

                Section {
                    Button(role: .destructive) {
                        QuickCaptureKeys.resetDefaults()
                    } label: {
                        Label("إعادة التعيين للإعدادات الافتراضية", systemImage: "arrow.counterclockwise")
                    }
                    .accessibilityIdentifier("quickAdd.resetDefaultsButton")
                }
            }
            #if os(iOS)
            .environment(\.editMode, .constant(.active))
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .navigationTitle("تخصيص الإضافة السريعة")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                }
            }
        }
    }

    private func toggleVisibility(_ choice: QuickComposerChoice, visible: Bool) {
        var next = visibleSet
        if visible {
            next.insert(choice)
        } else if next.count > 1 {
            next.remove(choice)
        }
        visibleTypesRaw = QuickComposerChoice.allCases
            .filter { next.contains($0) }
            .map(\.rawValue)
            .joined(separator: ",")
    }

    private func moveType(_ choice: QuickComposerChoice, direction: Int) {
        var updated = orderedTypes
        guard let idx = updated.firstIndex(of: choice) else { return }
        let target = idx + direction
        guard updated.indices.contains(target) else { return }
        updated.swapAt(idx, target)
        typeOrderRaw = updated.map(\.rawValue).joined(separator: ",")
    }
}
