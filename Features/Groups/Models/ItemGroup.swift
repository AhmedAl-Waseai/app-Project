import Foundation
import SwiftData

@Model
final class ItemGroup {
    var id: UUID = UUID()
    var name: String = ""
    var icon: String = "folder.fill"
    var colorName: String = "blue"
    var sortOrder: Int = 0
    var createdAt: Date = Date.now

    init(name: String, icon: String = "folder.fill", colorName: String = "blue", sortOrder: Int = 0) {
        self.name = name
        self.icon = icon
        self.colorName = colorName
        self.sortOrder = sortOrder
    }
}
