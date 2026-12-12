import Foundation
import SwiftData

/// Persistent-store opening result. Production startup must surface failures
/// rather than silently replacing the user's store with an in-memory database.
enum AppModelContainer {
    struct OpenResult {
        let container: ModelContainer?
        let errorMessage: String?

        var isSuccess: Bool { container != nil }
    }

    static func open() -> OpenResult {
        let schema = Schema(versionedSchema: AppSchemaV10.self)
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: false,
            cloudKitDatabase: .none
        )

        do {
            let container = try ModelContainer(
                for: schema,
                migrationPlan: AppMigrationPlan.self,
                configurations: [configuration]
            )
            return OpenResult(container: container, errorMessage: nil)
        } catch {
            #if DEBUG
            print("تعذّر فتح قاعدة بيانات Personal OS: \(error)")
            #endif
            return OpenResult(container: nil, errorMessage: error.localizedDescription)
        }
    }

    /// In-memory containers are intentionally limited to previews and tests.
    static func make(inMemory: Bool = false) -> ModelContainer {
        if inMemory {
            let schema = Schema(versionedSchema: AppSchemaV10.self)
            let configuration = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: true,
                cloudKitDatabase: .none
            )
            do {
                return try ModelContainer(
                    for: schema,
                    migrationPlan: AppMigrationPlan.self,
                    configurations: [configuration]
                )
            } catch {
                fatalError("تعذّر إنشاء قاعدة بيانات المعاينة: \(error)")
            }
        }

        let result = open()
        guard let container = result.container else {
            fatalError(result.errorMessage ?? "تعذّر فتح قاعدة بيانات Personal OS.")
        }
        return container
    }
}
