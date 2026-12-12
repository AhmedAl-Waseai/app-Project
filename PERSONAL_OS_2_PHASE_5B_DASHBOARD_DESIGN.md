# Personal OS 2 — Phase 5B: Dashboard Design (`Calm Oasis Studio`)

## 1. فلسفة التصميم
تمت إعادة تصميم `DashboardView` لتصبح **مركز القيادة اليومي الهادئ** الذي يجيب بسرعة عن الأسئلة الستة:
1. كيف يسير يومي؟ (الترويسة + حالة اليوم التكيفية + مقاييس التقدم المنفصلة).
2. ما أهم شيء ينبغي أن أفعله الآن؟ (`PrimaryRecommendationCard` — توصية أساسية واحدة فقط).
3. ما الذي يحتاج انتباهي؟ (`DashboardPrioritiesCard` — أهم 3 أولويات).
4. ما الذي أنجزته حتى الآن؟ (حلقة/أشرطة التقدم المنفصلة للعادات والمهام والخطة).
5. كيف تسير أهدافي وعاداتي ونومي وماليتي؟ (لمحات ذكية قابلة للفتح والوصول المباشر).
6. ما الخطوة التالية المناسبة لي؟ (تخفيف الحمل في اليوم المزدحم أو ختام اليوم الهادئ + Quick Actions).

## 2. المناطق الأربع الأساسية
1. **Daily Header & Today Overview** (`DashboardHeaderView.swift`):
   - التاريخ الهجري/الميلادي حسب لغة التطبيق، التحية الزمنية، شارة الحالة التكيفية (`DashboardAdaptiveState`)، وشارة السلسلة/XP.
   - فصل كامل لمقاييس التقدم (`HabitProgress`، `TaskProgress`، `PlannedProgress`) دون دمج مضلل.
   - شريط Quick Actions يدعم: مهمة، عادة، هدف، مالية، ومعرفة/ملاحظة.
2. **Primary Recommendation** (`PrimaryRecommendationCard.swift`):
   - توصية أساسية واحدة فقط من `RecommendationAggregator` مع عرض الدليل (`evidence`)، التمييز بين الحقيقة المرصودة (`observedFact`) والتقدير الذكي (`heuristicEstimate`)، وزر تجاهل لليوم (`onDismiss`).
   - عند عدم وجود توصية مؤهلة، تظهر بطاقة استقرار هادئة دون اصطناع توصيات.
3. **Daily Priorities** (`DashboardPrioritiesCard.swift`):
   - أهم 3 أولويات فقط لليوم، مع منع تكرار عنصر التوصية الأساسية، وإكمال بلمسة واحدة.
4. **Progress & Quick Glimpses** (`DashboardProgressGlimpses.swift`):
   - **تقدّم الهدف (`DashboardGoalGlimpseCard`)**: فصل التقدم المباشر عن إشارات الدعم (المهام المساندة وعادات التعافي).
   - **النوم والتعافي (`DashboardSleepGlimpseCard`)**: يظهر فقط عند توفر سجلات أو جدول نوم.
   - **المالية (`DashboardFinanceGlimpseCard`)**: يحترم `financePrivacyLockEnabled` و`financeHideAmounts`.
   - **الوصول للمساحات (`Spaces & Insights`)**: اختصارات مباشرة إلى المخطط والعادات والتحليلات والمكتبة.

## 3. التمايز بين iPhone وmacOS
- **iPhone**: تخطيط عمودي من 4 مناطق واضحة، مريح للمس، متوافق مع شريط التبويبات السفلي وزر Quick Capture في `AppShell` دون تكرار زر `+` عائم.
- **macOS**: تخطيط Studio ثنائي الأعمدة يستثمر العرض الأفقي مع `MacInspectorShell` للمعاينة السريعة عند تحديد أي أولوية أو توصية، مع إمكانية الإغلاق الفوري للمعاين.
- **الثيمات والوصولية**: متوافق مع `Classic` و`Frost` و`Aurora`، الوضع الفاتح والداكن، و`RTL` و`Dynamic Type`.
