# PERSONAL OS 2 — PHASE 3C: Habit & Recovery Integration

## 1. المنسّق الموحد (`Core/Intelligence/HabitRecoveryCoordinator.swift`)
يوحّد `HabitRecoveryCoordinator` مخرجات `HabitSmartEngine` و`HabitRecoveryEngine` في تمريرة واحدة وينتج `HabitGuidanceSnapshot` مع `HabitGuidanceState` التي تغطي جميع الحالات التسع:
- `onTrack`
- `atRisk`
- `missed`
- `recoverySuggested`
- `recovering`
- `recovered`
- `insufficientData`
- `paused`
- `restDay`

## 2. سلوك أيام الراحة والتوقف المؤقت
- في حالة `.restDay` أو `.paused`: تكون `isRestOrPausedToday = true` وتُكبت جميع التوصيات (`recommendations = []`) لمنع تحذيرات الانقطاع أو اقتراحات التعديل في غير أيام الجدولة.
- يتم ربط النسخة المصغرة (`minimumVersionText`) مباشرة من `HabitSmartEngine` دون حساب مكرر.
- تُحوّل توصيات التعافي وذكاء العادة إلى `UnifiedRecommendation` مع مفتاح `dedupKey` موحد (`habit:<UUID>:recovery`) لمنع تكرار توصية النسخة المصغرة بين المحركين.
