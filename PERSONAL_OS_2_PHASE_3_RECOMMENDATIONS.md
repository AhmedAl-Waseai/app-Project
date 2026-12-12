# PERSONAL OS 2 — PHASE 3G: Unified Recommendation System

## 1. النموذج الموحد (`Core/Intelligence/UnifiedRecommendation.swift`)
يضم `UnifiedRecommendation` الحقول المعيارية عبر جميع المحركات:
- `id` و`dedupKey` (لمنع تكرار نفس التوصية الصادرة عن أكثر من محرك)
- `sourceEngine` (`RecommendationSourceEngine`)
- `category` (`RecommendationCategory`)
- `title`, `explanation`, `evidence`, `suggestedAction`
- `priority` (`.primary`, `.secondary`, `.low`)
- `confidence` (`.high`, `.medium`, `.low` — نوعية دون نسب مصطنعة)
- `dataSufficiency` (`.sufficient`, `.limited`, `.insufficient`)
- `basis` (`.observedFact`, `.heuristicEstimate`)
- `targetEntityID`, `observedContext`, `observedAt`, `validUntil`, `isOptional`

## 2. مجمّع التوصيات (`RecommendationAggregator`)
- يستبعد التوصيات المنتهية الصلاحية (`validUntil < now`).
- يزيل التكرار عبر `dedupKey` مع ترجيح الأولوية وكفاية البيانات والثقة وتوافق السياق وترتيب المحرك المصدر.
- يفرض سقف العرض (`maxCount = 3` افتراضياً) مع ضمان **توصية `.primary` واحدة كحد أقصى** في كل سياق عرض.
- جميع التوصيات اختيارية (`isOptional = true`) ولا تعدّل أي كيان أو XP أو Streak تلقائياً.
