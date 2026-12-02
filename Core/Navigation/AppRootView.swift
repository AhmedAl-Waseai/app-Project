import SwiftUI
import SwiftData

struct AppRootView: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var selection: AppSection? = .dashboard

    var body: some View {
        #if os(iOS)
        if sizeClass == .compact {
            compactLayout      // آيفون
        } else {
            splitLayout        // آيباد
        }
        #else
        splitLayout            // ماك
        #endif
    }

    // MARK: - iPhone: TabView
    private var compactLayout: some View {
        TabView(selection: tabSelection) {
            ForEach(AppSection.allCases) { section in
                NavigationStack {
                    section.destination
                }
                .tabItem { Label(section.title, systemImage: section.systemImage) }
                .tag(section)
            }
        }
    }

    // MARK: - Mac / iPad: Sidebar
    private var splitLayout: some View {
        NavigationSplitView {
            List(AppSection.allCases, selection: $selection) { section in
                Label(section.title, systemImage: section.systemImage)
                    .tag(section)
            }
            .navigationTitle("Personal OS")
            #if os(macOS)
            .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 300)
            #endif
        } detail: {
            NavigationStack {
                (selection ?? .dashboard).destination
            }
            .id(selection) // يعيد بناء المكدس عند تغيير القسم
        }
    }

    /// TabView يحتاج Binding غير اختياري
    private var tabSelection: Binding<AppSection> {
        Binding(
            get: { selection ?? .dashboard },
            set: { selection = $0 }
        )
    }
}

#Preview {
    AppRootView()
        .modelContainer(AppModelContainer.make(inMemory: true))
}
