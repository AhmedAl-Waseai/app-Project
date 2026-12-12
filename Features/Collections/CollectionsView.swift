import SwiftUI
import SwiftData

/// شاشة المجموعات وتنظيم الأصول والموارد الشخصية (المرحلة 9).
struct CollectionsView: View {
    var showsCloseButton: Bool = false

    @Environment(\.dismiss) private var dismiss
    @Environment(AppTheme.self) private var theme

    @Query(sort: \Goal.createdAt) private var goals: [Goal]

    @State private var collections: [PersonalCollection] = CollectionsStore.loadAll()
    @State private var searchText = ""
    @State private var showsNewCollectionSheet = false
    @State private var activeCollection: PersonalCollection?
    @AppStorage(AppSettingsKeys.macCollectionsInspectorVisible) private var showsInspector = true
    @State private var selectedCollectionID: UUID?

    private var filtered: [PersonalCollection] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return collections }
        return collections.filter { col in
            col.title.localizedStandardContains(q)
                || col.items.contains { $0.title.localizedStandardContains(q) || $0.detail.localizedStandardContains(q) }
        }
    }

    var body: some View {
        if showsCloseButton {
            NavigationStack {
                mainContent
            }
        } else {
            mainContent
        }
    }

    private var selectedCollection: PersonalCollection? {
        filtered.first { $0.id == selectedCollectionID }
            ?? collections.first { $0.id == selectedCollectionID }
            ?? filtered.first
    }

    private var mainContent: some View {
            Group {
                #if os(macOS)
                GeometryReader { geo in
                    macOSWorkspace(sizeClass: MacWorkspaceSizeClass(width: geo.size.width))
                }
                #else
                ScrollView {
                    VStack(alignment: .leading, spacing: AppSpacing.md) {
                        if filtered.isEmpty {
                            EmptyStateView(
                                title: collections.isEmpty ? "لا توجد مجموعات بعد" : "لا نتائج مطابقة",
                                systemImage: "folder.badge.plus",
                                description: "نظّم روابطك وأفكارك وقوالبك وملفاتك في مجموعات مرتبطة بأهدافك.",
                                actionTitle: "مجموعة جديدة",
                                action: { showsNewCollectionSheet = true }
                            )
                        } else {
                            LazyVStack(spacing: AppSpacing.sm) {
                                ForEach(filtered) { col in
                                    collectionCard(col)
                                }
                            }
                        }
                    }
                    .appScreenContent(maxWidth: 780)
                }
                #endif
            }
            .appScreenBackground()
            .appNativeNavigation("المجموعات والأصول", displayMode: .inline)
            .searchable(text: $searchText, prompt: "ابحث في المجموعات والأصول")
            .toolbar {
                if showsCloseButton {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("إغلاق") { dismiss() }
                    }
                }
                #if os(macOS)
                if selectedCollection != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            withAnimation(.snappy) { showsInspector.toggle() }
                        } label: {
                            Label("التفاصيل", systemImage: "sidebar.right")
                        }
                    }
                }
                #endif
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showsNewCollectionSheet = true
                    } label: {
                        Label("مجموعة جديدة", systemImage: "plus")
                    }
                }
            }
            #if os(macOS)
            .onReceive(NotificationCenter.default.publisher(for: .macToggleInspector)) { _ in
                withAnimation(.snappy) { showsInspector.toggle() }
            }
            #endif
            .sheet(isPresented: $showsNewCollectionSheet, onDismiss: reload) {
                NewCollectionSheet(goals: goals) { reload() }
                    .appSheetPresentation()
            }
            .sheet(item: $activeCollection, onDismiss: reload) { col in
                CollectionDetailSheet(collection: col) { reload() }
                    .appSheetPresentation()
            }
            .onAppear(perform: reload)
    }

    private func collectionCard(_ col: PersonalCollection) -> some View {
        let linkedGoal = col.linkedGoalID.flatMap { id in goals.first(where: { $0.id == id }) }
        return CollectionCardRow(
            collection: col,
            linkedGoalTitle: linkedGoal?.title,
            accentColor: theme.colorIdentity.accent,
            isSelected: selectedCollection?.id == col.id,
            onTap: {
                #if os(macOS)
                selectedCollectionID = col.id
                #else
                activeCollection = col
                #endif
            },
            onDelete: {
                CollectionsStore.delete(id: col.id)
                reload()
            }
        )
    }

    #if os(macOS)
    private func macOSWorkspace(sizeClass: MacWorkspaceSizeClass) -> some View {
        let showSideInspector = showsInspector && sizeClass != .compact && selectedCollection != nil
        let inspectorWidth: CGFloat = sizeClass == .expanded ? 345 : 300

        return HStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    if filtered.isEmpty {
                        EmptyStateView(
                            title: collections.isEmpty ? "لا توجد مجموعات بعد" : "لا نتائج مطابقة",
                            systemImage: "folder.badge.plus",
                            description: "نظّم روابطك وأفكارك وقوالبك وملفاتك في مجموعات مرتبطة بأهدافك.",
                            actionTitle: "مجموعة جديدة",
                            action: { showsNewCollectionSheet = true }
                        )
                    } else {
                        LazyVStack(spacing: AppSpacing.sm) {
                            ForEach(filtered) { col in
                                collectionCard(col)
                            }
                        }
                    }
                }
                .appScreenContent(maxWidth: 860)
            }
            .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)

            if showSideInspector, let col = selectedCollection {
                Divider()
                collectionInspector(col)
                    .frame(width: inspectorWidth)
                    .frame(maxHeight: .infinity)
            }
        }
    }

    private func collectionInspector(_ col: PersonalCollection) -> some View {
        let linkedGoal = col.linkedGoalID.flatMap { id in goals.first(where: { $0.id == id }) }
        return MacInspectorShell(
            title: "تفاصيل المجموعة",
            subtitle: col.kind.title,
            systemImage: col.kind.systemImage,
            onClose: { withAnimation(.snappy) { showsInspector = false } }
        ) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                Text(col.title)
                    .font(AppTypography.sectionTitle)

                VStack(alignment: .leading, spacing: 6) {
                    LabeledContent("النوع", value: col.kind.title)
                    LabeledContent("عدد العناصر", value: "\(col.items.count)")
                    if let linkedGoal {
                        LabeledContent("الهدف المرتبط", value: linkedGoal.title)
                    }
                }
                .font(.caption)
                .appCard(padding: 12)

                if col.items.isEmpty {
                    Text("لا توجد عناصر مضافة بعد.")
                        .font(.caption)
                        .foregroundStyle(AppColors.secondaryText)
                        .appCard(padding: 12)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("أحدث العناصر")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppColors.secondaryText)
                        ForEach(col.items.prefix(6)) { item in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.caption.weight(.semibold))
                                if !item.detail.isEmpty {
                                    Text(item.detail)
                                        .font(.caption2)
                                        .foregroundStyle(AppColors.secondaryText)
                                        .lineLimit(2)
                                }
                                if let url = URL(string: item.urlString), !item.urlString.isEmpty {
                                    Link(item.urlString, destination: url)
                                        .font(.caption2)
                                        .lineLimit(1)
                                }
                            }
                            .padding(.vertical, 4)
                            if item.id != col.items.prefix(6).last?.id {
                                Divider()
                            }
                        }
                    }
                    .appCard(padding: 12)
                }

                Button("إضافة أو إدارة العناصر") { activeCollection = col }
                    .buttonStyle(PrimaryButtonStyle())

                Button("حذف المجموعة", role: .destructive) {
                    CollectionsStore.delete(id: col.id)
                    reload()
                }
                .font(.caption)
                .foregroundStyle(AppColors.danger)
                .buttonStyle(.borderless)
            }
            .padding(AppSpacing.md)
        }
    }
    #endif

    private func reload() {
        collections = CollectionsStore.loadAll()
    }
}

private struct CollectionCardRow: View {
    let collection: PersonalCollection
    let linkedGoalTitle: String?
    let accentColor: Color
    var isSelected: Bool = false
    let onTap: () -> Void
    let onDelete: () -> Void

    var body: some View {
        Button(action: onTap, label: { cardContent })
            .buttonStyle(.plain)
            .contextMenu {
                Button(role: .destructive, action: onDelete, label: {
                    Label("حذف المجموعة", systemImage: "trash")
                })
            }
    }

    private var subtitleText: String {
        var parts = [collection.kind.title, "\(collection.items.count) عناصر"]
        if let linkedGoalTitle, !linkedGoalTitle.isEmpty {
            parts.append(linkedGoalTitle)
        }
        return parts.joined(separator: " · ")
    }

    private var cardContent: some View {
        HStack(spacing: AppSpacing.sm) {
            IconTile(systemImage: collection.kind.systemImage, tint: accentColor, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(collection.title)
                    .font(AppTypography.rowTitle)
                    .foregroundStyle(Color.primary)
                Text(subtitleText)
                    .font(.caption)
                    .foregroundStyle(AppColors.secondaryText)
                    .lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.left")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppColors.secondaryText)
        }
        .appCard(padding: 14, cornerRadius: 18, glowTint: isSelected ? accentColor : nil)
    }
}

private struct NewCollectionSheet: View {
    @Environment(\.dismiss) private var dismiss

    let goals: [Goal]
    let onSave: () -> Void

    @State private var title = ""
    @State private var kind: AssetCollectionKind = .mixed
    @State private var linkedGoalID: UUID?

    var body: some View {
        NavigationStack {
            Form {
                Section("تفاصيل المجموعة") {
                    TextField("اسم المجموعة", text: $title)
                    Picker("النوع", selection: $kind) {
                        ForEach(AssetCollectionKind.allCases) { k in
                            Text(k.title).tag(k)
                        }
                    }
                    if !goals.isEmpty {
                        Picker("هدف مرتبط", selection: $linkedGoalID) {
                            Text("بدون ربط").tag(UUID?.none)
                            ForEach(goals) { g in
                                Text(g.title).tag(UUID?.some(g.id))
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("مجموعة جديدة")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") {
                        let col = PersonalCollection(
                            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                            kind: kind,
                            icon: kind.systemImage,
                            linkedGoalID: linkedGoalID
                        )
                        CollectionsStore.upsert(col)
                        onSave()
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

private struct CollectionDetailSheet: View {
    @Environment(\.dismiss) private var dismiss

    @State var collection: PersonalCollection
    let onSave: () -> Void

    @State private var itemTitle = ""
    @State private var itemDetail = ""
    @State private var itemURL = ""

    var body: some View {
        NavigationStack {
            List {
                Section("إضافة عنصر / أصل") {
                    TextField("العنوان", text: $itemTitle)
                    TextField("وصف أو ملاحظة (اختياري)", text: $itemDetail)
                    TextField("رابط URL (اختياري)", text: $itemURL)
                    Button("إضافة للمجموعة") {
                        let item = CollectionAssetItem(
                            title: itemTitle.trimmingCharacters(in: .whitespacesAndNewlines),
                            detail: itemDetail.trimmingCharacters(in: .whitespacesAndNewlines),
                            urlString: itemURL.trimmingCharacters(in: .whitespacesAndNewlines)
                        )
                        CollectionsStore.addItem(item, to: collection.id)
                        collection.items.insert(item, at: 0)
                        itemTitle = ""
                        itemDetail = ""
                        itemURL = ""
                        onSave()
                    }
                    .disabled(itemTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                Section("العناصر (\(collection.items.count))") {
                    if collection.items.isEmpty {
                        Text("لا توجد عناصر بعد.")
                            .foregroundStyle(AppColors.secondaryText)
                    } else {
                        ForEach(collection.items) { item in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.title)
                                    .font(.subheadline.weight(.semibold))
                                if !item.detail.isEmpty {
                                    Text(item.detail)
                                        .font(.caption)
                                        .foregroundStyle(AppColors.secondaryText)
                                }
                                if let url = URL(string: item.urlString), !item.urlString.isEmpty {
                                    Link(item.urlString, destination: url)
                                        .font(.caption2)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(collection.title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } }
            }
        }
    }
}
