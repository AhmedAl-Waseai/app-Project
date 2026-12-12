# PERSONAL OS 2 — PHASE 3B: Unified Intelligence Data Flow

## 1. تدفق البيانات المعتمد
تعتمد البنية الموحدة في Personal OS 2 تدفقاً أحادي الاتجاه دون محرك مركزي ضخم أو مخازن موازية:

```text
Source Data (SwiftData + UserDefaults SSOT)
   │
   ▼
Domain Services (DomainRelationshipService, ActivityProgressEngine, HabitLogService, GoalLinkService)
   │
   ▼
Specialized Intelligence Engines
   ├─► HabitRecoveryCoordinator (HabitSmartEngine + HabitRecoveryEngine في تمريرة واحدة)
   ├─► GoalIntelligenceEngine (يستهلك HabitGuidanceSnapshot)
   ├─► WeeklyReviewEngine (يستهلك HabitRecoveryCoordinator + GoalIntelligenceEngine)
   └─► DailyPlannerEngine (يستهلك HabitRecoveryCoordinator + GoalIntelligenceEngine)
   │
   ▼
Integration / Presentation Layer
   ├─► RecommendationAggregator (UnifiedRecommendation + إزالة التكرار + سقف 3)
   └─► IntelligencePresentationStore (@Observable @MainActor مع كاش بالبصمة)
   │
   ▼
SwiftUI Views (DailyPlannerView, AnalyticsCenterView, GoalDetailView, PerHabitDetailReportView)
```

## 2. مبادئ التصميم
- **عدم وجود مصدر حقيقة ثانٍ**: جميع الحسابات تقرأ مباشرة من SwiftData ومخازن Persistence المعتمدة.
- **عدم وجود محرك مركزي متشابك**: كل محرك يحتفظ باستقلاليته الوظيفية ويعمل حتى عند غياب المحركات الأخرى.
- **تمريرة واحدة للعادة والتعافي**: `HabitRecoveryCoordinator` يمنع تكرار `HabitSmartEngine.analyze` داخل المحركات المستهلكة.
