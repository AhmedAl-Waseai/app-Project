import SwiftUI
import SwiftData

@main
struct PersonalOSApp: App {
    private let container = AppModelContainer.make()

    var body: some Scene {
        WindowGroup {
            AppRootView()
                #if os(macOS)
                .frame(minWidth: 820, minHeight: 520)
                #endif
        }
        .modelContainer(container)
    }
}
