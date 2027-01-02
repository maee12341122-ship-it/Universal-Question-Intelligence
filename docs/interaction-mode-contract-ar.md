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

## عقد التلميحات التفاعلية

التلميح المعروض للاعب ليس فقرة نصية؛ يعيد RPC `uqi_get_question_hint` حقل `hintPayload` مع نص داخلي للمراجعة فقط. واجهة اللعبة تطبق إجراءً مرئياً من قائمة مسموحة، ولا تعرض `hintText` بوصفه الحل.

الإجراءات الحالية:

| الإجراء | الأنماط | الحقول | أثر الواجهة |
|---|---|---|---|
| `eliminate_options` | `multiple_choice` | `optionOrders: [..]` | يحذف الخيارات المحددة من العرض، ولا يسمح بحذف جميع الخيارات. |
| `highlight_items` | `sequence`, `word_order`, `matching` | `itemIds: [..]` | يميز العناصر المحددة داخل اللوحة. |
| `restrict_matching_candidates` | `matching` | `leftId`, `allowedRightIds: [..]` | يضيق القائمة المنسدلة للمطابقة المحددة. |

مثال على تلميح اختيار متعدد:

```json
{
  "order": 1,
  "text": "ملاحظة تحريرية للمراجع، لا تعرض كنص للاعب.",
  "payload": {
    "action": "eliminate_options",
    "optionOrders": [2]
  }
}
```

مثال على تلميح مطابقة:

```json
{
  "order": 2,
  "text": "ملاحظة تحريرية للمراجع، لا تعرض كنص للاعب.",
  "payload": {
    "action": "restrict_matching_candidates",
    "leftId": "two",
    "allowedRightIds": ["four", "sixteen"]
  }
}
```

### ضمانات سلامة

- ترتيب التلميحات 1 ثم 2 ثم 3 محفوظ في تذكرة السؤال على الخادم.
- لا تقبل الواجهة إلا أسماء إجراءات allow-list والحقول الخاصة بكل إجراء.
- كل معرف في payload يجب أن يوجد في عناصر السؤال العامة أو أرقام خياراته.
- لا يسمح بـ `answer`, `correctAnswer`, `solution`, `isCorrect`, `correctOption` أو ما يماثلها داخل payload، بما في ذلك الكائنات المتداخلة.
- يحظر إجراء حذف جميع الخيارات أو تضييق المطابقة إلى قائمة فارغة.
- لا يُعد وجود payload صحيحاً دليلاً على جودة التلميح التعليمية؛ يلزم التأكد يدوياً أن التلميح الأول لا يكشف الإجابة، وأن الثاني أضيق، والثالث أقوى دون تسريب مفتاح الإجابة.
- المحركات التي لا تملك إجراءً مرئياً مناسباً لا تعرض التلميح كنص بديل؛ تبقى غير مؤهلة للنشر حتى يضاف لها إجراء واختبار واجهة مخصصان.

مدقق دفعات المؤلفين يفرض وجود payload صالح لكل تلميح. وتتحقق اختبارات Flutter من رفض الإجراء المجهول، والمعرف غير الموجود، وتسريب مفاتيح الحل.

## ما لا يزال محجوباً

الذاكرة، المتاهة، الألغاز المكانية، الشبكات الحرفية، الكلمات المتقاطعة، الصور المنطقية، multi-select، والأنماط البصرية تحتاج UI/evaluator مخصصاً. لا يكفي تغيير اسم `engine_code` أو `interaction_mode` لتفعيلها.
