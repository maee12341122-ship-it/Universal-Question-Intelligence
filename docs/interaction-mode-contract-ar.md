# عقد أنماط التفاعل والمحركات — UQI

**المصدر التشغيلي:** قراءة حية من `uqi.game_engine_catalog` في مشروع UQI بتاريخ 2027-01-02.

## المحركات المسجلة

### العبقري الصغير — 11 محركاً

| المحرك | interaction mode | حالة واجهة UQI في فرع التطوير |
|---|---|---|
| choice | multiple_choice | مدعوم |
| arithmetic | short_answer | مدعوم |
| deduction | logic_puzzle | مدعوم كنص استدلال |
| matching | matching | نموذج مطابقة أولي |
| sequence | sequence | ترتيب بالسحب |
| pattern | sequence | ترتيب بالسحب؛ يلزم payload واضح |
| word | word_order | ترتيب بالسحب |
| memory | matching | محجوب حتى واجهة ذاكرة مخصصة |
| ordering | matching | محجوب حتى تصحيح/تنفيذ دلالات الترتيب |
| maze | logic_puzzle | محجوب حتى واجهة متاهة مخصصة |
| spatial | logic_puzzle | محجوب حتى واجهة مكانية مخصصة |

الواجهة تتحقق من `bundle.engine` قبل عرض المرحلة؛ المحرك غير المدعوم لا يُعرض كحقل نصي عادي.

### عالم العبقري — 17 محركاً

| المحرك | interaction mode |
|---|---|
| picture_word | word_order |
| letter_grid | word_order |
| crossword | word_order |
| proverb | short_answer |
| treasure | logic_puzzle |
| password | short_answer |
| memory_match | matching |
| visual_pattern | sequence |
| quick_choice | multiple_choice |
| logic_riddle | logic_puzzle |
| maze_path | logic_puzzle |
| odd_one_out | multiple_choice |
| picture_logic | logic_puzzle |
| connect_pairs | matching |
| common_link | logic_puzzle |
| multi_select | logic_puzzle |
| sequence_order | sequence |

لم يتم تعديل تطبيق عالم العبقري بعد؛ لا تعتبر هذه القائمة دليلاً على أن جميع هذه المحركات مدعومة في واجهة التطبيق الحالية.

## عقد payload

### المطابقة

`questionPayload` يحتوي:
- `interactionMode: "matching"`
- `leftItems`: قائمة معرفات ونصوص.
- `rightItems`: قائمة معرفات ونصوص مساوية في العدد، ومعرفات فريدة.
- لا يحتوي الحل أو `isCorrect` أو أي مفتاح إجابة.

الإجابة المعيارية في `correctAnswer` تبقى في قاعدة البيانات، بصيغة ثابتة مثل `leftA=right2,leftB=right1`. لا يرسل التطبيق مفتاح الإجابة إلى اللاعب.

### الترتيب والتسلسل

`questionPayload` يحتوي:
- `interactionMode: "sequence"` أو `"word_order"`.
- `items`: معرفات ونصوص فريدة، مرتبة عشوائياً عند التأليف.

الإجابة المعيارية في `correctAnswer` هي تسلسل المعرفات، ولا تظهر في payload.

## قواعد الخادم

- `uqi_get_stage_bundle` يعيد `engine` و`engineMode` على مستوى المرحلة، و`interactionMode` لكل سؤال.
- مكتبة Flutter المشتركة تحلل هذه الحقول.
- ترحيل 017 يتحقق من توافق payload مع نمط المرحلة قبل إدخال التعيين، ويرفض أي مفاتيح إجابة في payload.
- لا يُسمح بتعيين سؤال MCQ إلى محرك ترتيب أو مطابقة، ولا سؤال نصي إلى محرك اختيار متعدد.
- يجب أن تكون هناك اختبارات للعرض والإجابة والخطأ وإعادة المحاولة لكل محرك قبل تفعيله.

## ما لا يزال محجوباً

الذاكرة، المتاهة، الألغاز المكانية، الشبكات الحرفية، الكلمات المتقاطعة، الصور المنطقية، multi-select، والأنماط البصرية تحتاج UI/evaluator مخصصاً. لا يكفي تغيير اسم `engine_code` أو `interaction_mode` لتفعيلها.
