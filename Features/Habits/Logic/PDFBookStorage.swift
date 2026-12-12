import Foundation

/// تخزين ملفات الكتب بصيغة PDF محلياً داخل حاوية التطبيق لتكون متاحة للقراءة في أي وقت دون إنترنت.
enum PDFBookStorage {
    private static var booksDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("PersonalOSBooks", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static func fileURL(for fileName: String) -> URL {
        booksDirectory.appendingPathComponent(fileName)
    }

    static func exists(fileName: String?) -> Bool {
        guard let fileName, !fileName.isEmpty else { return false }
        return FileManager.default.fileExists(atPath: fileURL(for: fileName).path)
    }

    /// يستورد ملف PDF من اختيار المستخدم وينسخه باسم مرتبط بالمعرّف (عادة أو كتاب).
    static func importPDF(from sourceURL: URL, for ownerID: UUID) throws -> String {
        let scoped = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if scoped { sourceURL.stopAccessingSecurityScopedResource() }
        }

        let fileName = "\(ownerID.uuidString).pdf"
        let destination = fileURL(for: fileName)
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.copyItem(at: sourceURL, to: destination)
        return fileName
    }

    static func fileSizeBytes(fileName: String?) -> Int64? {
        guard let fileName, !fileName.isEmpty else { return nil }
        let url = fileURL(for: fileName)
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? Int64 else { return nil }
        return size
    }

    static func removePDF(fileName: String?) {
        guard let fileName, !fileName.isEmpty else { return }
        let url = fileURL(for: fileName)
        if FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
