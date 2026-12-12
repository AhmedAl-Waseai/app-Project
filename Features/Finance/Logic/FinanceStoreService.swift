import Foundation
import SwiftData

extension FinanceCategory {
    var snapshot: FinanceCategorySnapshot {
        FinanceCategorySnapshot(
            id: id,
            key: key,
            nameAr: nameAr,
            nameEn: nameEn,
            kind: kind,
            icon: icon,
            colorName: colorName,
            keywords: keywords,
            isUncategorized: isUncategorized
        )
    }
}

extension FinanceTransaction {
    var snapshot: FinanceTransactionSnapshot {
        FinanceTransactionSnapshot(
            id: id,
            type: type,
            status: status,
            amount: amount,
            date: date,
            dayKey: dayKey,
            title: title,
            categoryID: categoryID,
            subcategoryName: subcategoryName,
            accountID: accountID,
            targetAccountID: targetAccountID,
            workType: workType,
            jobsCount: jobsCount,
            hoursWorked: hoursWorked
        )
    }
}

extension FinanceCategorizationRule {
    var snapshot: FinanceRuleSnapshot {
        FinanceRuleSnapshot(
            normalizedKeyword: normalizedKeyword,
            categoryID: categoryID,
            transactionType: transactionType,
            hitCount: hitCount
        )
    }
}

extension FinanceDayStatus {
    var snapshot: FinanceDayStatusSnapshot {
        FinanceDayStatusSnapshot(dayKey: dayKey, status: status)
    }
}

extension FinanceBudget {
    var snapshot: FinanceBudgetSnapshot {
        FinanceBudgetSnapshot(categoryID: categoryID, monthlyLimit: monthlyLimit, isEnabled: isEnabled)
    }
}

extension FinanceObligation {
    var snapshot: FinanceObligationSnapshot {
        FinanceObligationSnapshot(id: id, title: title, amount: amount, dueDate: dueDate, isPaid: isPaid)
    }
}

/// خدمة إدارة البيانات المالية، تهيئة التصنيفات والحسابات الافتراضية، وحفظ قواعد التعلم.
@MainActor
enum FinanceStoreService {

    static func ensureDefaultsSeeded(in context: ModelContext) {
        let existingCategories = (try? context.fetch(FetchDescriptor<FinanceCategory>())) ?? []
        if existingCategories.isEmpty {
            for item in defaultCategories() {
                context.insert(item)
            }
        }

        let existingAccounts = (try? context.fetch(FetchDescriptor<FinanceAccount>())) ?? []
        if existingAccounts.isEmpty {
            let isEnglish = AppLanguage.current() == .english
            context.insert(FinanceAccount(name: isEnglish ? "Everyday Wallet" : "محفظتي اليومية", kind: .wallet, sortOrder: 0))
            context.insert(FinanceAccount(name: isEnglish ? "Cash" : "نقدي", kind: .cash, sortOrder: 1))
            context.insert(FinanceAccount(name: isEnglish ? "Bank" : "الحساب البنكي", kind: .bank, sortOrder: 2))
            context.insert(FinanceAccount(name: isEnglish ? "Savings" : "الادخار", kind: .savings, sortOrder: 3))
        }

        if existingCategories.isEmpty || existingAccounts.isEmpty {
            try? context.save()
        }
    }

    static func defaultCategories() -> [FinanceCategory] {
        [
            // مصروفات
            FinanceCategory(
                key: "food_dining",
                nameAr: "الطعام والمطاعم",
                nameEn: "Food & Dining",
                kind: .expense,
                icon: "fork.knife",
                colorName: "orange",
                keywords: ["غداء", "فطور", "عشاء", "مطعم", "وجبه", "قهوه", "كافي", "شاي", "سندوتش", "برجر", "lunch", "dinner", "breakfast", "restaurant", "coffee", "food"],
                isSystem: true,
                sortOrder: 0
            ),
            FinanceCategory(
                key: "groceries",
                nameAr: "البقالة والمقاضي",
                nameEn: "Groceries",
                kind: .expense,
                icon: "cart.fill",
                colorName: "green",
                keywords: ["سوبرماركت", "بقاله", "مقاضي", "خضار", "فواكه", "خبز", "تموين", "مياه", "supermarket", "groceries", "grocery", "market"],
                isSystem: true,
                sortOrder: 1
            ),
            FinanceCategory(
                key: "transport_fuel",
                nameAr: "المواصلات والوقود",
                nameEn: "Transportation & Fuel",
                kind: .expense,
                icon: "fuelpump.fill",
                colorName: "blue",
                keywords: ["بنزين", "بترول", "ديزل", "وقود", "مواصلات", "تاكسي", "اوبر", "كريم", "باص", "موقف", "petrol", "fuel", "gas", "uber", "taxi", "transport"],
                isSystem: true,
                sortOrder: 2
            ),
            FinanceCategory(
                key: "transport_maintenance",
                nameAr: "صيانة السيارة",
                nameEn: "Transportation & Maintenance",
                kind: .expense,
                icon: "wrench.and.screwdriver.fill",
                colorName: "indigo",
                keywords: ["صيانه", "سياره", "زيت", "بنشر", "اطارات", "كفرات", "ميكانيكي", "قطع غيار", "غسيل", "maintenance", "car repair", "oil change", "service"],
                isSystem: true,
                sortOrder: 3
            ),
            FinanceCategory(
                key: "utilities",
                nameAr: "الفواتير والخدمات",
                nameEn: "Utilities",
                kind: .expense,
                icon: "bolt.fill",
                colorName: "orange",
                keywords: ["كهرباء", "ماء", "مياه", "غاز", "فاتوره", "electricity", "water", "utility", "utilities", "power"],
                isSystem: true,
                sortOrder: 4
            ),
            FinanceCategory(
                key: "internet_comms",
                nameAr: "الإنترنت والاتصالات",
                nameEn: "Internet & Communications",
                kind: .expense,
                icon: "wifi",
                colorName: "teal",
                keywords: ["انترنت", "نت", "واي فاي", "شحن", "رصيد", "باقه", "جوال", "مكالمات", "اتصالات", "internet", "wifi", "mobile", "data", "phone"],
                isSystem: true,
                sortOrder: 5
            ),
            FinanceCategory(
                key: "healthcare",
                nameAr: "الصحة والعلاج",
                nameEn: "Healthcare",
                kind: .expense,
                icon: "cross.case.fill",
                colorName: "red",
                keywords: ["دواء", "صيدليه", "علاج", "طبيب", "دكتور", "مستشفى", "عياده", "تحليل", "medicine", "pharmacy", "doctor", "hospital", "health", "medical"],
                isSystem: true,
                sortOrder: 6
            ),
            FinanceCategory(
                key: "housing",
                nameAr: "السكن والإيجار",
                nameEn: "Housing",
                kind: .expense,
                icon: "house.fill",
                colorName: "purple",
                keywords: ["ايجار", "سكن", "شقه", "بيت", "منزل", "اثاث", "rent", "housing", "apartment", "home"],
                isSystem: true,
                sortOrder: 7
            ),
            FinanceCategory(
                key: "clothing",
                nameAr: "الملابس",
                nameEn: "Clothing",
                kind: .expense,
                icon: "tshirt.fill",
                colorName: "pink",
                keywords: ["ملابس", "ثوب", "قميص", "حذاء", "جزمه", "عبايه", "clothes", "clothing", "shoes", "shirt"],
                isSystem: true,
                sortOrder: 8
            ),
            FinanceCategory(
                key: "education",
                nameAr: "التعليم",
                nameEn: "Education",
                kind: .expense,
                icon: "book.fill",
                colorName: "indigo",
                keywords: ["مدرسه", "رسوم", "جامعه", "كورس", "دوره", "كتب", "قرطاسيه", "school", "tuition", "fees", "course", "education", "books"],
                isSystem: true,
                sortOrder: 9
            ),
            FinanceCategory(
                key: "expense_uncategorized",
                nameAr: "غير مصنّف",
                nameEn: "Uncategorized",
                kind: .expense,
                icon: "questionmark.circle",
                colorName: "gray",
                keywords: [],
                isSystem: true,
                isUncategorized: true,
                sortOrder: 99
            ),

            // دخل
            FinanceCategory(
                key: "salary",
                nameAr: "راتب شهري",
                nameEn: "Salary",
                kind: .income,
                icon: "calendar.badge.clock",
                colorName: "green",
                keywords: ["راتب", "معاش", "مرتب", "salary", "paycheck", "wage"],
                isSystem: true,
                sortOrder: 0
            ),
            FinanceCategory(
                key: "freelance",
                nameAr: "عمل حر ومشاريع",
                nameEn: "Freelance Income",
                kind: .income,
                icon: "laptopcomputer",
                colorName: "teal",
                keywords: ["عمل حر", "فريلانس", "مشروع", "تصميم", "برمجه", "عميل", "استشاره", "freelance", "project", "client"],
                isSystem: true,
                sortOrder: 1
            ),
            FinanceCategory(
                key: "daily_sales",
                nameAr: "مبيعات ودخل يومي",
                nameEn: "Daily Earnings & Sales",
                kind: .income,
                icon: "banknote.fill",
                colorName: "blue",
                keywords: ["مبيعات", "يومي", "زبون", "خدمه", "اجره", "شغل", "دخل", "sales", "daily", "earned", "customer", "job"],
                isSystem: true,
                sortOrder: 2
            ),
            FinanceCategory(
                key: "commission",
                nameAr: "عمولات ومكافآت",
                nameEn: "Commissions & Bonuses",
                kind: .income,
                icon: "percent",
                colorName: "orange",
                keywords: ["عموله", "مكافاه", "حافز", "نسبه", "commission", "bonus"],
                isSystem: true,
                sortOrder: 3
            ),
            FinanceCategory(
                key: "income_uncategorized",
                nameAr: "دخل غير مصنّف",
                nameEn: "Uncategorized Income",
                kind: .income,
                icon: "questionmark.circle",
                colorName: "gray",
                keywords: [],
                isSystem: true,
                isUncategorized: true,
                sortOrder: 99
            )
        ]
    }

    /// يحفظ تصحيح المستخدم للتصنيف كقاعدة شخصية لتحسين الاقتراحات المستقبلية.
    static func learnCategoryCorrection(
        description: String,
        chosenCategoryID: UUID,
        type: FinanceTransactionType,
        in context: ModelContext
    ) {
        guard type != .transfer else { return }
        let keywords = FinanceCategorizationEngine.extractLearningKeywords(from: description)
        guard !keywords.isEmpty else { return }

        let existing = (try? context.fetch(FetchDescriptor<FinanceCategorizationRule>())) ?? []
        for kw in keywords {
            if let match = existing.first(where: { $0.normalizedKeyword == kw && $0.transactionType == type }) {
                match.categoryID = chosenCategoryID
                match.hitCount += 1
                match.updatedAt = .now
            } else {
                context.insert(
                    FinanceCategorizationRule(
                        normalizedKeyword: kw,
                        categoryID: chosenCategoryID,
                        transactionType: type
                    )
                )
            }
        }
    }

    static func markVariableDayStatus(
        dayKey: String,
        status: VariableDayStatusKind,
        notes: String = "",
        in context: ModelContext
    ) {
        let existing = (try? context.fetch(FetchDescriptor<FinanceDayStatus>())) ?? []
        if let found = existing.first(where: { $0.dayKey == dayKey }) {
            found.status = status
            found.notes = notes
            found.updatedAt = .now
        } else {
            context.insert(FinanceDayStatus(dayKey: dayKey, status: status, notes: notes))
        }
        try? context.save()
    }

    static func currentBalance(
        for account: FinanceAccount,
        transactions: [FinanceTransaction]
    ) -> Double {
        var balance = account.initialBalance
        for tx in transactions {
            // قاعدة واحدة لكل الأنواع: الرصيد الفعلي يحتسب المعاملات المؤكدة فقط.
            guard tx.status == .confirmed else { continue }
            switch tx.type {
            case .income:
                if tx.accountID == account.id {
                    balance += tx.amount
                }
            case .expense:
                if tx.accountID == account.id {
                    balance -= tx.amount
                }
            case .transfer:
                if tx.accountID == account.id {
                    balance -= tx.amount
                }
                if tx.targetAccountID == account.id {
                    balance += tx.amount
                }
            }
        }
        return balance
    }
}
