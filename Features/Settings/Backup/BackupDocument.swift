import SwiftUI
import UniformTypeIdentifiers

/// غلاف بسيط لملف النسخة الاحتياطية حتى يعمل مع `fileExporter`.
nonisolated struct BackupDocument: FileDocument {
    nonisolated static var readableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        data = contents
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
