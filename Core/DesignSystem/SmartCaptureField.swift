import SwiftUI

/// حقل الكتابة الأول في كل نموذج: يكتب المستخدم جملة طبيعية، وبعد مهلة قصيرة
/// يُرسل النص إلى محلل حتمي. الحقل لا يحفظ شيئاً بنفسه؛ مجرد إشارة للمحلل.
struct SmartCaptureField: View {
    let placeholder: String
    @Binding var text: String
    var focus: FocusState<Bool>.Binding
    var systemImage: String = "sparkles"
    var onSubmit: () -> Void = {}
    var onAnalyze: (String) -> Void = { _ in }
    var debounceMilliseconds: Int = 450
    var minLines: Int = 1
    var maxLines: Int = 4

    @State private var analyzeTask: Task<Void, Never>?
    @Environment(AppTheme.self) private var theme

    var body: some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.colorIdentity.accent)
                .padding(.top, 3)
                .accessibilityHidden(true)

            TextField(placeholder, text: $text, axis: .vertical)
                .font(.title3.weight(.medium))
                .lineLimit(minLines...maxLines)
                .focused(focus)
                .submitLabel(.done)
                .onSubmit(onSubmit)
                .accessibilityLabel(placeholder)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            AppColors.secondarySurface,
            in: RoundedRectangle(cornerRadius: AppRadius.control + 4, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.control + 4, style: .continuous)
                .strokeBorder(AppColors.cardStroke, lineWidth: 1)
        }
        .onChange(of: text) { _, newValue in
            scheduleAnalysis(for: newValue)
        }
        .onAppear {
            onAnalyze(text)
        }
        .onDisappear {
            analyzeTask?.cancel()
        }
    }

    private func scheduleAnalysis(for value: String) {
        analyzeTask?.cancel()
        let delay = debounceMilliseconds
        analyzeTask = Task { @MainActor in
            do {
                try await Task.sleep(for: .milliseconds(delay))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            onAnalyze(value)
        }
    }
}
