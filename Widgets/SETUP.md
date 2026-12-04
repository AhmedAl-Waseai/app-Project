# تفعيل الـ Widgets والمزامنة (خطوات Xcode)

الكود جاهز، لكن Xcode يحتاج منك خطوات يدوية لا أقدر أسويها من خارج. بالترتيب:

## 1) الـ Widget

1. File ▸ New ▸ Target ▸ **Widget Extension** (اسمه `PersonalOSWidgets`، ألغِ علامة Live Activity وConfiguration Intent).
2. احذف الملفات اللي ينشئها Xcode داخل مجلد الـ Widget الجديد.
3. اسحب `Widgets/PersonalOSWidgets.swift` إلى هدف الـ Widget فقط.
4. اختر الملف `Core/Shared/WidgetSnapshot.swift` ▸ File Inspector ▸ Target Membership ▸ فعّل **الاثنين** (التطبيق والـ Widget).
5. اختر هدف التطبيق ▸ Signing & Capabilities ▸ **+ Capability ▸ App Groups** ▸ أضف `group.com.ahmedalwaseai.personalos`.
6. كرر الخطوة 5 لهدف الـ Widget بنفس الاسم بالضبط.
7. لو غيّرت اسم المجموعة، غيّره أيضاً في `SharedConfig.appGroupID` داخل `WidgetSnapshot.swift`.
8. شغّل التطبيق مرة، ثم أضف الـ Widget من الشاشة الرئيسية (آيفون) أو مركز الإشعارات (ماك).

ملاحظة: الـ Widget يعرض فقط ويقرأ لقطة اليوم. لو ما فتحت التطبيق اليوم يعرض "افتح Personal OS لتحديث يومك".

## 2) مزامنة iCloud (تحتاج حساب Apple Developer مدفوع)

1. هدف التطبيق ▸ Signing & Capabilities ▸ **iCloud** ▸ فعّل **CloudKit** ▸ أضف حاوية `iCloud.com.ahmedalwaseai.personalos`.
2. فعّل **Background Modes ▸ Remote notifications** (iOS).
3. في `App/AppConfig.swift` ضع المعرّف: `cloudKitContainerID = "iCloud.com.ahmedalwaseai.personalos"`.
4. قبل تفعيلها: خذ نسخة احتياطية من بياناتك.

## تنبيهات قبل تفعيل المزامنة

- المجموعات الافتراضية (صباحي/دراسي/مسائي) تُنشأ على كل جهاز، فبعد المزامنة ستتكرر. نحتاج خطوة دمج قبل الاعتماد على المزامنة.
- علاقة `Habit.logs` مصفوفة غير اختيارية. لو اشتكى CloudKit من العلاقات، نحوّلها إلى اختيارية.
