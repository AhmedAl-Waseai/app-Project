#if os(macOS)
import SwiftUI
import Foundation

/// لوحة أوامر macOS (⌘K): بحث فوري، تنقل بالأسهم، وتنفيذ عبر الخدمات الحالية.
struct CommandPaletteView: View {
    @Environment(AppRouter.self) private var router
    @Environment(AppShell.self) private var shell
    @Environment(AppTheme.self) private var theme
    @Environment(\.openWindow) private var openWindow

    @State private var query = ""
    @State private var selectedIndex = 0
    @FocusState private var searchFocused: Bool

    private var isEnglish: Bool { AppLanguage.current() == .english }

    private var commands: [CommandPaletteCommand] {
        CommandPaletteCatalog.commands(for: router.section)
    }

    private var filtered: [CommandPaletteCommand] {
        CommandPaletteEngine.filter(commands, query: query)
    }

    private var executor: CommandPaletteExecutor {
        CommandPaletteExecutor(
            router: router,
            shell: shell,
            openWindowHandler: { windowID in
                openWindow(id: windowID.rawValue)
            }
        )
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.22)
                .ignoresSafeArea()
                .onTapGesture { close() }

            VStack(spacing: 0) {
                searchField
                Divider().opacity(0.5)
                commandList
                Divider().opacity(0.5)
                footer
            }
            .frame(width: 640)
            .frame(maxHeight: 520)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(AppColors.cardStroke, lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.22), radius: 30, y: 16)
            .padding(.top, 90)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .onAppear {
            query = ""
            selectedIndex = 0
            DispatchQueue.main.async { searchFocused = true }
        }
        .onChange(of: query) { _, _ in
            selectedIndex = 0
        }
        .onExitCommand(perform: close)
        .onKeyPress(.downArrow) {
            selectedIndex = CommandPaletteEngine.movedSelection(selectedIndex, delta: 1, count: filtered.count)
            return .handled
        }
        .onKeyPress(.upArrow) {
            selectedIndex = CommandPaletteEngine.movedSelection(selectedIndex, delta: -1, count: filtered.count)
            return .handled
        }
        .onKeyPress(.return) {
            runSelected()
            return .handled
        }
        .transition(.opacity.combined(with: .scale(scale: 0.98)))
    }

    private var searchField: some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: "command")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.colorIdentity.accent)
                .frame(width: 26, height: 26)
                .background(theme.colorIdentity.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

            TextField(isEnglish ? "Search commands…" : "ابحث عن أمر…", text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 17, weight: .medium))
                .focused($searchFocused)
                .onSubmit { runSelected() }

            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(AppColors.secondaryText)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isEnglish ? "Clear" : "مسح")
            }

            Text("⌘K")
                .font(.caption2.weight(.bold).monospacedDigit())
                .foregroundStyle(AppColors.secondaryText)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(AppColors.secondarySurface, in: Capsule())
        }
        .padding(.horizontal, AppSpacing.md)
        .frame(height: 56)
    }

    private var commandList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    if filtered.isEmpty {
                        emptyState
                    } else {
                        ForEach(Array(filtered.enumerated()), id: \.element.id) { index, command in
                            if index == 0 || filtered[index - 1].category != command.category {
                                categoryHeader(command.category)
                            }
                            commandRow(command, isSelected: index == selectedIndex)
                                .id(command.id)
                                .onTapGesture { execute(command) }
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
            }
            .onChange(of: selectedIndex) { _, newValue in
                guard filtered.indices.contains(newValue) else { return }
                withAnimation(.easeOut(duration: 0.12)) {
                    proxy.scrollTo(filtered[newValue].id, anchor: .center)
                }
            }
        }
    }

    private func categoryHeader(_ title: String) -> some View {
        HStack {
            Text(title.uppercased())
                .font(.caption2.weight(.bold))
                .foregroundStyle(AppColors.secondaryText)
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 3)
    }

    private func commandRow(_ command: CommandPaletteCommand, isSelected: Bool) -> some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: command.systemImage)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isSelected ? theme.colorIdentity.accent : AppColors.secondaryText)
                .frame(width: 26, height: 26)
                .background(
                    (isSelected ? theme.colorIdentity.accent : AppColors.secondaryText).opacity(0.10),
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 1) {
                Text(command.title)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Text(command.subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(AppColors.secondaryText)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if let shortcut = command.shortcut {
                Text(shortcut)
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AppColors.secondaryText)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(AppColors.secondarySurface, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            isSelected ? theme.colorIdentity.accent.opacity(0.14) : Color.clear,
            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
        )
        .contentShape(Rectangle())
    }

    private var emptyState: some View {
        VStack(spacing: AppSpacing.sm) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(AppColors.secondaryText)
            Text(isEnglish ? "No matching commands" : "لا توجد أوامر مطابقة")
                .font(.subheadline.weight(.semibold))
            Text(isEnglish ? "Try a module name or an action." : "جرّب اسم وحدة أو إجراءً.")
                .font(.caption)
                .foregroundStyle(AppColors.secondaryText)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 42)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Label(isEnglish ? "Move" : "تنقّل", systemImage: "arrow.up.arrow.down")
            Label(isEnglish ? "Run" : "تنفيذ", systemImage: "return")
            Label(isEnglish ? "Close" : "إغلاق", systemImage: "escape")
            Spacer()
            Text(isEnglish ? "\(filtered.count) commands" : "\(filtered.count) أمراً")
                .monospacedDigit()
        }
        .font(.caption2)
        .foregroundStyle(AppColors.secondaryText)
        .padding(.horizontal, AppSpacing.md)
        .frame(height: 34)
    }

    private func runSelected() {
        guard filtered.indices.contains(selectedIndex) else { return }
        execute(filtered[selectedIndex])
    }

    private func execute(_ command: CommandPaletteCommand) {
        executor.execute(command)
    }

    private func close() {
        shell.showsCommandPalette = false
        searchFocused = false
    }
}
#endif
