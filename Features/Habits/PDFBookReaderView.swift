import SwiftUI
import SwiftData
import PDFKit
public import Combine

/// قارئ كتب PDF مدمج داخل التطبيق (للقرآن والكتب) مع حفظ آخر صفحة، وضع الكتاب الأفقي بصفحتين، واعتماد التقليب لتجنب الحساب الخاطئ.
struct PDFBookReaderView: View {
    let habit: Habit

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var currentPageIndex: Int
    @State private var confirmedPageIndex: Int
    @State private var totalPagesCount: Int = 1
    @State private var startPageIndex: Int
    @State private var isNightReading = false
    @State private var isTimerRunning: Bool
    @State private var elapsedSeconds: Int = 0
    @State private var pdfDocument: PDFDocument?
    @State private var requestedGoToPageIndex: Int? = nil

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    init(habit: Habit) {
        self.habit = habit
        let profile = HabitSmartPersistence.profile(for: habit.id)
        let savedFromPage = max(profile.bookConfig.currentPage - 1, 0)
        let savedIndex = max(profile.bookConfig.lastPDFPageIndex, savedFromPage)
        _currentPageIndex = State(initialValue: savedIndex)
        _confirmedPageIndex = State(initialValue: savedIndex)
        _startPageIndex = State(initialValue: savedIndex)
        _isTimerRunning = State(initialValue: profile.bookConfig.useFocusTimer)
    }

    private var elapsedFormatted: String {
        let m = elapsedSeconds / 60
        let s = elapsedSeconds % 60
        return String(format: "%02d:%02d", m, s)
    }

    private var pagesReadInSession: Int {
        max(confirmedPageIndex - startPageIndex, 0)
    }

    private var hasUnconfirmedFlip: Bool {
        currentPageIndex != confirmedPageIndex
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let isLandscape = geo.size.width > geo.size.height

                ZStack(alignment: .bottom) {
                    if let pdfDocument {
                        PlatformPDFView(
                            document: pdfDocument,
                            currentPageIndex: $currentPageIndex,
                            totalPagesCount: $totalPagesCount,
                            requestedGoToPageIndex: $requestedGoToPageIndex,
                            isNightReading: isNightReading,
                            isLandscapeBookMode: isLandscape
                        )
                        .ignoresSafeArea(edges: .bottom)
                    } else {
                        ContentUnavailableView(
                            "تعذّر فتح ملف الكتاب",
                            systemImage: "doc.richtext",
                            description: Text("تأكد من إرفاق ملف PDF من إعدادات العادة.")
                        )
                    }

                    floatingReaderHUD
                        .padding(.horizontal, AppSpacing.md)
                        .padding(.bottom, AppSpacing.md)
                }
            }
            .appIslandInformationalHeader(habit.name, onClose: { dismiss() }) {
                nightModeButton
            }
            #if os(macOS)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إغلاق") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    nightModeButton
                }
            }
            #endif
            .onAppear(perform: loadDocument)
            .onReceive(timer) { _ in
                if isTimerRunning {
                    elapsedSeconds += 1
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 700, minHeight: 760)
        #endif
    }

    private var nightModeButton: some View {
        Button {
            withAnimation(.snappy) { isNightReading.toggle() }
        } label: {
            Image(systemName: isNightReading ? "sun.max.fill" : "moon.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(isNightReading ? AppColors.luminousAmber : Color.primary)
                .frame(width: 44, height: 44)
                .modifier(AppGlassSurface(shape: Circle()))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("وضع القراءة الليلي")
    }

    private var floatingReaderHUD: some View {
        VStack(spacing: 8) {
            if hasUnconfirmedFlip {
                HStack(spacing: 8) {
                    Text("انتقلت إلى ص \(currentPageIndex + 1) — اضغط اعتماد لتسجيلها")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(AppColors.luminousAmber)
                        .lineLimit(1)
                    Spacer()
                    Button("اعتماد ص \(currentPageIndex + 1)") {
                        withAnimation(.snappy) {
                            confirmedPageIndex = currentPageIndex
                            saveBookmarkOnly(at: confirmedPageIndex)
                        }
                    }
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(AppColors.accent, in: Capsule())
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay { Capsule().strokeBorder(AppColors.luminousAmber.opacity(0.45), lineWidth: 1) }
            }

            HStack(spacing: AppSpacing.sm) {
                HStack(spacing: 4) {
                    Button {
                        stepPage(by: -1)
                    } label: {
                        Image(systemName: "chevron.forward")
                            .font(.caption.weight(.bold))
                            .frame(width: 28, height: 28)
                            .background(Color.primary.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(currentPageIndex <= 0)

                    VStack(alignment: .leading, spacing: 1) {
                        Text("ص \(currentPageIndex + 1) / \(max(totalPagesCount, 1))")
                            .font(.caption.weight(.bold).monospacedDigit())
                        Text("المعتمد: \(pagesReadInSession) ص")
                            .font(.caption2)
                            .foregroundStyle(AppColors.secondaryText)
                    }

                    Button {
                        stepPage(by: 1)
                    } label: {
                        Image(systemName: "chevron.backward")
                            .font(.caption.weight(.bold))
                            .frame(width: 28, height: 28)
                            .background(Color.primary.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(currentPageIndex >= totalPagesCount - 1)
                }

                Spacer()

                Button {
                    isTimerRunning.toggle()
                } label: {
                    Label(elapsedFormatted, systemImage: isTimerRunning ? "pause.fill" : "play.fill")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(AppColors.accent.opacity(0.14), in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    finishAndSaveProgress()
                } label: {
                    Label("حفظ الإنجاز", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(AppColors.emerald, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay {
                Capsule().strokeBorder(AppColors.cardStroke, lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
        }
    }

    private func stepPage(by delta: Int) {
        let next = min(max(currentPageIndex + delta, 0), max(totalPagesCount - 1, 0))
        requestedGoToPageIndex = next
        currentPageIndex = next
        confirmedPageIndex = next
        saveBookmarkOnly(at: next)
    }

    private func loadDocument() {
        let profile = HabitSmartPersistence.profile(for: habit.id)
        guard let fileName = profile.bookConfig.pdfFileName else { return }
        let url = PDFBookStorage.fileURL(for: fileName)
        if let doc = PDFDocument(url: url) {
            pdfDocument = doc
            totalPagesCount = max(doc.pageCount, 1)
            let clamped = min(max(startPageIndex, 0), max(doc.pageCount - 1, 0))
            startPageIndex = clamped
            currentPageIndex = clamped
            confirmedPageIndex = clamped
            requestedGoToPageIndex = clamped
            if profile.bookConfig.totalPages == nil {
                HabitSmartPersistence.updateProfile(for: habit.id) { p in
                    p.bookConfig.totalPages = doc.pageCount
                }
            }
        }
    }

    private func saveBookmarkOnly(at pageIndex: Int) {
        HabitSmartPersistence.updateProfile(for: habit.id) { profile in
            profile.bookConfig.lastPDFPageIndex = pageIndex
            profile.bookConfig.currentPage = pageIndex + 1
        }
    }

    private func finishAndSaveProgress() {
        let finalIndex = currentPageIndex
        confirmedPageIndex = finalIndex
        let pagesDelta = max(finalIndex - startPageIndex, 0)
        let today = DayKey.today(calendar: .gregorian())

        HabitSmartPersistence.updateProfile(for: habit.id) { profile in
            profile.bookConfig.lastPDFPageIndex = finalIndex
            profile.bookConfig.currentPage = finalIndex + 1
            if totalPagesCount > 1 {
                profile.bookConfig.totalPages = totalPagesCount
            }
        }

        _ = ActivityProgressEngine.recordReadingSession(
            bookID: nil,
            habit: habit,
            pagesRead: pagesDelta,
            fromPage: startPageIndex + 1,
            toPage: finalIndex + 1,
            durationSeconds: elapsedSeconds,
            isDigital: true,
            on: today,
            in: context
        )
        try? context.save()
        WidgetSync.refresh(in: context)
        Task { await HabitReminder.refresh(habit: habit) }
        dismiss()
    }
}

#if os(iOS)
private struct PlatformPDFView: UIViewRepresentable {
    let document: PDFDocument
    @Binding var currentPageIndex: Int
    @Binding var totalPagesCount: Int
    @Binding var requestedGoToPageIndex: Int?
    let isNightReading: Bool
    let isLandscapeBookMode: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displaysRTL = true
        applyDisplayMode(to: view, landscape: isLandscapeBookMode)
        context.coordinator.lastLandscapeMode = isLandscapeBookMode
        view.document = document
        if let page = document.page(at: min(max(currentPageIndex, 0), max(document.pageCount - 1, 0))) {
            view.go(to: page)
        }
        NotificationCenter.default.addObserver(
            context.coordinator,
            selector: #selector(Coordinator.pageChanged(_:)),
            name: .PDFViewPageChanged,
            object: view
        )
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        context.coordinator.parent = self

        if view.document !== document {
            view.document = document
        }

        if context.coordinator.lastLandscapeMode != isLandscapeBookMode {
            context.coordinator.lastLandscapeMode = isLandscapeBookMode
            context.coordinator.isTransitioningMode = true
            let preservedIndex = view.currentPage.flatMap { document.index(for: $0) } ?? currentPageIndex
            let targetLandscape = isLandscapeBookMode
            let coordinator = context.coordinator

            DispatchQueue.main.async {
                applyDisplayMode(to: view, landscape: targetLandscape)
                let clamped = min(max(preservedIndex, 0), max(document.pageCount - 1, 0))
                if let preservedPage = document.page(at: clamped) {
                    view.go(to: preservedPage)
                }
                DispatchQueue.main.async {
                    coordinator.isTransitioningMode = false
                }
            }
        } else if let targetIdx = requestedGoToPageIndex {
            let clamped = min(max(targetIdx, 0), max(document.pageCount - 1, 0))
            let currentIdx = view.currentPage.map { document.index(for: $0) }
            if currentIdx != clamped, let page = document.page(at: clamped), view.window != nil {
                view.go(to: page)
            }
            DispatchQueue.main.async {
                self.requestedGoToPageIndex = nil
            }
        }

        view.backgroundColor = isNightReading ? .black : .systemGroupedBackground
        view.overrideUserInterfaceStyle = isNightReading ? .dark : .unspecified
    }

    private func applyDisplayMode(to view: PDFView, landscape: Bool) {
        view.autoScales = true
        view.displaysRTL = true
        if landscape {
            view.displayMode = .twoUp
            view.displayDirection = .horizontal
            view.displaysAsBook = true
        } else {
            view.displayMode = .singlePageContinuous
            view.displayDirection = .vertical
            view.displaysAsBook = false
        }
    }

    final class Coordinator: NSObject {
        var parent: PlatformPDFView
        var lastLandscapeMode: Bool = false
        var isTransitioningMode: Bool = false

        init(_ parent: PlatformPDFView) { self.parent = parent }

        deinit {
            NotificationCenter.default.removeObserver(self)
        }

        @objc func pageChanged(_ notification: Notification) {
            guard !isTransitioningMode,
                  let view = notification.object as? PDFView,
                  let page = view.currentPage,
                  let doc = view.document else { return }
            let idx = doc.index(for: page)
            let count = max(doc.pageCount, 1)
            DispatchQueue.main.async {
                if self.parent.currentPageIndex != idx {
                    self.parent.currentPageIndex = idx
                }
                if self.parent.totalPagesCount != count {
                    self.parent.totalPagesCount = count
                }
            }
        }
    }
}
#elseif os(macOS)
private struct PlatformPDFView: NSViewRepresentable {
    let document: PDFDocument
    @Binding var currentPageIndex: Int
    @Binding var totalPagesCount: Int
    @Binding var requestedGoToPageIndex: Int?
    let isNightReading: Bool
    let isLandscapeBookMode: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> PDFView { makeNSView(context: context) }

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displaysRTL = true
        view.displayMode = isLandscapeBookMode ? .twoUp : .singlePageContinuous
        view.displaysAsBook = isLandscapeBookMode
        view.document = document
        if let page = document.page(at: min(currentPageIndex, max(document.pageCount - 1, 0))) {
            view.go(to: page)
        }
        NotificationCenter.default.addObserver(
            context.coordinator,
            selector: #selector(Coordinator.pageChanged(_:)),
            name: .PDFViewPageChanged,
            object: view
        )
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {
        if view.document !== document {
            view.document = document
        }
        view.displayMode = isLandscapeBookMode ? .twoUp : .singlePageContinuous
        view.displaysAsBook = isLandscapeBookMode
        if let targetIdx = requestedGoToPageIndex,
           let page = document.page(at: min(max(targetIdx, 0), max(document.pageCount - 1, 0))) {
            view.go(to: page)
            DispatchQueue.main.async {
                self.requestedGoToPageIndex = nil
            }
        }
        view.backgroundColor = isNightReading ? .black : .windowBackgroundColor
    }

    final class Coordinator: NSObject {
        var parent: PlatformPDFView
        init(_ parent: PlatformPDFView) { self.parent = parent }

        @objc func pageChanged(_ notification: Notification) {
            guard let view = notification.object as? PDFView,
                  let page = view.currentPage,
                  let doc = view.document else { return }
            let idx = doc.index(for: page)
            DispatchQueue.main.async {
                self.parent.currentPageIndex = idx
                self.parent.totalPagesCount = max(doc.pageCount, 1)
            }
        }
    }
}
#endif
