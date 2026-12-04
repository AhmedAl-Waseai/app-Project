import Foundation

/// مسودة اختيار هدف للمهمة قبل الحفظ.
///
/// تفصل بين "الهدف المسجّل حالياً" و"الهدف المحدد في المحرر" و"الهدف
/// المنتظر تأكيد النقل إليه". لا تلمس `ModelContext` إطلاقاً، لذلك لا يمكن
/// أن يحدث نقل فعلي قبل تأكيد المستخدم ثم حفظ المهمة.
struct TaskGoalAssignment: Equatable {
    enum SelectionOutcome: Equatable {
        /// تغيير آمن لا يحتاج تأكيداً (مهمة بلا هدف، أو إزالة ارتباط).
        case applied(UUID?)
        /// المهمة مرتبطة بهدف، والمستخدم اختار هدفاً آخر.
        case confirmationRequired(from: UUID, to: UUID)
        /// اختيار الهدف نفسه أو حالة لا تغيير فيها.
        case unchanged
    }

    /// الارتباط المحفوظ وقت فتح المحرر.
    let originalGoalID: UUID?

    /// الهدف المحدد في المسودة.
    private(set) var selectedGoalID: UUID?

    /// الهدف الذي ينتظر تأكيد النقل.
    private(set) var proposedGoalID: UUID?

    init(originalGoalID: UUID?) {
        self.originalGoalID = originalGoalID
        self.selectedGoalID = originalGoalID
    }

    var needsConfirmation: Bool {
        proposedGoalID != nil
    }

    /// هل تغيّر الاختيار عن الارتباط المحفوظ؟
    var hasChanges: Bool {
        selectedGoalID != originalGoalID
    }

    /// يعالج اختياراً من منتقي الأهداف. لا يغيّر الهدف المحدد عند الحاجة
    /// إلى تأكيد؛ يكتفي بتسجيل الهدف المقترح.
    mutating func select(_ goalID: UUID?) -> SelectionOutcome {
        guard goalID != selectedGoalID else { return .unchanged }

        if let current = selectedGoalID, let newGoal = goalID {
            proposedGoalID = newGoal
            return .confirmationRequired(from: current, to: newGoal)
        }

        selectedGoalID = goalID
        proposedGoalID = nil
        return .applied(goalID)
    }

    /// ينفّذ النقل بعد موافقة المستخدم.
    mutating func confirmTransfer() {
        guard let proposedGoalID else { return }
        selectedGoalID = proposedGoalID
        self.proposedGoalID = nil
    }

    /// يلغي النقل ويُبقي الاختيار السابق كما هو.
    mutating func cancelTransfer() {
        proposedGoalID = nil
    }
}
