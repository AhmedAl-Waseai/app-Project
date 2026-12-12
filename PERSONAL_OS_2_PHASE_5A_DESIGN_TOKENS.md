# PERSONAL OS 2 — PHASE 5A: DESIGN TOKENS

**المشروع:** Personal OS 2  
**الموجة:** Phase 5A — Navigation Architecture, Design Tokens & Shared Components  
**الهوية البصرية:** Calm Oasis Studio (الواحة الهادئة)

---

## 1. استراتيجية التوحيد بدون تكرار

بدلاً من إعادة كتابة أو تكرار الأنظمة القائمة في المشروع، تم بناء `Core/DesignSystem/DesignTokens.swift` كطبقة مكملة وموحدة فوق الأساس الحالي:
- `AppColors` (الألوان الأساسية والدلالية)
- `AppTypography` (التدرج الطباعي)
- `AppSpacing` (المسافات والهوامش)
- `AppRadius` (استدارة الحواف)
- `ThemeTokens` و`AppTheme` (تبديل السمات والأوضاع)

---

## 2. مكونات `DesignTokens.swift`

1. **`DesignTokens.IconSize`**:
   - `xs = 12`, `sm = 16`, `md = 20`, `lg = 28`, `hero = 40`.
2. **`DesignTokens.Border`**:
   - `hairline = 0.75`, `standard = 1.0`, `emphasized = 1.5`.
3. **`DesignTokens.Motion`**:
   - `snappyDuration = 0.25`, `smoothDuration = 0.30`, `quickFadeDuration = 0.15`.
   - منحنيات جاهزة: `snappy`, `smooth`, `springDrawer`.
   - دالة `resolve(_:reduceMotion:)` لاحترام تفضيل النظام `Reduce Motion`.
4. **`DesignTokens.MaterialRole`**:
   - `.chrome`: لأشرطة التبويب وعناصر التحكم العائمة فقط.
   - `.solidCard`: للبطاقات الغنية بالنصوص لضمان وضوح القراءة.
5. **`DesignTokens.HitTarget`**:
   - `minimum`: `44pt` على iOS و`28pt` على macOS.
6. **`DesignTokens.DomainColor`**:
   - ربط دلالي للأيقونات والشارات والحدود لكل مجال (`today`, `planner`, `tasks`, `habits`, `goals`, `analytics`, `sleep`, `finance`, `library`, `wellbeing`, `collections`, `warning`, `danger`, `success`) دون إغراق الخلفيات بألوان صاخبة.

---

## 3. الحفاظ على السمات والأوضاع وإتاحة الوصول

- دعم كامل للسمات الثلاث: `Classic` و`Frost` و`Aurora` عبر `ThemeTokens.resolve(for:colorScheme:reduceTransparency:)`.
- دعم الوضع الفاتح والداكن (`Light` / `Dark`) وتفضيل تقليل الشفافية (`reduceTransparency`) وتقليل الحركة (`reduceMotion`).
- دعم كامل لاتجاه اليمين لليسار (`RTL`) للغة العربية و`LTR` للإنجليزية.
