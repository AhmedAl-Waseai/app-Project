import SwiftUI
import SwiftData

/// إشعار تراجع مؤقت يحمل رسالة وإجراء الإعادة.
struct FinanceUndoNotice: Identifiable {
    let id = UUID()
    let message: String
    let undo: () -> Void
}

extension View {
    /// يعرض شريط تراجع فوق المحتوى ويختفي تلقائياً بعد 8 ثوانٍ.
    func financeUndoBanner(_ notice: Binding<FinanceUndoNotice?>) -> some View {
        overlay(alignment: .bottom) {
            if let current = notice.wrappedValue {
                UndoBanner(
                    message: current.message,
                    onUndo: {
                        current.undo()
                        withAnimation(.easeOut) { notice.wrappedValue = nil }
                    },
                    onDismiss: {
                        withAnimation(.easeOut) { notice.wrappedValue = nil }
                    }
                )
                .padding(.horizontal, AppSpacing.md)
                .padding(.bottom, AppSpacing.sm)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: current.id) {
                    try? await Task.sleep(for: .seconds(8))
                    guard !Task.isCancelled, notice.wrappedValue?.id == current.id else { return }
                    withAnimation(.easeOut) { notice.wrappedValue = nil }
                }
            }
        }
    }
}

/// ينشئ إشعار تراجع يعيد اللقطة عبر خدمة الحذف.
@MainActor
func makeFinanceUndoNotice(
    message: String,
    snapshot: DeletedFinanceSnapshot,
    in context: ModelContext,
    onRestored: (() -> Void)? = nil
) -> FinanceUndoNotice {
    FinanceUndoNotice(message: message) {
        do {
            try FinanceDeletionService.restore(snapshot, in: context)
            onRestored?()
        } catch {
            // الإعادة لا تُسقط التطبيق؛ تبقى البيانات كما هي عند فشل نادر.
        }
    }
}
