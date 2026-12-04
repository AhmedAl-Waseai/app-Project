import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// مستند قابل للحفظ أو المشاركة عبر `fileExporter` على iOS وmacOS.
struct ReportExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.pdf, .commaSeparatedText] }

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// يبني نسخة PDF أنيقة من التقرير الهرمي، ونسخة CSV قابلة للفتح في Excel.
@MainActor
enum ReportExporter {

    // MARK: - PDF

    static func pdfData(habits: [Habit], groups: [ItemGroup]) -> Data? {
        let content = HabitReportBody(habits: habits, groups: groups)
            .frame(width: 820)
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.locale, AppLocale.arabic)
            .background(AppColors.screenBackground)

        let renderer = ImageRenderer(content: content)
        renderer.scale = 2

        let output = NSMutableData()
        renderer.render { size, draw in
            var mediaBox = CGRect(origin: .zero, size: size)
            guard let consumer = CGDataConsumer(data: output as CFMutableData),
                  let pdf = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
                return
            }

            pdf.beginPDFPage(nil)
            draw(pdf)
            pdf.endPDFPage()
            pdf.closePDF()
        }

        return output.length > 0 ? Data(referencing: output) : nil
    }

    // MARK: - CSV

    static func csvData(
        habits: [Habit],
        groups: [ItemGroup],
        now: Date = .now,
        calendar: Calendar = .gregorian()
    ) -> Data {
        var rows: [String] = []
        let today = DayKey(date: now, timeZone: calendar.timeZone)

        rows.append([
            "العادة",
            "المجموعة",
            "التكرار",
            "آخر ٧ أيام",
            "نسبة ٣٠ يوماً",
            "السلسلة الحالية",
            "تاريخ الإنشاء"
        ].map(escape).joined(separator: ","))

        for habit in habits.sorted(by: { $0.createdAt < $1.createdAt }) {
            let groupName = groups.first { $0.id == habit.groupID }?.name ?? "بدون مجموعة"
            let week = habit.completion(lastDays: 7, endingOn: today)
            let month = habit.completion(lastDays: 30, endingOn: today)
            let monthRate = month.total == 0 ? 0 : Int((month.fraction * 100).rounded())

            rows.append([
                habit.name,
                groupName,
                habit.scheduleDescription,
                "\(week.done) من \(week.total)",
                "\(monthRate)٪",
                "\(habit.currentStreak(today: today))",
                habit.createdDay.rawValue
            ].map(escape).joined(separator: ","))
        }

        // مصفوفة يومية لآخر ٣٠ يوماً.
        rows.append("")
        let days = (0..<30).map { today.adding(days: -$0) }.reversed()

        var matrixHeader = ["التاريخ"]
        matrixHeader.append(contentsOf: habits.map(\.name))
        rows.append(matrixHeader.map(escape).joined(separator: ","))

        for day in days {
            var columns = [day.rawValue]
            for habit in habits {
                if habit.isScheduled(on: day) && habit.existed(on: day) {
                    columns.append(habit.isCompleted(on: day) ? "✓" : "")
                } else {
                    columns.append("—")
                }
            }
            rows.append(columns.map(escape).joined(separator: ","))
        }

        // BOM حتى تظهر العربية بشكل صحيح عند فتح الملف في Excel.
        let text = "\u{FEFF}" + rows.joined(separator: "\r\n")
        return Data(text.utf8)
    }

    private static func escape(_ value: String) -> String {
        guard value.contains(",") || value.contains("\"") || value.contains("\n") else {
            return value
        }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
