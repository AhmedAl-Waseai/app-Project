import Observation

/// Single source of truth for the selected top-level Personal OS module.
///
/// Views read `section` but change it through `select(_:)`, keeping tab taps,
/// dashboard cards, macOS menu commands, and notification deep links on one
/// path.
@MainActor
@Observable
final class AppRouter {
    private(set) var section: AppSection = .dashboard

    func select(_ section: AppSection) {
        self.section = section
    }
}
