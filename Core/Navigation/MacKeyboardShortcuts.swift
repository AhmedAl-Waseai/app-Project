import SwiftUI

/// تعريف مركزي لاختصارات macOS حتى لا تتعارض بين القوائم والواجهات.
nonisolated enum MacShortcutModifier: String, Sendable {
    case command
    case option
    case shift
    case control
}

nonisolated struct MacShortcut: Equatable, Sendable {
    let key: String
    let modifiers: Set<MacShortcutModifier>

    var signature: String {
        let ordered = MacShortcutModifier.allCases
            .filter { modifiers.contains($0) }
            .map(\.rawValue)
            .joined(separator: "+")
        return "\(ordered)+\(key.lowercased())"
    }

    var display: String {
        var prefix = ""
        if modifiers.contains(.control) { prefix += "⌃" }
        if modifiers.contains(.option) { prefix += "⌥" }
        if modifiers.contains(.shift) { prefix += "⇧" }
        if modifiers.contains(.command) { prefix += "⌘" }
        return prefix + key.uppercased()
    }

    var keyEquivalent: KeyEquivalent {
        KeyEquivalent(Character(key))
    }

    var eventModifiers: EventModifiers {
        var result: EventModifiers = []
        if modifiers.contains(.command) { result.insert(.command) }
        if modifiers.contains(.option) { result.insert(.option) }
        if modifiers.contains(.shift) { result.insert(.shift) }
        if modifiers.contains(.control) { result.insert(.control) }
        return result
    }
}

extension MacShortcutModifier: CaseIterable {}

nonisolated enum MacKeyboardShortcuts {
    static let commandPalette = MacShortcut(key: "k", modifiers: [.command])
    static let newItem = MacShortcut(key: "n", modifiers: [.command])
    static let search = MacShortcut(key: "f", modifiers: [.command])
    static let toggleInspector = MacShortcut(key: "i", modifiers: [.command, .option])
    static let settings = MacShortcut(key: ",", modifiers: [.command])

    /// ⌘1 … ⌘9 للتنقل السريع بين الوحدات.
    static func navigation(index: Int) -> MacShortcut? {
        guard (0..<9).contains(index) else { return nil }
        return MacShortcut(key: String(index + 1), modifiers: [.command])
    }

    static var all: [MacShortcut] {
        var shortcuts: [MacShortcut] = [
            commandPalette,
            newItem,
            search,
            toggleInspector,
            settings
        ]
        shortcuts.append(contentsOf: (0..<9).compactMap { navigation(index: $0) })
        return shortcuts
    }
}
