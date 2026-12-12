import SwiftUI

/// اقتراح واحد قابل للنقر من سجل المستخدم (آخر قيمة أو أكثرها تكراراً).
struct RecentSuggestion: Identifiable {
    let id: String
    var title: String
    var subtitle: String? = nil
    var systemImage: String? = nil
    var tint: Color = AppColors.accent
    let action: () -> Void
}

/// صف اقتراحات أفقية. لا يخمّن شيئاً بنفسه؛ يعرض فقط قيماً جاءت من سجل
/// المستخدم، واللمس يملأ الحقول ظاهراً.
struct RecentSuggestionRow: View {
    var title: String = "اقتراحات"
    var suggestions: [RecentSuggestion]

    var body: some View {
        if !suggestions.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(AppColors.secondaryText)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: AppSpacing.sm) {
                        ForEach(suggestions) { suggestion in
                            Button(action: suggestion.action) {
                                HStack(spacing: 6) {
                                    if let systemImage = suggestion.systemImage {
                                        Image(systemName: systemImage)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(suggestion.tint)
                                    }

                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(suggestion.title)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)

                                        if let subtitle = suggestion.subtitle, !subtitle.isEmpty {
                                            Text(subtitle)
                                                .font(.caption2)
                                                .foregroundStyle(AppColors.secondaryText)
                                                .lineLimit(1)
                                        }
                                    }
                                }
                                .padding(.horizontal, 11)
                                .padding(.vertical, 7)
                                .frame(minHeight: 44)
                                .background(
                                    suggestion.tint.opacity(0.10),
                                    in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                                )
                                .overlay {
                                    RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                                        .strokeBorder(suggestion.tint.opacity(0.24), lineWidth: 1)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }
}
