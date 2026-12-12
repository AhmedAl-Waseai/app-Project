import Foundation

/// حالة الكتاب في المكتبة الشخصية المستقلة.
nonisolated enum BookReadingStatus: String, CaseIterable, Identifiable, Codable, Sendable {
    case planned = "planned"
    case reading = "reading"
    case completed = "completed"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .planned:   return "مخطط لقراءته"
        case .reading:   return "قيد القراءة"
        case .completed: return "مكتمل"
        }
    }

    var systemImage: String {
        switch self {
        case .planned:   return "bookmark.fill"
        case .reading:   return "book.pages.fill"
        case .completed: return "checkmark.seal.fill"
        }
    }
}

nonisolated struct BookBookmark: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var pageNumber: Int
    var title: String = ""
    var createdAt: Date = .now
}

nonisolated struct BookQuote: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var text: String
    var pageNumber: Int? = nil
    var createdAt: Date = .now
}

nonisolated struct BookNote: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var text: String
    var pageNumber: Int? = nil
    var createdAt: Date = .now
}

/// نموذج الكتاب المستقل في مكتبتي (يدعم الكتب الرقمية PDF والكتب الورقية).
nonisolated struct LibraryBook: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var title: String
    var author: String = ""
    var category: String = ""
    var bookDescription: String = ""
    var coverColorName: String = "indigo"
    var status: BookReadingStatus = .reading
    var totalPages: Int? = nil
    var currentPage: Int = 0
    var startDate: Date? = nil
    var endDate: Date? = nil
    var pdfFileName: String? = nil
    var lastPDFPageIndex: Int = 0
    var zoomScale: Double = 1.0
    var isNightMode: Bool = false
    var bookmarks: [BookBookmark] = []
    var quotes: [BookQuote] = []
    var notes: [BookNote] = []
    var linkedHabitID: UUID? = nil
    var linkedGoalID: UUID? = nil
    var createdAt: Date = .now
    var updatedAt: Date = .now

    var hasPDF: Bool {
        guard let pdfFileName else { return false }
        return !pdfFileName.isEmpty
    }

    var remainingPages: Int? {
        guard let totalPages, totalPages > 0 else { return nil }
        return max(totalPages - currentPage, 0)
    }

    var completionFraction: Double {
        guard let totalPages, totalPages > 0 else {
            return status == .completed ? 1.0 : 0.0
        }
        return min(max(Double(currentPage) / Double(totalPages), 0), 1)
    }
}

/// سجل جلسة قراءة منفصلة (رقمية داخل القارئ أو ورقية يدوية).
nonisolated struct ReadingSessionRecord: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var bookID: UUID
    var habitID: UUID? = nil
    var dayKey: String
    var startedAt: Date = .now
    var durationSeconds: Int = 0
    var pagesRead: Int = 0
    var fromPage: Int? = nil
    var toPage: Int? = nil
    var isDigital: Bool = true
    var note: String = ""

    var durationMinutes: Int {
        durationSeconds / 60
    }
}

/// تخزين المكتبة الشخصية وجلسات القراءة.
nonisolated enum LibraryPersistence {
    static let booksKey = "personalos.library.books.v1"
    static let sessionsKey = "personalos.library.sessions.v1"

    static func loadBooks(defaults: UserDefaults = .standard) -> [LibraryBook] {
        guard let data = defaults.data(forKey: booksKey),
              let decoded = try? JSONDecoder().decode([LibraryBook].self, from: data) else {
            return []
        }
        return decoded.sorted { $0.updatedAt > $1.updatedAt }
    }

    static func saveBooks(_ books: [LibraryBook], defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(books) {
            defaults.set(data, forKey: booksKey)
        }
    }

    static func book(for id: UUID, defaults: UserDefaults = .standard) -> LibraryBook? {
        loadBooks(defaults: defaults).first { $0.id == id }
    }

    static func upsertBook(_ book: LibraryBook, defaults: UserDefaults = .standard) {
        var books = loadBooks(defaults: defaults)
        var updated = book
        updated.updatedAt = .now
        if let idx = books.firstIndex(where: { $0.id == book.id }) {
            books[idx] = updated
        } else {
            books.insert(updated, at: 0)
        }
        saveBooks(books, defaults: defaults)
    }

    /// يحذف سجل الكتاب وجلسات القراءة المرتبطة به دون حذف ملف PDF الخاص بالمستخدم تلقائياً.
    static func deleteBookRecord(id: UUID, defaults: UserDefaults = .standard) {
        var books = loadBooks(defaults: defaults)
        books.removeAll { $0.id == id }
        saveBooks(books, defaults: defaults)

        var sessions = loadSessions(defaults: defaults)
        let beforeCount = sessions.count
        sessions.removeAll { $0.bookID == id }
        if sessions.count != beforeCount {
            saveSessions(sessions, defaults: defaults)
        }
    }

    static func loadSessions(defaults: UserDefaults = .standard) -> [ReadingSessionRecord] {
        guard let data = defaults.data(forKey: sessionsKey),
              let decoded = try? JSONDecoder().decode([ReadingSessionRecord].self, from: data) else {
            return []
        }
        return decoded.sorted { $0.startedAt > $1.startedAt }
    }

    static func saveSessions(_ sessions: [ReadingSessionRecord], defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(sessions) {
            defaults.set(data, forKey: sessionsKey)
        }
    }

    static func sessions(for bookID: UUID, defaults: UserDefaults = .standard) -> [ReadingSessionRecord] {
        loadSessions(defaults: defaults).filter { $0.bookID == bookID }
    }

    static func recordSession(_ session: ReadingSessionRecord, defaults: UserDefaults = .standard) {
        var sessions = loadSessions(defaults: defaults)
        if !sessions.contains(where: { $0.id == session.id }) {
            sessions.insert(session, at: 0)
            saveSessions(sessions, defaults: defaults)
        }

        var books = loadBooks(defaults: defaults)
        if let idx = books.firstIndex(where: { $0.id == session.bookID }) {
            var book = books[idx]
            if book.startDate == nil {
                book.startDate = session.startedAt
            }
            if let toPage = session.toPage {
                book.currentPage = max(book.currentPage, toPage)
                if session.isDigital {
                    book.lastPDFPageIndex = max(0, toPage - 1)
                }
            } else if session.pagesRead > 0 {
                book.currentPage += session.pagesRead
            }
            if let total = book.totalPages, total > 0, book.currentPage >= total {
                book.status = .completed
                book.endDate = book.endDate ?? .now
            } else if book.status == .planned && (session.pagesRead > 0 || session.durationSeconds > 0) {
                book.status = .reading
            }
            book.updatedAt = .now
            books[idx] = book
            saveBooks(books, defaults: defaults)
        }
    }

    static func addBookmark(_ bookmark: BookBookmark, to bookID: UUID, defaults: UserDefaults = .standard) {
        guard var book = book(for: bookID, defaults: defaults) else { return }
        if !book.bookmarks.contains(where: { $0.pageNumber == bookmark.pageNumber }) {
            book.bookmarks.append(bookmark)
            book.bookmarks.sort { $0.pageNumber < $1.pageNumber }
            upsertBook(book, defaults: defaults)
        }
    }

    static func addQuote(_ quote: BookQuote, to bookID: UUID, defaults: UserDefaults = .standard) {
        guard var book = book(for: bookID, defaults: defaults) else { return }
        book.quotes.insert(quote, at: 0)
        upsertBook(book, defaults: defaults)
    }

    static func addNote(_ note: BookNote, to bookID: UUID, defaults: UserDefaults = .standard) {
        guard var book = book(for: bookID, defaults: defaults) else { return }
        book.notes.insert(note, at: 0)
        upsertBook(book, defaults: defaults)
    }
}
