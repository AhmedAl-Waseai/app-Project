# Personal OS — Phase 1C-D: Weekly Review Intelligence

## 1. نطاق المرحلة وما تم إنجازه
- **الملف الجديد**: [`Features/Analytics/WeeklyReviewEngine.swift`](Features/Analytics/WeeklyReviewEngine.swift) (مسجل في `app Project.xcodeproj/project.xcproj` ضمن هدف `app Project/compile-sources`).
- **الاختبارات المضافة**: 18 اختبار XCTest (`testPhase1CD_*`) في [`Tests/PersonalOSTests/UnifiedSystemIntegrationTests.swift`](Tests/PersonalOSTests/UnifiedSystemIntegrationTests.swift).
- **الحدود المعتمدة**: محرك قراءة فقط (Read-Only) حتمي وقابل للتفسير، دون تعديل `AppSchema`، ودون إنشاء مخازن موازية، ودون تعديل واجهات المستخدم أو الـ Navigation، ودون تعديل قواعد الـ XP أو الـ Streak.

---

## 2. إعادة استخدام المحركات والبيانات القائمة
يعمل `WeeklyReviewEngine` كطبقة تنسيق تحليلية فوق المحركات المعتمدة دون إعادة تنفيذ منطقها:
1. **`ActivityProgressEngine` (`ActivityLedgerPersistence` و`ActivityHistoryAggregator`)**: لقراءة الإحصاءات التاريخية من مصادر الحقيقة الأصلية (SSOT) وتجميع الأحداث الفريدة مع منع التكرار عبر `eventKey`.
2. **`HabitSmartEngine`**: لتحديد جدولة العادات (يومي، أيام محددة، أسبوعي مرن)، وحساب الالتزام واتجاه التطور.
3. **`HabitRecoveryEngine`**: لرصد حالات التعافي، والتمييز بين يوم الراحة/التوقف المؤقت والانقطاع الفعلي، ورصد العودة بعد الانقطاع.
4. **`GoalIntelligenceEngine`**: لتقييم الأهداف النشطة والمكتملة والمتعثرة/المتوقفة والمراحل القادمة والمهام المتأخرة، مع الفصل التام بين إنجاز المهام الداعمة وإكمال الهدف نفسه.
5. **`SleepAnalyticsService` و`SleepCalculationService`**: لحساب متوسط مدة النوم ودرجة الانتظام الدائري عند توفر سجلات نوم.
6. **`WellbeingIntelligenceEngine` و`LibraryPersistence` و`AdhkarHistoryStore`**: لحساب دقائق وجلسات التركيز، والقراءة الفعلية للكتب غير المحذوفة، وجلسات الأذكار.

---

## 3. بنية التقرير (`WeeklyReviewReport`)

### A. نظرة عامة على الأسبوع (`WeekOverview`)
- تحديد بداية ونهاية الأسبوع (`weekStart`, `weekEnd`) مع احترام `calendar.firstWeekday`.
- دعم الأسبوع المكتمل، والأسبوع الجزئي (`isPartialWeek`, `effectiveEndDay`, `elapsedDays`)، ومراجعة أي أسبوع ماضٍ عبر `analyze(startDay:endDay:...)`.
- حساب `activeDaysCount` عبر جميع المصادر، وملخص الإنجاز، وإجمالي دقائق التركيز (يُعاد `nil` عند عدم وجود جلسات تركيز).

### B. مراجعة العادات (`HabitReviewSection`)
- تصنيف العادات إلى: منتظمة (`consistentHabits`)، متراجعة (`decliningHabits`)، وعائدة/متعافية (`recoveredHabits`).
- احترام أيام الراحة والتوقف المؤقت (`Habit+Pause`) وأهداف العادات الأسبوعية المرنة (`flexibleWeekly`).

### C. مراجعة الأهداف (`GoalReviewSection`)
- تصنيف الأهداف إلى: متقدمة (`progressingGoals`)، معرّضة للخطر (`atRiskGoals`)، ومتوقفة/متجاوزة للموعد (`stalledOrOverdueGoals`).
- إبراز المراحل القادمة (`upcomingMilestones`) وعدد المهام المتأخرة، دون احتساب إنجاز المهام كإكمال مباشر للهدف.

### D. مراجعة الإنتاجية (`ProductivityReviewSection`)
- عدد ودقائق جلسات التركيز، التوزيع اليومي للنشاط (`dailyDistribution`)، الأنشطة الأكثر تكراراً (`topRepeatedActivities`)، والمهام المكتملة مقابل المتأخرة.

### E. التعافي والتوازن (`RecoveryAndBalanceSection`)
- رصد حلقات الانقطاع والعودة، ليالي النوم المسجلة ومتوسط المدة والانتظام (عند توفر البيانات)، ومؤشرات الضغط الواقعية فقط دون أي استنتاجات طبية أو نفسية.

### F. الاستنتاجات والتوصيات (`WeeklyInsightsSection` & `WeeklyRecommendation`)
- استنتاجات الأسبوع: أفضل تقدم، أكبر عائق ظاهر، النمط المتكرر، وفرصة التحسين.
- **التوصيات**: بحد أقصى **3 توصيات**، بحد أقصى توصية واحدة ذات أولوية أولى (`primary`)، وكل توصية مدعومة بالسبب والدليل ومستوى الثقة وأساس التقييم (`observedFact` أو `heuristicEstimate`)، واختيارية (`isOptionalRecommendation = true`) لا تُطبّق تلقائياً.

---

## 4. حارس مقارنة الأسابيع (`WeekOverWeekComparison`)
- يمنع مقارنة فترات غير متكافئة زمنياً (مثل مقارنة أسبوع جزئي في بدايته < 3 أيام بأسبوع كامل 7 أيام، أو مقارنة فترتين مختلفتين في عدد الأيام عند تمرير `previousStart`/`previousEnd`).
- عند مقارنة أسبوع جزئي (>= 3 أيام) بالأسبوع السابق، تتم المقارنة مع نفس عدد الأيام المنقضية من بداية الأسبوع السابق لضمان تكافؤ القياس.
- يمنع المقارنة عند خلو الأسبوع السابق من البيانات (`isComparable = false`).

---

## 5. التحقق التنفيذي والاختبارات
- تم فحص البناء النحوي عبر `swiftc -parse` لجميع الملفات الجديدة والمعدّلة بنجاح (`exit_code: 0`).
- نظراً لأن بيئة سطر الأوامر مضبوطة على `CommandLineTools` (`xcode-select -p` -> `/Library/Developer/CommandLineTools`)، لم يتم تشغيل `xcodebuild test` من الطرفية؛ يجب تشغيل `Cmd + U` في Xcode للتحقق الفعلي من اختبارات `testPhase1CD_*`.
