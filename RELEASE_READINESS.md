# Personal OS — Release & App Store Launch Checklist (Phase 12)

> هذا الملف يوثّق جاهزية التطبيق للإطلاق على macOS وiOS بعد استكمال المراجعة الشاملة للمراحل 01–12 (باستثناء الاشتراكات والذكاء الاصطناعي المؤجلة لمرحلة لاحقة).

## 1. إعدادات البناء والهوية (Build & Signing)
- **Bundle Identifier:** `com.ahmedalwaseai.personalos` (موحّد في Debug وRelease).
- **Deployment Targets:** مراجعة الحد الأدنى لإصدارات iOS وmacOS في `app Project.xcodeproj` قبل الأرشفة.
- **Release Configuration:** التحقق من تفعيل Optimization (`-O`) وتعطيل أي أعلام اختبار في `Release`.
- **Code Signing:** اختيار فريق التطوير (Development Team) وشهادات التوزيع (Apple Distribution / Mac App Distribution) في Xcode قبل الأرشفة.

## 2. الأصول والأيقونات (Assets & Icons)
- **App Icon:** `Resources/Assets.xcassets/AppIcon.appiconset` (توليد وتحديث الأيقونات عبر `Tools/make-icon.swift`).
- **Widgets Target:** إنشاء هدف Widget Extension في Xcode وتضمين `Widgets/PersonalOSWidgets.swift` و`Core/Shared/WidgetSnapshot.swift` وتفعيل `App Group` مشترك حسب `Widgets/SETUP.md`.

## 3. الخصوصية والصلاحيات (Privacy & Permissions)
- **PrivacyInfo.xcprivacy:** مراجعة ملف `Resources/PrivacyInfo.xcprivacy` للتأكد من مطابقة أسباب استخدام `UserDefaults`.
- **Notifications:** يتم طلب إذن الإشعارات (`UNUserNotificationCenter`) فقط عند تفعيل المستخدم للتذكير، مع احترام ساعات الهدوء والتعطيل.
- **Local-First Storage:** بيانات SwiftData محفوظة محلياً على الجهاز، مع دعم النسخ الاحتياطي JSON (الإصدار 3) للاستيراد والتصدير الآمن عبر iCloud Drive أو الملفات.

## 4. التحقق قبل الرفع (Pre-Submission Verification)
1. تشغيل جميع الاختبارات في Xcode (`Cmd+U`) بما فيها `Phase10Tests` و`Phase11Tests` على iPhone Simulator وmacOS.
2. فحص الواجهات في:
   - الوضع الفاتح والداكن (Light & Dark Mode).
   - العربية (`RTL`) والإنجليزية (`LTR`) من الإعدادات.
   - Dynamic Type وVoiceOver وReduce Motion.
3. أرشفة نسخة TestFlight (`Product > Archive`) واختبار الترقية من بيانات سابقة (ترحيل SwiftData من V1/V2/V3 إلى V4) قبل النشر العام.

## 5. خطة التراجع والإصلاح السريع (Rollback & Hotfix Plan)
- **قبل النشر:** إيقاف الطرح المرحلي (Phased Release) في App Store Connect عند رصد أي خلل.
- **البيانات:** عدم حذف أو تعديل حقول `AppSchemaV1..V4` المجمّدة؛ أي إصلاح عاجل يضيف فقط أو يصحح المنطق دون كسر الترحيل.
- **النسخ الاحتياطي:** توجيه المستخدمين لتصدير نسخة JSON من الإعدادات قبل أي تحديث رئيسي.
