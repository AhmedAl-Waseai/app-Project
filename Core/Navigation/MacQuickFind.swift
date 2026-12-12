import Foundation

enum MacQuickFindKind: String, Equatable, Sendable {
    case task
    case habit
    case goal
    case section
}

/// نتيجة بحث موحدة عبر المهام والعادات والأهداف والوحدات.
struct MacQuickFindResult: Identifiable, Equatable, Sendable {
    let id: String
    let kind: MacQuickFindKind
    let title: String
    let subtitle: String
    let systemImage: String
    let section: AppSection
    let targetID: UUID?
}

nonisolated enum MacQuickFindEngine {
    static func filter(_ results: [MacQuickFindResult], query: String, limit: Int = 40) -> [MacQuickFindResult] {
        let normalized = CommandPaletteEngine.normalize(query)
        let matches: [MacQuickFindResult]
        if normalized.isEmpty {
            matches = results
        } else {
            matches = results.filter { result in
                CommandPaletteEngine.normalize("\(result.title) \(result.subtitle) \(result.kind.rawValue)")
                    .contains(normalized)
            }
        }
        return Array(matches.prefix(max(0, limit)))
    }

    @MainActor
    static func sectionResults(language: AppLanguage = .current()) -> [MacQuickFindResult] {
        AppSection.allCases.map { section in
            MacQuickFindResult(
                id: "section.\(section.rawValue)",
                kind: .section,
                title: section.title,
                subtitle: section.subtitle,
                systemImage: section.systemImage,
                section: section,
                targetID: nil
            )
        }
    }
}
