import SwiftUI
#if os(iOS)
import UIKit
#endif

/// عنصر قابل للتعديل داخل معاينة الالتقاط المتعدد.
private struct EditableMultiCaptureItem: Identifiable {
    let id = UUID()
    var isSelected: Bool = true
    var type: QuickComposerChoice
    var title: String
    var rawText: String
    var amountText: String
    var isIncome: Bool
    var isTransfer: Bool
    var dayOffset: Int
    var weekday: Int?
    var timeMinutes: Int?
    var priorityRaw: Int?
    var estimatedMinutes: Int?
    var habitKindRaw: Int?
    var habitTarget: Int?
    var habitUnit: String
    var habitCue: String?
    var habitWeekdays: [Int]?
    var sleepDurationMinutes: Int?
    var sleepBedHour: Int?
    var sleepBedMinute: Int?
    var sleepWakeHour: Int?
    var sleepWakeMinute: Int?
    var goalDeadlineKindRaw: Int?
    var goalMonths: Int
}

/// تخطيط متجاوب يلفّ أزرار الأنواع إلى صفين نظيفين عند ضيق العرض دون قصّ أي خيار.
private struct QuickCaptureFlowLayout: Layout {
    var spacing: CGFloat = 6
    var lineSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var usedWidth: CGFloat = 0

        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += lineHeight + lineSpacing
                lineHeight = 0
            }
            usedWidth = max(usedWidth, currentX + size.width)
            currentX += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }

        return CGSize(width: maxWidth.isFinite ? maxWidth : usedWidth, height: currentY + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var lineHeight: CGFloat = 0

        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += lineHeight + lineSpacing
                lineHeight = 0
            }
            view.place(at: CGPoint(x: currentX, y: currentY), proposal: ProposedViewSize(size))
            currentX += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}

/// بطاقة الإضافة السريعة الذكية (iPhone + iPad + macOS):
/// تخطيط متكيّف مع لوحة المفاتيح يفصل بوضوح بين الرأس، الإدخال، الأنواع، الفهم القابل للتعديل، وشريط الحفظ.
struct QuickComposerOverlay: View {
    let initialSection: AppSection
    var existingHabits: [QuickCaptureHabitInfo] = []
    var existingTaskTitlesToday: Set<String> = []
    var existingHabitNames: Set<String> = []
    var existingGoalTitles: Set<String> = []
    var hasSleepLoggedToday: Bool = false
    let onSaveInstant: (QuickComposerPayload) async -> QuickCaptureSaveResult
    let onOpenFullEditor: (QuickAddTarget, String) -> Void
    let onReviewSection: ((AppSection) -> Void)?
    let onDismiss: () -> Void

    @AppStorage(QuickCaptureKeys.showLabels) private var showActionLabels = true
    @AppStorage(QuickCaptureKeys.showDescription) private var showDescription = false
    @AppStorage(QuickCaptureKeys.visibleTypes) private var visibleTypesRaw = QuickCaptureKeys.defaultVisibleTypesRaw
    @AppStorage(QuickCaptureKeys.typeOrder) private var typeOrderRaw = QuickCaptureKeys.defaultTypeOrderRaw
    @AppStorage(QuickCaptureKeys.defaultType) private var defaultTypeRaw = "auto"
    @AppStorage(QuickCaptureKeys.autoFocus) private var autoFocus = true
    @AppStorage(QuickCaptureKeys.closeAfterSave) private var closeAfterSave = true

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    // المسودة والنص
    @State private var rawInput = ""
    @State private var notes = ""
    @State private var editableTitle = ""
    @State private var hasEditedTitleManually = false

    // التصنيف والتحليل
    @State private var selectedType: QuickComposerChoice? = nil
    @State private var isTypeLockedByUser = false
    @State private var parseResult: CaptureParseResult? = nil
    @State private var multiItems: [EditableMultiCaptureItem] = []

    // حقول المهمة / التاريخ
    @State private var dayOffset = 0
    @State private var priorityRaw: Int = 0

    // حقول المالية
    @State private var financeMode: Int = 0 // 0 = مصروف، 1 = دخل، 2 = تحويل
    @State private var amountText: String = ""

    // حقول العادة (فصل إنشاء عادة جديدة عن تسجيل جلسة لعادة حالية)
    @State private var isLoggingExistingHabit = false
    @State private var matchedHabitID: UUID? = nil
    @State private var sessionValueText: String = ""
    @State private var habitWeekdaysOnly = false

    // حقول النوم
    @State private var sleepHours = 8
    @State private var sleepQuality = 4

    // حقول الهدف
    @State private var goalMonths = 1
    @State private var intentionCategory: IntentionCategory = .general

    // حالة الحفظ والأخطاء والتكرار
    @State private var allowDuplicateOverride = false
    @State private var isSaving = false
    @State private var saveErrorMessage: String? = nil
    @State private var saveAttemptID = UUID()
    @State private var showsCustomizeSheet = false
    @State private var placeholderIndex = 0
    @FocusState private var focused: Bool

    // قياسات التخطيط المتكيّف مع لوحة المفاتيح
    @State private var isKeyboardVisible = false
    @State private var topChromeHeight: CGFloat = 152
    @State private var footerHeight: CGFloat = 58
    @State private var middleContentHeight: CGFloat = 0

    private let placeholderExamples: [String] = [
        "قراءة 20 دقيقة",
        "مراجعة الرياضيات غداً",
        "مصروف 250 مواصلات",
        "نمت 11 وصحيت 7",
        "إنهاء دورة Swift خلال شهرين"
    ]

    private var visibleChoices: [QuickComposerChoice] {
        QuickCaptureKeys.orderedVisibleChoices(orderRaw: typeOrderRaw, visibleRaw: visibleTypesRaw)
    }

    private var activeType: QuickComposerChoice {
        selectedType ?? defaultFallbackChoice
    }

    private var defaultFallbackChoice: QuickComposerChoice {
        if defaultTypeRaw != "auto", let explicit = QuickComposerChoice(rawValue: defaultTypeRaw) {
            return explicit
        }
        return QuickComposerChoice(section: initialSection)
    }

    private var trimmedInput: String {
        rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var effectiveTitle: String {
        let candidate = editableTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return candidate.isEmpty ? trimmedInput : candidate
    }

    private var activeTint: Color {
        activeType.tint
    }

    private var parsedAmountValue: Double? {
        let converted = FinanceQuickEntryParser.convertArabicIndicDigits(amountText)
            .replacingOccurrences(of: ",", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let val = Double(converted), val > 0 else { return nil }
        return val
    }

    private var isMultiMode: Bool {
        multiItems.count >= 2
    }

    private var selectedMultiCount: Int {
        multiItems.filter(\.isSelected).count
    }

    private var hasMiddleSection: Bool {
        !trimmedInput.isEmpty
            || (duplicateWarningText != nil && !allowDuplicateOverride)
            || saveErrorMessage != nil
    }

    private var canSave: Bool {
        guard !isSaving, !trimmedInput.isEmpty else { return false }
        if isMultiMode {
            let chosen = multiItems.filter(\.isSelected)
            guard !chosen.isEmpty else { return false }
            return chosen.allSatisfy { item in
                let t = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !t.isEmpty else { return false }
                if item.type == .finance {
                    let amt = Double(FinanceQuickEntryParser.convertArabicIndicDigits(item.amountText)) ?? 0
                    return amt > 0
                }
                return true
            }
        }
        if activeType == .finance {
            return parsedAmountValue != nil && !effectiveTitle.isEmpty
        }
        if activeType == .habit && isLoggingExistingHabit {
            return matchedHabitID != nil
        }
        return !effectiveTitle.isEmpty
    }

    private var duplicateWarningText: String? {
        guard !trimmedInput.isEmpty, !isMultiMode else { return nil }
        let norm = SmartText.normalize(effectiveTitle)
        switch activeType {
        case .task:
            if dayOffset == 0, existingTaskTitlesToday.contains(norm) {
                return "توجد مهمة بنفس الاسم اليوم"
            }
        case .habit:
            if !isLoggingExistingHabit, existingHabitNames.contains(norm) {
                return "توجد عادة بنفس الاسم — يمكنك تسجيل جلسة لها"
            }
        case .goal:
            if existingGoalTitles.contains(norm) {
                return "يوجد هدف نشط بنفس الاسم"
            }
        case .sleep:
            if hasSleepLoggedToday {
                return "يوجد سجل نوم مسجل لليوم بالفعل"
            }
        case .finance, .knowledge, .intention:
            break
        }
        return nil
    }

    private var isRegularContainer: Bool {
        #if os(macOS)
        return true
        #else
        return horizontalSizeClass == .regular
        #endif
    }

    private var surfaceBackground: Color {
        colorScheme == .dark
            ? Color(red: 0.11, green: 0.12, blue: 0.16)
            : Color.white
    }

    private var surfaceSecondaryFill: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.07)
            : Color(red: 0.945, green: 0.955, blue: 0.975)
    }

    private var hairlineStroke: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.11)
            : Color.black.opacity(0.07)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(colorScheme == .dark ? 0.52 : 0.32)
                .ignoresSafeArea()
                .onTapGesture {
                    dismissComposer(clearDraft: false)
                }

            GeometryReader { proxy in
                let maxCardHeight = isRegularContainer
                    ? min(540, max(280, proxy.size.height - 48))
                    : max(220, proxy.size.height - 12)

                VStack(spacing: 0) {
                    Spacer(minLength: 0)

                    composerCard(maxHeight: maxCardHeight)
                        .frame(maxWidth: isRegularContainer ? 560 : .infinity)
                        .padding(.horizontal, isRegularContainer ? 24 : 10)
                        .padding(.bottom, isRegularContainer ? 0 : (isKeyboardVisible ? 6 : 10))

                    if isRegularContainer {
                        Spacer(minLength: 0)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear {
            restoreDraftIfAny()
        }
        .onChange(of: rawInput) { _, newValue in
            allowDuplicateOverride = false
            saveErrorMessage = nil
            saveAttemptID = UUID()
            QuickCaptureDraftStore.save(text: newValue, notes: notes, lockedType: isTypeLockedByUser ? selectedType : nil)
            applySmartDetection(for: newValue)
        }
        .onChange(of: notes) { _, newNotes in
            QuickCaptureDraftStore.save(text: rawInput, notes: newNotes, lockedType: isTypeLockedByUser ? selectedType : nil)
        }
        #if os(iOS)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            withAnimation(.easeOut(duration: 0.22)) {
                isKeyboardVisible = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(.easeOut(duration: 0.22)) {
                isKeyboardVisible = false
            }
        }
        #endif
        .sheet(isPresented: $showsCustomizeSheet) {
            CustomizeQuickAddSheet()
                .appSheetPresentation()
        }
        .task {
            if autoFocus {
                try? await Task.sleep(for: .milliseconds(100))
                focused = true
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3.2))
                if rawInput.isEmpty {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        placeholderIndex = (placeholderIndex + 1) % placeholderExamples.count
                    }
                }
            }
        }
        #if os(macOS)
        .onExitCommand {
            dismissComposer(clearDraft: false)
        }
        #endif
    }

    // MARK: - البطاقة الرئيسية (رأس + إدخال + أنواع ثابتة في الأعلى، فهم ذكي قابل للتمرير في الوسط، شريط حفظ ثابت في الأسفل)

    private func composerCard(maxHeight: CGFloat) -> some View {
        let maxMiddleHeight = max(68, maxHeight - topChromeHeight - footerHeight)
        let resolvedMiddleHeight = middleContentHeight > 0
            ? min(middleContentHeight, maxMiddleHeight)
            : maxMiddleHeight

        return VStack(spacing: 0) {
            VStack(spacing: isKeyboardVisible ? 8 : 10) {
                headerBar
                inputArea
                typeSelectorBar
            }
            .padding(.horizontal, 14)
            .padding(.top, isKeyboardVisible ? 10 : 12)
            .padding(.bottom, 10)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height
            } action: { newHeight in
                topChromeHeight = newHeight
            }

            if hasMiddleSection {
                Divider().opacity(0.35)

                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: isKeyboardVisible ? 8 : 10) {
                        if !trimmedInput.isEmpty {
                            smartInterpretationSection
                        }
                        if let warning = duplicateWarningText, !allowDuplicateOverride {
                            duplicateBanner(message: warning)
                        }
                        if let error = saveErrorMessage {
                            errorBanner(message: error)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, isKeyboardVisible ? 8 : 10)
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { newHeight in
                        middleContentHeight = newHeight
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: resolvedMiddleHeight)
            }

            Divider().opacity(0.35)

            footerActionBar
                .padding(.horizontal, 14)
                .padding(.vertical, isKeyboardVisible ? 8 : 10)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { newHeight in
                    footerHeight = newHeight
                }
        }
        .background(
            surfaceBackground,
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(hairlineStroke, lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.45 : 0.15), radius: 18, y: 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("quickAdd.container")
    }

    // MARK: - A. Header (مضغوط وواضح، يفصل مؤشر الوضع التلقائي/اليدوي عن اختيار النوع)

    private var headerBar: some View {
        HStack(spacing: 8) {
            Text("إضافة سريعة")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.primary)

            if !trimmedInput.isEmpty {
                if isTypeLockedByUser {
                    Button {
                        isTypeLockedByUser = false
                        applySmartDetection(for: rawInput)
                    } label: {
                        HStack(spacing: 3) {
                            Text("يدوي")
                            Image(systemName: "arrow.uturn.backward")
                        }
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(activeTint)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(activeTint.opacity(0.10), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("يدوي، اضغط للعودة للكشف التلقائي")
                    .accessibilityIdentifier("quickAdd.detectedBadge")
                } else {
                    HStack(spacing: 3) {
                        Image(systemName: "sparkles")
                        Text("تلقائي")
                    }
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("quickAdd.detectedBadge")
                }
            }

            Spacer(minLength: 4)

            Button {
                showsCustomizeSheet = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
                    .background(surfaceSecondaryFill, in: Circle())
                    .frame(minWidth: 36, minHeight: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("تخصيص الإضافة السريعة")
            .accessibilityIdentifier("quickAdd.customizeButton")

            Button {
                dismissComposer(clearDraft: true)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
                    .background(surfaceSecondaryFill, in: Circle())
                    .frame(minWidth: 36, minHeight: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("إغلاق")
            .accessibilityIdentifier("quickAdd.closeButton")
        }
    }

    // MARK: - B. Input Area (مضغوط، مريح للعربية، ولا يهيمن على البطاقة)

    private var inputArea: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                TextField(
                    placeholderExamples[placeholderIndex],
                    text: $rawInput,
                    axis: .vertical
                )
                .font(.body.weight(.medium))
                .lineLimit(isKeyboardVisible ? 1...3 : 2...4)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit {
                    if canSave { submitInstant() }
                }
                .accessibilityIdentifier("quickAdd.inputField")

                if !rawInput.isEmpty {
                    Button {
                        rawInput = ""
                        editableTitle = ""
                        hasEditedTitleManually = false
                        QuickCaptureDraftStore.clear()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16))
                            .foregroundStyle(.tertiary)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("مسح النص")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, isKeyboardVisible ? 8 : 9)
            .background(surfaceSecondaryFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(focused ? activeTint.opacity(0.45) : hairlineStroke, lineWidth: 1)
            }

            if showDescription && !isKeyboardVisible {
                TextField("ملاحظة إضافية...", text: $notes, axis: .vertical)
                    .font(.footnote)
                    .lineLimit(1...2)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(surfaceSecondaryFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityIdentifier("quickAdd.notesField")
            }
        }
    }

    // MARK: - C. Type Selector (متجاوب بدون قصّ أي زر على الشاشات الصغيرة)

    private var typeSelectorBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                typeSelectorPills
            }

            QuickCaptureFlowLayout(spacing: 6, lineSpacing: 6) {
                typeSelectorPills
            }
        }
    }

    @ViewBuilder
    private var typeSelectorPills: some View {
        ForEach(Array(visibleChoices.enumerated()), id: \.element.id) { index, choice in
            let isSelected = activeType == choice
            Button {
                triggerLightHaptic()
                isTypeLockedByUser = true
                withAnimation(.snappy(duration: 0.2)) {
                    selectedType = choice
                }
                QuickCaptureDraftStore.save(text: rawInput, notes: notes, lockedType: choice)
                applySmartDetection(for: rawInput)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: choice.systemImage)
                        .font(.system(size: 11, weight: .semibold))
                    if showActionLabels {
                        Text(choice.title)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                    }
                    #if os(macOS)
                    Text("⌘\(index + 1)")
                        .font(.caption2.monospaced())
                        .opacity(0.6)
                    #endif
                }
                .foregroundStyle(isSelected ? .white : .primary)
                .padding(.horizontal, 10)
                .frame(minHeight: 34)
                .background(
                    isSelected ? choice.tint : surfaceSecondaryFill,
                    in: Capsule()
                )
                .overlay {
                    Capsule()
                        .strokeBorder(isSelected ? choice.tint : hairlineStroke, lineWidth: 0.8)
                }
                .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("quickAdd.type.\(choice.rawValue)")
            #if os(macOS)
            .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
            #endif
        }
    }

    // MARK: - D. Smart Interpretation Preview (خفيفة، مسطحة، وواضحة)

    @ViewBuilder
    private var smartInterpretationSection: some View {
        if isMultiMode {
            multiItemsPreview
        } else {
            VStack(alignment: .leading, spacing: isKeyboardVisible ? 8 : 9) {
                HStack(spacing: 6) {
                    Label(interpretationHeaderTitle, systemImage: "sparkles")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(activeTint)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    if activeType == .habit && !existingHabits.isEmpty {
                        Menu {
                            Button {
                                isLoggingExistingHabit = false
                            } label: {
                                Label("إنشاء عادة جديدة", systemImage: !isLoggingExistingHabit ? "checkmark" : "plus.circle")
                            }

                            Button {
                                isLoggingExistingHabit = true
                                if matchedHabitID == nil, let match = findBestHabitMatch() {
                                    matchedHabitID = match.habitID
                                }
                            } label: {
                                Label("تسجيل جلسة لعادة حالية", systemImage: isLoggingExistingHabit ? "checkmark" : "arrow.triangle.2.circlepath")
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(isLoggingExistingHabit ? "جلسة لعادة حالية" : "عادة جديدة")
                                    .lineLimit(1)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.system(size: 9, weight: .bold))
                            }
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(activeTint)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(activeTint.opacity(0.12), in: Capsule())
                        }
                        .accessibilityIdentifier("quickAdd.habitModePicker")
                    } else if let result = parseResult, !isTypeLockedByUser, !result.alternativeKinds.isEmpty {
                        ForEach(result.alternativeKinds.prefix(1), id: \.self) { alt in
                            let altChoice = QuickComposerChoice(captureKind: alt)
                            Button {
                                isTypeLockedByUser = true
                                selectedType = altChoice
                                applySmartDetection(for: rawInput)
                            } label: {
                                Text("أم \(altChoice.title)؟")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(altChoice.tint)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(altChoice.tint.opacity(0.11), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // العنوان القابل للتعديل بدون صندوق متداخل
                if activeType != .sleep && !(activeType == .habit && isLoggingExistingHabit) {
                    Divider().opacity(0.3)
                    HStack(spacing: 8) {
                        Text("العنوان")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                        TextField("العنوان", text: $editableTitle)
                            .font(.subheadline.weight(.semibold))
                            .onChange(of: editableTitle) { _, _ in
                                hasEditedTitleManually = true
                            }
                    }
                }

                Divider().opacity(0.3)

                contextualPreviewControls
            }
            .padding(11)
            .background(surfaceSecondaryFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(activeTint.opacity(0.18), lineWidth: 0.9)
            }
            .accessibilityIdentifier("quickAdd.interpretationCard")
        }
    }

    private var interpretationHeaderTitle: String {
        if activeType == .habit {
            return isLoggingExistingHabit ? "جلسة لعادة حالية" : "إنشاء عادة جديدة"
        }
        return "ما فهمه النظام"
    }

    @ViewBuilder
    private var contextualPreviewControls: some View {
        switch activeType {
        case .task:
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Button {
                        dayOffset = dayOffset == 0 ? 1 : (dayOffset == 1 ? -1 : 0)
                    } label: {
                        let dateText = dayOffset == 0 ? "اليوم" : (dayOffset == 1 ? "غداً" : "أمس")
                        previewChip(title: dateText, icon: "calendar", tint: activeTint)
                    }
                    .buttonStyle(.plain)

                    if let timeLabel = parseResult?.timeLabel {
                        previewChip(title: timeLabel, icon: "clock.fill", tint: activeTint)
                    }

                    Button {
                        priorityRaw = priorityRaw == 0 ? 2 : (priorityRaw == 2 ? 3 : 0)
                    } label: {
                        let pLabel = priorityRaw == 3 ? "عاجل" : (priorityRaw == 2 ? "متوسط" : "أولوية عادية")
                        previewChip(
                            title: pLabel,
                            icon: "flag.fill",
                            tint: priorityRaw == 3 ? AppColors.emberCoral : activeTint
                        )
                    }
                    .buttonStyle(.plain)

                    if let est = parseResult?.estimatedMinutes {
                        previewChip(title: "\(est) د", icon: "timer", tint: activeTint)
                    }
                }
            }

        case .habit:
            if isLoggingExistingHabit {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text("العادة")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)

                        Menu {
                            ForEach(existingHabits) { h in
                                Button {
                                    matchedHabitID = h.id
                                    if (h.isDuration || h.isCounted), sessionValueText.isEmpty {
                                        sessionValueText = String(parseResult?.habitTarget ?? (h.isDuration ? 15 : 1))
                                    }
                                } label: {
                                    HStack {
                                        Text(h.name)
                                        if matchedHabitID == h.id {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(selectedExistingHabit?.name ?? "اختر عادة حالية...")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(selectedExistingHabit == nil ? AppColors.luminousAmber : .primary)
                                    .lineLimit(1)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Spacer(minLength: 4)
                    }

                    if let selectedHabit = selectedExistingHabit {
                        HStack(spacing: 8) {
                            if selectedHabit.isDuration || selectedHabit.isCounted {
                                Text(selectedHabit.isDuration ? "المدة (دقيقة)" : "الكمية (\(selectedHabit.unit.isEmpty ? "مرة" : selectedHabit.unit))")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)

                                TextField("1", text: $sessionValueText)
                                    #if os(iOS)
                                    .keyboardType(.numberPad)
                                    #endif
                                    .font(.subheadline.weight(.bold).monospacedDigit())
                                    .multilineTextAlignment(.center)
                                    .frame(width: 56)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(surfaceBackground, in: RoundedRectangle(cornerRadius: 7))

                                Spacer(minLength: 4)

                                previewChip(title: "تسجيل جلسة", icon: "checkmark.circle", tint: AppColors.emerald)
                            } else {
                                previewChip(title: "إتمام جلسة اليوم", icon: "checkmark.circle", tint: AppColors.emerald)
                                Spacer(minLength: 4)
                            }
                        }
                    } else {
                        Label("لم يتم تحديد عادة مطابقة تلقائياً — اختر العادة أو بدّل إلى «عادة جديدة».", systemImage: "hand.tap")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(AppColors.luminousAmber)
                    }
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Button {
                            habitWeekdaysOnly.toggle()
                        } label: {
                            previewChip(
                                title: habitWeekdaysOnly ? "أيام العمل" : "كل يوم",
                                icon: "calendar.badge.clock",
                                tint: activeTint
                            )
                        }
                        .buttonStyle(.plain)

                        if let target = parseResult?.habitTarget, target > 0 {
                            let unit = parseResult?.habitUnit.isEmpty == false ? (parseResult?.habitUnit ?? "") : "مرة"
                            previewChip(title: "\(target) \(unit)", icon: "number.circle.fill", tint: activeTint)
                        }
                        if let cue = parseResult?.habitCue {
                            previewChip(title: cue, icon: "link", tint: activeTint)
                        }
                    }
                }
            }

        case .finance:
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    ForEach([(0, "مصروف"), (1, "دخل"), (2, "تحويل")], id: \.0) { mode, label in
                        Button {
                            financeMode = mode
                        } label: {
                            Text(label)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(financeMode == mode ? .white : .primary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(financeMode == mode ? activeTint : surfaceBackground, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer(minLength: 4)

                    Button {
                        dayOffset = dayOffset == 0 ? -1 : (dayOffset == -1 ? 1 : 0)
                    } label: {
                        let dateText = dayOffset == 0 ? "اليوم" : (dayOffset == -1 ? "أمس" : "غداً")
                        previewChip(title: dateText, icon: "calendar", tint: activeTint)
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 8) {
                    Text("المبلغ")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    TextField("أدخل المبلغ", text: $amountText)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(surfaceBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .accessibilityIdentifier("quickAdd.amountField")
                }

                if parsedAmountValue == nil {
                    Label("أدخل مبلغاً أكبر من 0 للحفظ الفوري.", systemImage: "exclamationmark.circle.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColors.luminousAmber)
                }
            }

        case .sleep:
            VStack(alignment: .leading, spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        if let bH = parseResult?.sleepBedHour, let wH = parseResult?.sleepWakeHour {
                            let bM = parseResult?.sleepBedMinute ?? 0
                            let wM = parseResult?.sleepWakeMinute ?? 0
                            previewChip(
                                title: String(format: "%02d:%02d → %02d:%02d", bH, bM, wH, wM),
                                icon: "bed.double.fill",
                                tint: activeTint
                            )
                        }

                        Button {
                            sleepHours = sleepHours >= 13 ? 4 : sleepHours + 1
                        } label: {
                            previewChip(title: "\(sleepHours) ساعات", icon: "clock.fill", tint: activeTint)
                        }
                        .buttonStyle(.plain)

                        Button {
                            sleepQuality = sleepQuality >= 5 ? 2 : sleepQuality + 1
                        } label: {
                            previewChip(title: "جودة \(sleepQuality)/5", icon: "star.fill", tint: AppColors.luminousAmber)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if parseResult?.sleepTimeIsAmbiguous == true && !isKeyboardVisible {
                    Label("تأكد من وقت النوم/الاستيقاظ (ص/م) أو راجعها في المحرر الكامل.", systemImage: "questionmark.circle.fill")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(AppColors.luminousAmber)
                }
            }

        case .goal:
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach([0, 1, 2, 3, 6, 12], id: \.self) { m in
                        let title = m == 0 ? "بلا موعد" : (m == 1 ? "شهر" : (m == 2 ? "شهرين" : (m == 12 ? "سنة" : "\(m) أشهر")))
                        Button {
                            goalMonths = m
                        } label: {
                            Text(title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(goalMonths == m ? .white : .primary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(goalMonths == m ? activeTint : surfaceBackground, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        case .intention:
            VStack(alignment: .leading, spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(IntentionCategory.allCases) { cat in
                            Button {
                                intentionCategory = cat
                            } label: {
                                Label(cat.title(), systemImage: cat.systemImage)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(intentionCategory == cat ? .white : .primary)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(intentionCategory == cat ? activeTint : surfaceBackground, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Text("فكرة أو نية غير ملزمة — تُحفظ في صندوق النوايا دون موعد أو التزام.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        case .knowledge:
            HStack(spacing: 6) {
                previewChip(title: "ملاحظة / معرفة", icon: "quote.bubble.fill", tint: activeTint)
                previewChip(title: "تحفظ في مكتبتي", icon: "books.vertical.fill", tint: AppColors.secondaryText)
            }
        }
    }

    private var selectedExistingHabit: QuickCaptureHabitInfo? {
        guard let id = matchedHabitID else { return nil }
        return existingHabits.first { $0.id == id }
    }

    private var multiItemsPreview: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("تم اكتشاف \(multiItems.count) عناصر", systemImage: "square.stack.3d.up.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(activeTint)
                Spacer()
                Text("المحدد: \(selectedMultiCount)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            ForEach($multiItems) { $item in
                HStack(spacing: 8) {
                    Button {
                        item.isSelected.toggle()
                    } label: {
                        Image(systemName: item.isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.body)
                            .foregroundStyle(item.isSelected ? AppColors.emerald : .secondary)
                    }
                    .buttonStyle(.plain)

                    Button {
                        let all = QuickComposerChoice.allCases
                        if let idx = all.firstIndex(of: item.type) {
                            item.type = all[(idx + 1) % all.count]
                        }
                    } label: {
                        Image(systemName: item.type.systemImage)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(item.type.tint)
                            .frame(width: 24, height: 24)
                            .background(item.type.tint.opacity(0.14), in: Circle())
                    }
                    .buttonStyle(.plain)

                    TextField("العنوان", text: $item.title)
                        .font(.subheadline.weight(.medium))

                    if item.type == .finance {
                        TextField("المبلغ", text: $item.amountText)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            .font(.caption.weight(.bold).monospacedDigit())
                            .frame(width: 64)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(surfaceBackground, in: RoundedRectangle(cornerRadius: 7))
                    }

                    Button {
                        multiItems.removeAll { $0.id == item.id }
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption2)
                            .foregroundStyle(AppColors.emberCoral)
                            .frame(width: 26, height: 26)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 4)
            }
        }
        .padding(11)
        .background(surfaceSecondaryFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityIdentifier("quickAdd.multiItemsCard")
    }

    private func previewChip(title: String, icon: String, tint: Color) -> some View {
        Label(title, systemImage: icon)
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(tint.opacity(0.12), in: Capsule())
            .lineLimit(1)
    }

    // MARK: - E. Banners & Footer Action Bar

    private func duplicateBanner(message: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(AppColors.luminousAmber)
                Text(message)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
            }

            HStack(spacing: 8) {
                if activeType == .habit, let match = findBestHabitMatch() {
                    Button("تسجيل جلسة لها") {
                        isLoggingExistingHabit = true
                        matchedHabitID = match.habitID
                        allowDuplicateOverride = true
                    }
                    .font(.caption2.weight(.bold))
                    .buttonStyle(.borderedProminent)
                    .tint(AppColors.brightTeal)
                } else if let onReviewSection {
                    Button("مراجعة القسم") {
                        dismissComposer(clearDraft: false)
                        onReviewSection(targetSectionForActiveType)
                    }
                    .font(.caption2.weight(.bold))
                    .buttonStyle(.bordered)
                }

                Button("حفظ على أي حال") {
                    allowDuplicateOverride = true
                    submitInstant()
                }
                .font(.caption2.weight(.bold))
                .buttonStyle(.borderedProminent)
                .tint(AppColors.luminousAmber)

                Button("إلغاء") {
                    dismissComposer(clearDraft: true)
                }
                .font(.caption2.weight(.semibold))
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColors.luminousAmber.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityIdentifier("quickAdd.duplicateBanner")
    }

    private func errorBanner(message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "xmark.octagon.fill")
                .font(.caption)
                .foregroundStyle(AppColors.emberCoral)
            Text(message)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
            Spacer()
            Button("إعادة المحاولة") {
                submitInstant()
            }
            .font(.caption2.weight(.bold))
            .buttonStyle(.borderedProminent)
            .tint(AppColors.emberCoral)
        }
        .padding(10)
        .background(AppColors.emberCoral.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityIdentifier("quickAdd.errorBanner")
    }

    private var footerActionBar: some View {
        HStack(spacing: 10) {
            Button {
                openFullEditorPreservingDraft()
            } label: {
                Label("المحرر الكامل", systemImage: "arrow.up.right.square")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 40)
                    .background(surfaceSecondaryFill, in: Capsule())
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("quickAdd.fullEditorButton")
            #if os(macOS)
            .keyboardShortcut("e", modifiers: .command)
            #endif

            Spacer(minLength: 4)

            Button {
                submitInstant()
            } label: {
                HStack(spacing: 6) {
                    if isSaving {
                        ProgressView()
                            .controlSize(.small)
                            .tint(.white)
                    } else {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.subheadline.weight(.bold))
                    }
                    Text(saveButtonTitle)
                        .font(.subheadline.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .frame(minHeight: 40)
                .background(canSave ? activeTint : Color.secondary.opacity(0.32), in: Capsule())
                .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(.plain)
            .disabled(!canSave)
            .accessibilityIdentifier("quickAdd.saveButton")
            #if os(macOS)
            .keyboardShortcut(.return, modifiers: .command)
            #endif
        }
    }

    private var saveButtonTitle: String {
        if isMultiMode {
            return "حفظ \(selectedMultiCount) عناصر"
        }
        switch activeType {
        case .task:
            return "حفظ المهمة"
        case .habit:
            return isLoggingExistingHabit ? "تسجيل الجلسة" : "إنشاء العادة"
        case .finance:
            return "حفظ المعاملة"
        case .sleep:
            return "حفظ النوم"
        case .goal:
            return "إنشاء الهدف"
        case .intention:
            return "حفظ في النوايا"
        case .knowledge:
            return "حفظ المعرفة"
        }
    }

    private var targetSectionForActiveType: AppSection {
        switch activeType {
        case .task: .tasks
        case .habit: .habits
        case .finance: .finance
        case .sleep: .sleep
        case .goal: .goals
        case .intention: .planner
        case .knowledge: .library
        }
    }

    // MARK: - Logic & Smart Detection

    private func restoreDraftIfAny() {
        if !QuickCaptureDraftStore.text.isEmpty {
            rawInput = QuickCaptureDraftStore.text
            notes = QuickCaptureDraftStore.notes
            if let locked = QuickCaptureDraftStore.lockedType {
                selectedType = locked
                isTypeLockedByUser = true
            }
            applySmartDetection(for: rawInput)
        } else if defaultTypeRaw != "auto", let defaultChoice = QuickComposerChoice(rawValue: defaultTypeRaw) {
            selectedType = defaultChoice
        }
    }

    private func applySmartDetection(for raw: String) {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty {
            parseResult = nil
            multiItems = []
            if !isTypeLockedByUser {
                selectedType = defaultTypeRaw == "auto" ? nil : QuickComposerChoice(rawValue: defaultTypeRaw)
            }
            editableTitle = ""
            hasEditedTitleManually = false
            amountText = ""
            isLoggingExistingHabit = false
            matchedHabitID = nil
            return
        }

        let forced: CaptureKind? = isTypeLockedByUser ? selectedType?.captureKind : nil
        guard let result = CaptureParser.parse(clean, defaultKind: defaultFallbackChoice.captureKind, forcedKind: forced) else {
            return
        }
        parseResult = result

        if result.multiItems.count >= 2 {
            multiItems = result.multiItems.map { item in
                EditableMultiCaptureItem(
                    type: QuickComposerChoice(captureKind: item.kind),
                    title: item.cleanTitle.isEmpty ? item.rawText : item.cleanTitle,
                    rawText: item.rawText,
                    amountText: item.amount.map { $0.rounded() == $0 ? String(Int($0)) : String($0) } ?? "",
                    isIncome: item.isIncome,
                    isTransfer: item.isTransfer,
                    dayOffset: item.dayOffset ?? 0,
                    weekday: item.weekday,
                    timeMinutes: item.timeMinutes,
                    priorityRaw: item.priorityRaw,
                    estimatedMinutes: item.estimatedMinutes,
                    habitKindRaw: item.habitKindRaw,
                    habitTarget: item.habitTarget,
                    habitUnit: item.habitUnit,
                    habitCue: item.habitCue,
                    habitWeekdays: item.habitWeekdays,
                    sleepDurationMinutes: item.sleepDurationMinutes,
                    sleepBedHour: item.sleepBedHour,
                    sleepBedMinute: item.sleepBedMinute,
                    sleepWakeHour: item.sleepWakeHour,
                    sleepWakeMinute: item.sleepWakeMinute,
                    goalDeadlineKindRaw: item.goalDeadlineKindRaw,
                    goalMonths: item.goalMonths ?? 1
                )
            }
            return
        }

        multiItems = []
        if !isTypeLockedByUser {
            selectedType = QuickComposerChoice(captureKind: result.kind)
        }

        if !hasEditedTitleManually {
            editableTitle = result.cleanTitle.isEmpty ? clean : result.cleanTitle
        }

        if let offset = result.dayOffset { dayOffset = offset }
        if let prio = result.priorityRaw { priorityRaw = prio }

        financeMode = result.isTransfer ? 2 : (result.isIncome ? 1 : 0)
        if let amt = result.amount, amt > 0 {
            amountText = amt.rounded() == amt ? String(Int(amt)) : String(amt)
        } else if activeType == .finance && amountText.isEmpty {
            amountText = ""
        }

        if let mins = result.sleepDurationMinutes {
            sleepHours = max(1, min(14, Int((Double(mins) / 60.0).rounded())))
        }
        if let gMonths = result.goalMonths {
            goalMonths = gMonths
        }

        // مطابقة العادة الحالية تلقائياً فقط عند وجود تطابق واثق؛ وإلا نُبقي الخيار على إنشاء عادة جديدة دون تخمين خاطئ
        if activeType == .habit, let match = findBestHabitMatch(from: result) {
            matchedHabitID = match.habitID
            isLoggingExistingHabit = true
            if let t = result.habitTarget, t > 0 {
                sessionValueText = String(t)
            } else if sessionValueText.isEmpty {
                sessionValueText = "1"
            }
        } else if activeType == .habit && !isLoggingExistingHabit {
            matchedHabitID = nil
        }
    }

    private func findBestHabitMatch(from result: CaptureParseResult? = nil) -> HabitMatchCandidate? {
        let r = result ?? parseResult
        let clean = r?.cleanTitle ?? effectiveTitle
        let tuples = existingHabits.map { ($0.id, $0.name, $0.unit, $0.isDuration, $0.isCounted) }
        return CaptureParser.matchExistingHabit(for: trimmedInput, cleanTitle: clean, habits: tuples)
    }

    private func submitInstant() {
        guard canSave else { return }
        if duplicateWarningText != nil && !allowDuplicateOverride {
            return
        }

        focused = false
        isSaving = true
        saveErrorMessage = nil

        let payload: QuickComposerPayload
        if isMultiMode {
            let chosen = multiItems.filter(\.isSelected).map { item in
                let amt = Double(FinanceQuickEntryParser.convertArabicIndicDigits(item.amountText))
                return QuickComposerPayload(
                    saveAttemptID: saveAttemptID,
                    type: item.type,
                    title: item.title.trimmingCharacters(in: .whitespacesAndNewlines),
                    rawText: item.rawText,
                    notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
                    dayOffset: item.dayOffset,
                    weekday: item.weekday,
                    timeMinutes: item.timeMinutes,
                    priorityRaw: item.priorityRaw,
                    estimatedMinutes: item.estimatedMinutes,
                    isIncome: item.isIncome,
                    isTransfer: item.isTransfer,
                    amount: amt,
                    habitWeekdaysOnly: habitWeekdaysOnly,
                    habitKindRaw: item.habitKindRaw,
                    habitTarget: item.habitTarget,
                    habitUnit: item.habitUnit,
                    habitCue: item.habitCue,
                    habitWeekdays: item.habitWeekdays,
                    sleepHours: sleepHours,
                    sleepQuality: sleepQuality,
                    sleepDurationMinutes: item.sleepDurationMinutes,
                    sleepBedHour: item.sleepBedHour,
                    sleepBedMinute: item.sleepBedMinute,
                    sleepWakeHour: item.sleepWakeHour,
                    sleepWakeMinute: item.sleepWakeMinute,
                    goalMonths: item.goalMonths,
                    goalDeadlineKindRaw: item.goalDeadlineKindRaw
                )
            }
            var wrapper = chosen[0]
            wrapper.multiItems = chosen
            payload = wrapper
        } else {
            let habitAction: QuickHabitCaptureAction = {
                if activeType == .habit, isLoggingExistingHabit,
                   let hID = matchedHabitID,
                   let habitInfo = existingHabits.first(where: { $0.id == hID }) {
                    let parsedNum = Int(FinanceQuickEntryParser.convertArabicIndicDigits(sessionValueText))
                    let durationMins = habitInfo.isDuration ? max(1, parsedNum ?? parseResult?.habitTarget ?? 15) : nil
                    let qty = habitInfo.isCounted && !habitInfo.isDuration ? max(1, parsedNum ?? parseResult?.habitTarget ?? 1) : nil
                    return .logSession(
                        habitID: habitInfo.id,
                        habitName: habitInfo.name,
                        durationMinutes: durationMins,
                        quantity: qty,
                        unit: habitInfo.unit
                    )
                }
                return .createNew
            }()

            payload = QuickComposerPayload(
                saveAttemptID: saveAttemptID,
                type: activeType,
                title: effectiveTitle,
                rawText: trimmedInput,
                notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
                dayOffset: dayOffset,
                weekday: parseResult?.weekday,
                timeMinutes: parseResult?.timeMinutes,
                priorityRaw: priorityRaw > 0 ? priorityRaw : parseResult?.priorityRaw,
                estimatedMinutes: parseResult?.estimatedMinutes,
                isIncome: financeMode == 1,
                isTransfer: financeMode == 2,
                amount: parsedAmountValue,
                habitAction: habitAction,
                habitWeekdaysOnly: habitWeekdaysOnly,
                habitKindRaw: parseResult?.habitKindRaw,
                habitTarget: parseResult?.habitTarget,
                habitUnit: parseResult?.habitUnit ?? "",
                habitCue: parseResult?.habitCue,
                habitWeekdays: parseResult?.habitWeekdays,
                sleepHours: sleepHours,
                sleepQuality: sleepQuality,
                sleepDurationMinutes: parseResult?.sleepDurationMinutes,
                sleepBedHour: parseResult?.sleepBedHour,
                sleepBedMinute: parseResult?.sleepBedMinute,
                sleepWakeHour: parseResult?.sleepWakeHour,
                sleepWakeMinute: parseResult?.sleepWakeMinute,
                goalMonths: goalMonths,
                goalDeadlineKindRaw: parseResult?.goalDeadlineKindRaw,
                intentionCategory: intentionCategory
            )
        }

        Task { @MainActor in
            let result = await onSaveInstant(payload)
            isSaving = false
            switch result {
            case .saved:
                QuickCaptureDraftStore.clear()
                if closeAfterSave {
                    onDismiss()
                } else {
                    rawInput = ""
                    editableTitle = ""
                    hasEditedTitleManually = false
                    amountText = ""
                    notes = ""
                    parseResult = nil
                    multiItems = []
                    allowDuplicateOverride = false
                    saveAttemptID = UUID()
                    if autoFocus { focused = true }
                }
            case .failed(let message):
                saveErrorMessage = message
            }
        }
    }

    private func openFullEditorPreservingDraft() {
        focused = false
        QuickCaptureDraftStore.save(text: rawInput, notes: notes, lockedType: isTypeLockedByUser ? selectedType : nil)
        onOpenFullEditor(activeType.target, trimmedInput)
    }

    private func dismissComposer(clearDraft: Bool) {
        focused = false
        if clearDraft {
            QuickCaptureDraftStore.clear()
        } else {
            QuickCaptureDraftStore.save(text: rawInput, notes: notes, lockedType: isTypeLockedByUser ? selectedType : nil)
        }
        onDismiss()
    }

    private func triggerLightHaptic() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }
}
