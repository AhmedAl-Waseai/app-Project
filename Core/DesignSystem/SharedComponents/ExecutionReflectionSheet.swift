import SwiftUI

/// ورقة خفيفة وغير مزعجة لتسجيل سبب التعثر أو التأجيل أو الملاحظة لأي نشاط.
/// تدعم تعدد الأسباب والملاحظة الاختيارية والتخطي، ولا تمنح أو تخصم XP.
struct ExecutionReflectionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppTheme.self) private var theme

    let entityID: UUID
    let entityTitle: String
    let domain: ReflectionActivityDomain
    let dayKey: String
    let initialState: ActivityExecutionState
    var onSaved: ((ExecutionReflectionEntry) -> Void)? = nil

    @State private var selectedState: ActivityExecutionState
    @State private var selectedReasons: Set<ExecutionPresetReason> = []
    @State private var noteText: String = ""

    private var isEnglish: Bool { AppLanguage.current() == .english }

    private var availableStates: [ActivityExecutionState] {
        switch domain {
        case .habit, .routine:
            return [.notExecuted, .skipped, .deferred, .blocked]
        case .goal, .milestone:
            return [.blocked, .deferred, .notExecuted, .cancelled]
        default:
            return [.notExecuted, .deferred, .blocked, .cancelled, .skipped]
        }
    }

    init(
        entityID: UUID,
        entityTitle: String,
        domain: ReflectionActivityDomain,
        dayKey: String = DayKey.today(calendar: .gregorian()).rawValue,
        initialState: ActivityExecutionState = .notExecuted,
        onSaved: ((ExecutionReflectionEntry) -> Void)? = nil
    ) {
        self.entityID = entityID
        self.entityTitle = entityTitle
        self.domain = domain
        self.dayKey = dayKey
        self.initialState = initialState
        self.onSaved = onSaved

        let existing = ExecutionReflectionStore.latestEntry(for: entityID, dayKey: dayKey)
        _selectedState = State(initialValue: existing?.state ?? initialState)
        _selectedReasons = State(initialValue: Set(existing?.presetReasons ?? []))
        _noteText = State(initialValue: existing?.note ?? "")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    headerSection
                    statusSection
                    reasonsSection
                    noteSection
                    actionsSection
                }
                .padding(AppSpacing.md)
            }
            .appScreenBackground()
            .navigationTitle(isEnglish ? "Execution Note" : "سبب التعثر والملاحظة")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isEnglish ? "Close" : "إغلاق") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 460)
        #endif
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            DomainBadge(
                title: domain.title(isEnglish: isEnglish),
                systemImage: "text.bubble",
                tint: theme.colorIdentity.accent
            )
            Text(entityTitle)
                .font(AppTypography.sectionTitle)
            Text(isEnglish
                 ? "Capture what got in the way so your weekly review stays realistic. No XP is added or removed."
                 : "سجّل ما حدث بهدوء لتبقى مراجعتك واقعية. لا يغيّر هذا السجل نقاط XP.")
                .font(.caption)
                .foregroundStyle(AppColors.secondaryText)
        }
    }

    private var statusSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(isEnglish ? "Status" : "الحالة")
                .font(.caption.weight(.bold))
                .foregroundStyle(AppColors.secondaryText)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AppSpacing.xs) {
                    ForEach(availableStates) { state in
                        statusChip(for: state)
                    }
                }
            }
        }
    }

    private func statusChip(for state: ActivityExecutionState) -> some View {
        let active = selectedState == state
        return Button {
            selectedState = state
        } label: {
            Label(state.title(isEnglish: isEnglish), systemImage: state.systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(active ? Color.white : Color.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    active ? theme.colorIdentity.accent : AppColors.secondarySurface,
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
    }

    private var reasonsSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(isEnglish ? "What happened? (Optional, multi-select)" : "ما السبب؟ (اختياري، يمكنك اختيار أكثر من سبب)")
                .font(.caption.weight(.bold))
                .foregroundStyle(AppColors.secondaryText)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], spacing: 8) {
                ForEach(ExecutionPresetReason.reasons(for: domain)) { reason in
                    reasonButton(for: reason)
                }
            }
        }
    }

    private func reasonButton(for reason: ExecutionPresetReason) -> some View {
        let selected = selectedReasons.contains(reason)
        let bgColor: Color = selected ? theme.colorIdentity.accent.opacity(0.12) : AppColors.secondarySurface
        let strokeColor: Color = selected ? theme.colorIdentity.accent.opacity(0.5) : Color.clear

        return Button {
            if selected {
                selectedReasons.remove(reason)
            } else {
                selectedReasons.insert(reason)
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.caption)
                    .foregroundStyle(selected ? theme.colorIdentity.accent : AppColors.secondaryText)
                Text(reason.title(isEnglish: isEnglish))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                bgColor,
                in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                    .strokeBorder(strokeColor, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var noteSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(isEnglish ? "Note (Optional)" : "ملاحظة إضافية (اختياري)")
                .font(.caption.weight(.bold))
                .foregroundStyle(AppColors.secondaryText)

            TextField(
                isEnglish ? "Short context for later..." : "ملاحظة مختصرة للرجوع إليها لاحقاً...",
                text: $noteText,
                axis: .vertical
            )
            .lineLimit(2...5)
            .padding(12)
            .background(AppColors.secondarySurface, in: RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous))
        }
    }

    private var actionsSection: some View {
        HStack(spacing: AppSpacing.sm) {
            Button(isEnglish ? "Skip" : "تخطي") {
                dismiss()
            }
            .buttonStyle(SecondaryButtonStyle())

            Button {
                let entry = ExecutionReflectionStore.record(
                    entityID: entityID,
                    domain: domain,
                    dayKey: dayKey,
                    state: selectedState,
                    presetReasons: Array(selectedReasons),
                    note: noteText
                )
                onSaved?(entry)
                dismiss()
            } label: {
                Label(isEnglish ? "Save Note" : "حفظ الملاحظة", systemImage: "checkmark.circle.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle())
        }
    }
}
