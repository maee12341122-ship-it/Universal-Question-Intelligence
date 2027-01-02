import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'question_batch_input.dart';

const uqiSupabaseUrl = String.fromEnvironment(
  'UQI_SUPABASE_URL',
  defaultValue: 'https://tvcxlktwbfcprbiyvink.supabase.co',
);
const uqiPublishableKey = String.fromEnvironment(
  'UQI_SUPABASE_PUBLISHABLE_KEY',
  defaultValue: 'sb_publishable_cqPrRDVATeYXdu57-hIV1Q_b5Tw3usy',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: uqiSupabaseUrl, publishableKey: uqiPublishableKey);
  runApp(UqiAdminApp(client: Supabase.instance.client));
}

class UqiAdminApp extends StatelessWidget {
  const UqiAdminApp({super.key, required this.client});
  final SupabaseClient client;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'UQI | إدارة بنك الأسئلة',
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2457A6)),
      scaffoldBackgroundColor: const Color(0xFFF4F6FA),
      cardTheme: CardThemeData(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xFFE5EAF1)),
        ),
      ),
    ),
    home: UqiAdminPage(client: client),
  );
}

class UqiAdminPage extends StatefulWidget {
  const UqiAdminPage({super.key, required this.client});
  final SupabaseClient client;

  @override
  State<UqiAdminPage> createState() => _UqiAdminPageState();
}

class _UqiAdminPageState extends State<UqiAdminPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _notice;
  String? _lastDraftId;
  String? _lastApprovedQuestionId;
  String _assignmentGameCode = 'world_alabqari';
  final _stageNumberController = TextEditingController();
  final _draftJson = TextEditingController(text: _draftTemplate);

  static const _draftTemplate = '''{
  "category": "science",
  "questionType": "multiple_choice",
  "difficulty": 1,
  "language": "ar",
  "questionText": "اكتب نص السؤال الحقيقي هنا",
  "correctAnswer": "اكتب الإجابة الصحيحة",
  "explanation": "اكتب شرحاً يوضح سبب صحة الإجابة.",
  "targetAudience": "children",
  "contentSafetyStatus": "unreviewed",
  "isSensitive": false,
  "ageMin": 6,
  "ageMax": 8,
  "contentTheme": "plants",
  "curriculumTag": "plant_basics",
  "questionPayload": {
    "learningObjective": "اكتب الهدف التعليمي المحدد",
    "skill": "اكتب المهارة التي يتدرب عليها الطفل",
    "ageBand": "6-8",
    "cognitiveProcess": "فهم",
    "misconceptionTargeted": "اكتب الفكرة الخاطئة التي يعالجها السؤال"
  },
  "options": [
    {"order": 1, "text": "الخيار الأول", "isCorrect": true},
    {"order": 2, "text": "الخيار الثاني", "isCorrect": false},
    {"order": 3, "text": "الخيار الثالث", "isCorrect": false},
    {"order": 4, "text": "الخيار الرابع", "isCorrect": false}
  ],
  "hints": [
    {"order": 1, "text": "تلميح توجيهي لا يكشف الإجابة"},
    {"order": 2, "text": "تلميح يوضح علاقة أو يضيّق الاحتمالات"},
    {"order": 3, "text": "قرينة أقوى دون ذكر الإجابة"}
  ],
  "sources": [
    {
      "title": "اسم المصدر الحقيقي",
      "url": "",
      "publisher": "الجهة الناشرة",
      "type": "official",
      "evidenceExcerpt": "ضع مقتطفاً محدداً من المصدر يثبت المعلومة"
    }
  ],
  "difficultyAssessment": {
    "reasoningSteps": 1,
    "rationale": "اشرح لماذا يناسب السؤال مستوى الصعوبة المحدد."
  }
}''';
  Map<String, dynamic>? _overview;
  List<Map<String, dynamic>> _queue = [];
  List<Map<String, dynamic>> _safetyQueue = [];
  List<Map<String, dynamic>> _games = [];
  bool _isSafetyReviewer = false;

  bool get _signedIn => widget.client.auth.currentUser != null;

  @override
  void initState() {
    super.initState();
    if (_signedIn) _loadDashboard();
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _draftJson.dispose();
    _stageNumberController.dispose();
    super.dispose();
  }

  Map<String, dynamic> _asMap(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return <String, dynamic>{};
  }

  List<Map<String, dynamic>> _asList(Object? value) {
    if (value is! List) return [];
    return value.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> _login() async {
    setState(() { _busy = true; _error = null; });
    try {
      await widget.client.auth.signInWithPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
      _password.clear();
      await _loadDashboard();
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تسجيل الدخول أو تحميل لوحة الإدارة: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _logout() async {
    await widget.client.auth.signOut();
    if (!mounted) return;
    setState(() { _overview = null; _queue = []; _safetyQueue = []; _games = []; _isSafetyReviewer = false; _error = null; });
  }

  Future<void> _loadDashboard() async {
    setState(() { _busy = true; _error = null; });
    try {
      final results = await Future.wait([
        widget.client.rpc('uqi_admin_overview'),
        widget.client.rpc('uqi_admin_review_queue'),
        widget.client.rpc('uqi_admin_stage_plan'),
      ]);
      List<Map<String, dynamic>> safetyQueue = [];
      var isSafetyReviewer = false;
      try {
        safetyQueue = _asList(
          await widget.client.rpc('uqi_admin_child_safety_queue'),
        );
        isSafetyReviewer = true;
      } on PostgrestException catch (e) {
        if (!e.message.contains('child_safety_reviewer_required')) rethrow;
      }
      if (!mounted) return;
      setState(() {
        _overview = _asMap(results[0]);
        _queue = _asList(results[1]);
        _games = _asList(results[2]);
        _safetyQueue = safetyQueue;
        _isSafetyReviewer = isSafetyReviewer;
      });
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تحديث لوحة الإدارة: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createDraft() async {
    setState(() { _busy = true; _error = null; _notice = null; });
    try {
      final decoded = parseQuestionDraftInput(_draftJson.text);
      final validationErrors = validateQuestionDraftInput(decoded);
      if (validationErrors.isNotEmpty) {
        throw FormatException(validationErrors.join('\\n'));
      }
      if (decoded is List) {
        final result = _asMap(await widget.client.rpc(
          'uqi_admin_create_question_batch',
          params: {'p_payload': decoded},
        ));
        final created = (result['created'] as num?)?.toInt() ?? 0;
        final failed = (result['failed'] as num?)?.toInt() ?? 0;
        final rows = _asList(result['results']);
        String? lastId;
        for (final row in rows.reversed) {
          final item = _asMap(row['result']);
          final id = item['questionId']?.toString();
          if (row['success'] == true && id != null) {
            lastId = id;
            break;
          }
        }
        if (!mounted) return;
        setState(() {
          _lastDraftId = lastId;
          _notice = 'اكتمل الاستيراد: $created مسودة، وفشل $failed. '
              'الحد الأقصى للدفعة الواحدة 50 سؤالاً.';
          if (failed > 0) {
            _error = rows
                .where((row) => row['success'] != true)
                .map((row) => 'عنصر ${row['index']}: ${row['error']}')
                .join(' · ');
          }
        });
      } else if (decoded is Map) {
        final result = _asMap(await widget.client.rpc(
          'uqi_admin_create_question',
          params: {'p_payload': Map<String, dynamic>.from(decoded)},
        ));
        final id = result['questionId']?.toString();
        if (!mounted) return;
        setState(() {
          _lastDraftId = id;
          _notice = id == null ? 'تم تنفيذ الطلب.' : 'تم إنشاء المسودة: $id';
        });
      } else {
        throw const FormatException('يجب أن يكون JSON كائناً أو قائمة أسئلة.');
      }
    } on FormatException catch (e) {
      if (mounted) setState(() => _error = 'صيغة JSON غير صحيحة: ${e.message}');
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر إنشاء المسودة: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _queueDraft() async {
    final id = _lastDraftId;
    if (id == null) return;
    setState(() { _busy = true; _error = null; _notice = null; });
    try {
      final result = _asMap(await widget.client.rpc(
        'uqi_admin_queue_question',
        params: {'p_question_id': id},
      ));
      if (result['queued'] == true) {
        setState(() => _notice = 'أُرسلت المسودة إلى طابور المراجعة.');
        await _loadDashboard();
      } else {
        final errors = result['errors'];
        setState(() => _error = 'لم تجتز المسودة الفحوص: $errors');
      }
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر إرسال المسودة: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reviewChildSafety(Map<String, dynamic> question) async {
    final id = question['id']?.toString();
    if (id == null || id.isEmpty) return;
    final notes = TextEditingController();
    String decision = 'approve';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('مراجعة سلامة الأطفال'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('راجع العمر واللغة والسياق، وخلو المحتوى من العنف أو الإيذاء أو التمييز أو البيانات الشخصية أو الإرشادات الخطرة. لا تعتمد سؤالاً لم تفحصه.'),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: decision,
                  decoration: const InputDecoration(labelText: 'القرار'),
                  items: const [
                    DropdownMenuItem(value: 'approve', child: Text('مناسب للأطفال')),
                    DropdownMenuItem(value: 'block', child: Text('حظر المحتوى')),
                  ],
                  onChanged: (value) => setDialogState(() => decision = value ?? 'approve'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notes,
                  minLines: 3,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'ملاحظات المراجع (20 حرفاً على الأقل)',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => setDialogState(() {}),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
            FilledButton(
              onPressed: notes.text.trim().length >= 20
                  ? () => Navigator.pop(dialogContext, true)
                  : null,
              child: const Text('تسجيل مراجعة السلامة'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) {
      notes.dispose();
      return;
    }

    setState(() { _busy = true; _error = null; _notice = null; });
    try {
      final result = _asMap(await widget.client.rpc(
        'uqi_admin_review_child_safety',
        params: {
          'p_question_id': id,
          'p_decision': decision,
          'p_notes': notes.text.trim(),
        },
      ));
      if (mounted) {
        setState(() => _notice = 'سُجلت مراجعة سلامة الأطفال: ${result['contentSafetyStatus'] ?? decision}.');
      }
      await _loadDashboard();
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تسجيل مراجعة السلامة: $e');
    } finally {
      notes.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyQuestion(Map<String, dynamic> question) async {
    final id = question['id']?.toString();
    if (id == null || id.isEmpty) return;

    final confidenceController = TextEditingController();
    final notesController = TextEditingController();
    final checks = <String, bool>{
      'independentlySolved': false,
      'sourceSupportsAnswer': false,
      'optionsChecked': false,
      'hintsProgressive': false,
      'ageAndSafetyChecked': false,
      'difficultyChecked': false,
    };
    var verdict = 'uncertain';

    final verification = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final confidence = double.tryParse(confidenceController.text.trim());
          final notes = notesController.text.trim();
          final allChecksComplete = checks.values.every((value) => value);
          final canSubmit = confidence != null &&
              confidence >= 0 && confidence <= 1 &&
              notes.length >= 20 &&
              (verdict != 'pass' ||
                  (confidence >= 0.90 && allChecksComplete));

          Widget checkItem(String key, String label) => CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            value: checks[key],
            title: Text(label),
            onChanged: (value) =>
                setDialogState(() => checks[key] = value ?? false),
          );

          return AlertDialog(
            title: const Text('تسجيل تحقق مستقل'),
            content: SizedBox(
              width: 520,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'لا تسجل نتيجة إلا بعد حل السؤال بنفسك وفتح المصدر ومراجعة التلميحات والعمر. '
                      'هذا إقرار مراجع بشري مؤهل، وليس نتيجة ذكاء اصطناعي أو قيمة افتراضية.',
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: verdict,
                      decoration: const InputDecoration(
                        labelText: 'نتيجة التحقق',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'pass', child: Text('اجتاز التحقق')),
                        DropdownMenuItem(value: 'uncertain', child: Text('غير محسوم')),
                        DropdownMenuItem(value: 'fail', child: Text('فشل التحقق')),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => verdict = value);
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    checkItem('independentlySolved', 'حللت السؤال دون النظر إلى الإجابة المسجلة.'),
                    checkItem('sourceSupportsAnswer', 'فتحت المصدر وتأكدت أنه يدعم الإجابة والشرح.'),
                    checkItem('optionsChecked', 'راجعت الخيارات وتأكدت من وجود إجابة صحيحة واحدة.'),
                    checkItem('hintsProgressive', 'راجعت تدرج التلميحات ولم أجد تسريباً للإجابة.'),
                    checkItem('ageAndSafetyChecked', 'راجعت العمر واللغة وسلامة المحتوى.'),
                    checkItem('difficultyChecked', 'راجعت الصعوبة وعدد خطوات التفكير.'),
                    const SizedBox(height: 8),
                    TextField(
                      controller: confidenceController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'درجة الثقة التي تقدرها بنفسك (0.00 إلى 1.00)',
                        helperText: 'اكتب تقديرك الحقيقي بعد الفحص؛ لا توجد قيمة افتراضية.',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: notesController,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'ملاحظات وأدلة التحقق (20 حرفاً على الأقل)',
                        helperText: 'اذكر ما راجعته أو سبب عدم اليقين/الرفض.',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    if (verdict == 'pass' && !allChecksComplete)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'لا يمكن تسجيل اجتياز التحقق قبل إكمال جميع الفحوص.',
                          style: TextStyle(color: Colors.red),
                        ),
                      ),
                    if (verdict == 'pass' && confidence != null && confidence < 0.90)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'اجتياز التحقق يحتاج ثقة بشرية مقدرة لا تقل عن 0.90.',
                          style: TextStyle(color: Colors.red),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: canSubmit
                    ? () => Navigator.of(dialogContext).pop({
                        'verdict': verdict,
                        'confidence': confidence,
                        'findings': {
                          'method': 'qualified_human_independent_checklist',
                          // Exact keys consumed by migration 017.
                          'answerChecked':
                              checks['independentlySolved']! && checks['optionsChecked']!,
                          'sourceChecked': checks['sourceSupportsAnswer']!,
                          'hintsChecked': checks['hintsProgressive']!,
                          'difficultyChecked': checks['difficultyChecked']!,
                          'ageAndSafetyChecked': checks['ageAndSafetyChecked']!,
                          'reviewNotes': notes,
                        },
                      })
                    : null,
                child: const Text('تسجيل نتيجة التحقق'),
              ),
            ],
          );
        },
      ),
    );

    confidenceController.dispose();
    notesController.dispose();
    if (verification == null) return;

    setState(() { _busy = true; _error = null; _notice = null; });
    try {
      await widget.client.rpc(
        'uqi_admin_record_verification',
        params: {
          'p_question_id': id,
          'p_verdict': verification['verdict'],
          'p_confidence': verification['confidence'],
          'p_findings': verification['findings'],
        },
      );
      if (mounted) {
        setState(() => _notice =
            'سُجلت نتيجة التحقق البشري. يجب أن يعتمد السؤال مراجع مؤهل آخر غير المتحقق.');
      }
      await _loadDashboard();
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تسجيل التحقق: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _review(Map<String, dynamic> question, String decision) async {
    final id = question['id']?.toString();
    if (id == null || id.isEmpty) return;

    final notes = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final ready = notes.text.trim().length >= 20;
          final title = decision == 'approve'
              ? 'اعتماد السؤال بعد المراجعة'
              : decision == 'reject'
                  ? 'رفض السؤال'
                  : 'طلب تعديل السؤال';
          final action = decision == 'approve'
              ? 'تسجيل الاعتماد'
              : decision == 'reject'
                  ? 'تسجيل الرفض'
                  : 'تسجيل طلب التعديل';
          return AlertDialog(
            title: Text(title),
            content: SizedBox(
              width: 480,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'اكتب ملاحظات المراجعة والأدلة التي بنيت عليها القرار. '
                    'يشترط 20 حرفاً على الأقل، ولا تعتمد سؤالاً لم تفحصه بنفسك.',
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notes,
                    minLines: 3,
                    maxLines: 6,
                    decoration: const InputDecoration(
                      labelText: 'ملاحظات المراجع (20 حرفاً على الأقل)',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: ready
                    ? () => Navigator.of(dialogContext).pop(true)
                    : null,
                child: Text(action),
              ),
            ],
          );
        },
      ),
    );
    if (confirmed != true) {
      notes.dispose();
      return;
    }

    setState(() { _busy = true; _error = null; });
    try {
      final result = _asMap(await widget.client.rpc('uqi_review_question', params: {
        'p_question_id': id,
        'p_decision': decision,
        'p_notes': notes.text.trim(),
      }));
      if (decision == 'approve' && mounted) {
        setState(() {
          _lastApprovedQuestionId = id;
          _notice = result['publication']?['published'] == true
              ? 'اعتمد السؤال. يمكنك الآن تعيينه إلى مرحلة.'
              : 'سُجل قرار الاعتماد، لكن بوابة النشر أعادت: ${result['publication']}';
        });
      }
      await _loadDashboard();
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر حفظ المراجعة: $e');
    } finally {
      notes.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _assignApprovedQuestion() async {
    final id = _lastApprovedQuestionId;
    final stageNumber = int.tryParse(_stageNumberController.text.trim());
    if (id == null || stageNumber == null || stageNumber < 1 || stageNumber > 5000) {
      setState(() => _error = 'اختر سؤالاً معتمداً وأدخل رقم مرحلة بين 1 و5000.');
      return;
    }
    setState(() { _busy = true; _error = null; _notice = null; });
    try {
      final result = _asMap(await widget.client.rpc(
        'uqi_admin_assign_question_by_number',
        params: {
          'p_game_code': _assignmentGameCode,
          'p_stage_number': stageNumber,
          'p_question_id': id,
          'p_slot_order': 1,
        },
      ));
      if (mounted) {
        setState(() => _notice =
            'تم تعيين السؤال إلى المرحلة $stageNumber بمحرك ${result['engine']} (${result['engineMode']}).');
      }
      await _loadDashboard();
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر تعيين السؤال: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _publishAssignedStage() async {
    final stageNumber = int.tryParse(_stageNumberController.text.trim());
    if (stageNumber == null || stageNumber < 1 || stageNumber > 5000) {
      setState(() => _error = 'أدخل رقم مرحلة صحيحاً.');
      return;
    }
    setState(() { _busy = true; _error = null; _notice = null; });
    try {
      final result = _asMap(await widget.client.rpc(
        'uqi_publish_stage_by_number',
        params: {
          'p_game_code': _assignmentGameCode,
          'p_stage_number': stageNumber,
        },
      ));
      if (mounted) {
        setState(() => _notice = result['published'] == true
            ? 'تم نشر المرحلة $stageNumber.'
            : 'لم تُنشر المرحلة: ${result['errors']}');
      }
      await _loadDashboard();
    } on PostgrestException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'تعذر نشر المرحلة: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('UQI · مركز ذكاء الأسئلة'),
          actions: [
            if (_signedIn) ...[
              IconButton(
                tooltip: 'تحديث',
                onPressed: _busy ? null : _loadDashboard,
                icon: const Icon(Icons.refresh),
              ),
              TextButton(onPressed: _logout, child: const Text('خروج')),
            ],
            const SizedBox(width: 12),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1440),
            child: _signedIn ? _dashboard(width) : _loginPanel(),
          ),
        ),
      ),
    );
  }

  Widget _loginPanel() => Padding(
    padding: const EdgeInsets.all(24),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.psychology_alt, size: 52),
              const SizedBox(height: 12),
              Text('دخول المراجع والإدارة',
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center),
              const SizedBox(height: 20),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'البريد الإلكتروني', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'كلمة المرور', border: OutlineInputBorder()),
                onSubmitted: (_) => _busy ? null : _login(),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                _errorBanner(_error!),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : _login,
                child: Text(_busy ? 'جارٍ الاتصال...' : 'تسجيل الدخول'),
              ),
              const SizedBox(height: 12),
              const Text('يلزم حساب Supabase Auth وملف مراجع مؤهل في قاعدة بيانات UQI.',
                textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _dashboard(double width) => ListView(
    padding: const EdgeInsets.all(18),
    children: [
      if (_error != null) _errorBanner(_error!),
      if (_notice != null) _noticeBanner(_notice!),
      if (_busy) const LinearProgressIndicator(),
      _authoringPanel(),
      if (_isSafetyReviewer) ...[
        const SizedBox(height: 18),
        _safetyReviewQueue(),
      ],
      const SizedBox(height: 18),
      _metrics(width),
      const SizedBox(height: 18),
      _gamesPanel(),
      const SizedBox(height: 18),
      _stageAssignmentPanel(),
      const SizedBox(height: 18),
      _reviewQueue(),
      const SizedBox(height: 28),
    ],
  );

  Widget _authoringPanel() => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('إنشاء مسودة سؤال', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          const Text(
            'أدخل سؤالاً واحداً ككائن JSON أو دفعة حتى 50 سؤالاً كمصفوفة. يجب أن يحتوي كل سؤال على خياراته وتلميحاته ومصدره وتقييم صعوبته. '
            'المسودة لا تصبح منشورة تلقائياً.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _draftJson,
            minLines: 12,
            maxLines: 24,
            keyboardType: TextInputType.multiline,
            decoration: const InputDecoration(
              labelText: 'Question JSON',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _busy ? null : _createDraft,
                icon: const Icon(Icons.save_outlined),
                label: const Text('إنشاء المسودة'),
              ),
              OutlinedButton.icon(
                onPressed: _busy || _lastDraftId == null ? null : _queueDraft,
                icon: const Icon(Icons.send_outlined),
                label: const Text('إرسال للمراجعة'),
              ),
            ],
          ),
          if (_lastDraftId != null)
            SelectableText('آخر مسودة: $_lastDraftId'),
        ],
      ),
    ),
  );

  Widget _safetyReviewQueue() => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('طابور سلامة الأطفال قبل المراجعة العامة',
            style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          const Text('تظهر هنا المسودات الموجهة للأطفال أو العائلة قبل إرسالها إلى طابور مراجعة المجال. لا تنتقل إلى المراجعة العامة حتى تعتمد سلامتها.'),
          const SizedBox(height: 12),
          if (_safetyQueue.isEmpty)
            const Text('لا توجد مسودات تنتظر مراجعة سلامة الأطفال.')
          else
            ..._safetyQueue.map((q) => Card(
              margin: const EdgeInsets.symmetric(vertical: 7),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(spacing: 8, children: [
                      Chip(label: Text(q['category']?.toString() ?? '')),
                      Chip(label: Text('الجمهور: ${q['targetAudience'] ?? ''}')),
                      Chip(label: Text('العمر: ${q['ageMin'] ?? '—'}–${q['ageMax'] ?? '—'}')),
                      Chip(label: Text('السلامة: ${q['contentSafety'] ?? 'unreviewed'}')),
                    ]),
                    Text(q['question']?.toString() ?? '',
                      style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 6),
                    Text('الإجابة: ${q['correctAnswer'] ?? ''}'),
                    if ((q['explanation']?.toString() ?? '').isNotEmpty)
                      Text('الشرح: ${q['explanation']}'),
                    const SizedBox(height: 6),
                    const Text('الخيارات'),
                    ..._asList(q['options']).map((option) => Text(
                      '${option['order']}. ${option['text']} ${option['isCorrect'] == true ? '✓' : ''}',
                    )),
                    const SizedBox(height: 6),
                    const Text('التلميحات'),
                    ..._asList(q['hints']).map((hint) => Text(
                      '${hint['order']}. ${hint['text']}',
                    )),
                    const SizedBox(height: 6),
                    const Text('المصادر والأدلة'),
                    ..._asList(q['sources']).map((source) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${source['title'] ?? ''} · ${source['publisher'] ?? ''}'),
                        if ((source['url']?.toString() ?? '').isNotEmpty)
                          SelectableText(source['url'].toString()),
                        if ((source['excerpt']?.toString() ?? '').isNotEmpty)
                          Text('الدليل: ${source['excerpt']}'),
                      ],
                    )),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      onPressed: _busy ? null : () => _reviewChildSafety(q),
                      icon: const Icon(Icons.child_care_outlined),
                      label: const Text('مراجعة سلامة هذا السؤال'),
                    ),
                  ],
                ),
              ),
            )),
        ],
      ),
    ),
  );

  Widget _metrics(double width) {
    final items = <(String, String, IconData)>[
      ('الألعاب', 'games', Icons.videogame_asset_outlined),
      ('العوالم', 'worlds', Icons.public),
      ('كل المراحل', 'stages_total', Icons.flag_outlined),
      ('المراحل المنشورة', 'stages_published', Icons.check_circle_outline),
      ('المراحل المخططة', 'stages_planned', Icons.pending_actions),
      ('الأسئلة المعتمدة', 'questions_approved', Icons.verified_outlined),
    ];
    final columns = width < 650 ? 2 : 3;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: width < 650 ? 1.8 : 2.6,
      ),
      itemBuilder: (context, index) {
        final item = items[index];
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Icon(item.$3, size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.$1),
                    const SizedBox(height: 4),
                    Text(
                      '${_overview?[item.$2] ?? 0}',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ],
                ),
              ),
            ]),
          ),
        );
      },
    );
  }

  Widget _gamesPanel() => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('خطة المراحل', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          if (_games.isEmpty)
            const Text('لا توجد بيانات ألعاب.')
          else
            ..._games.map((game) {
              final worlds = _asList(game['worlds']);
              return ExpansionTile(
                title: Text(game['nameAr']?.toString() ?? game['gameCode'].toString()),
                subtitle: Text(
                  'الهدف ${game['targetStages']} مرحلة · '
                  'المراحل القديمة المحفوظة ${game['legacyStages']}',
                ),
                children: worlds.map((world) => ListTile(
                  dense: true,
                  title: Text('العالم ${world['worldNumber']} · ${world['title']}'),
                  subtitle: Text(
                    'إجمالي ${world['totalStages']} · قديم ${world['preserved']} · '
                    'مخطط ${world['planned']} · منشور ${world['published']}',
                  ),
                  trailing: Text('مستوى ${world['tier']}'),
                )).toList(),
              );
            }),
        ],
      ),
    ),
  );

  Widget _stageAssignmentPanel() => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('تعيين السؤال ونشر المرحلة', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          const Text('بعد اعتماد السؤال، أدخل رقم المرحلة. قاعدة البيانات تتحقق من محرك المرحلة وصعوبتها وملاءمة محتواها قبل التعيين.'),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _assignmentGameCode,
            decoration: const InputDecoration(labelText: 'اللعبة', border: OutlineInputBorder()),
            items: const [
              DropdownMenuItem(value: 'world_alabqari', child: Text('عالم العبقري')),
              DropdownMenuItem(value: 'little_genius', child: Text('العبقري الصغير')),
            ],
            onChanged: _busy ? null : (value) {
              if (value != null) setState(() => _assignmentGameCode = value);
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _stageNumberController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'رقم المرحلة (1–5000)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          if (_lastApprovedQuestionId != null)
            SelectableText('السؤال المعتمد: $_lastApprovedQuestionId')
          else
            const Text('اعتمد سؤالاً من قائمة المراجعة أولاً.'),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(
              onPressed: _busy || _lastApprovedQuestionId == null
                  ? null
                  : _assignApprovedQuestion,
              icon: const Icon(Icons.playlist_add),
              label: const Text('تعيين السؤال للمرحلة'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : _publishAssignedStage,
              icon: const Icon(Icons.publish),
              label: const Text('فحص ونشر المرحلة'),
            ),
          ]),
        ],
      ),
    ),
  );

  Widget _reviewQueue() => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('مراجعة الأسئلة', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          if (_queue.isEmpty)
            const Text('لا توجد أسئلة بانتظار المراجعة ضمن صلاحياتك.')
          else
            ..._queue.map(_reviewCard),
        ],
      ),
    ),
  );

  Widget _reviewCard(Map<String, dynamic> q) {
    final sources = q['sources'] is List ? q['sources'] as List : const [];
    final options = q['options'] is List ? q['options'] as List : const [];
    final hints = q['hints'] is List ? q['hints'] as List : const [];
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              Chip(label: Text(q['category']?.toString() ?? '')),
              Chip(label: Text('الصعوبة ${q['difficulty']}/5')),
              Chip(label: Text(q['status']?.toString() ?? '')),
            ]),
            Text(q['question']?.toString() ?? '',
              style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('الإجابة: ${q['correctAnswer'] ?? ''}'),
            if (q['explanation'] != null) Text('التفسير: ${q['explanation']}'),
            const SizedBox(height: 8),
            const Text('الخيارات'),
            ...options.map((o) => Text(
              '${o['order']}. ${o['text']} ${o['isCorrect'] == true ? '✓' : ''}',
            )),
            const SizedBox(height: 8),
            const Text('التلميحات'),
            ...hints.map((h) => Text('${h['order']}. ${h['text']}')),
            const SizedBox(height: 8),
            const Text('المصادر والأدلة'),
            ...sources.map((s) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${s['title']} · ${s['publisher'] ?? ''} · ${s['type']}'),
                  if ((s['url']?.toString() ?? '').isNotEmpty)
                    SelectableText(s['url'].toString()),
                  if ((s['excerpt']?.toString() ?? '').isNotEmpty)
                    Text('الدليل: ${s['excerpt']}'),
                  Text('درجة الموثوقية: ${s['reliability']} · ${s['reliabilityNote'] ?? ''}'),
                ],
              ),
            )),
            if (q['difficultyAssessment'] is Map) ...[
              const SizedBox(height: 8),
              const Text('تقييم الصعوبة'),
              Text(
                'خطوات التفكير: ${q['difficultyAssessment']['steps']} · '
                'نسبة النجاح المتوقعة: ${q['difficultyAssessment']['estimatedSuccess']} · '
                '${q['difficultyAssessment']['rationale']}',
              ),
            ],
            if (q['verification'] is List) ...[
              const SizedBox(height: 8),
              const Text('سجل التحقق'),
              ...((q['verification'] as List).map((v) => Text(
                '${v['verifier'] ?? 'نظام التحقق'} · ${v['verdict']} · '
                'الثقة ${v['confidence']} · ${v['checkedAt']}',
              ))),
            ],
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (q['targetAudience'] == 'children' || q['targetAudience'] == 'family')
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _reviewChildSafety(q),
                  icon: const Icon(Icons.child_care_outlined),
                  label: Text(q['contentSafety'] == 'approved' ? 'تحديث مراجعة سلامة الأطفال' : 'مراجعة سلامة الأطفال'),
                ),
              if ((q['targetAudience'] != 'children' && q['targetAudience'] != 'family') ||
                  q['contentSafety'] == 'approved')
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _verifyQuestion(q),
                  icon: const Icon(Icons.fact_check_outlined),
                  label: const Text('تحقق مستقل'),
                ),
              FilledButton(
                onPressed: _busy ? null : () => _review(q, 'approve'),
                child: const Text('اعتماد'),
              ),
              OutlinedButton(
                onPressed: _busy ? null : () => _review(q, 'request_changes'),
                child: const Text('طلب تعديل'),
              ),
              FilledButton.tonal(
                onPressed: _busy ? null : () => _review(q, 'reject'),
                child: const Text('رفض'),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _noticeBanner(String text) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    margin: const EdgeInsets.only(bottom: 12),
    decoration: BoxDecoration(
      color: const Color(0xFFEAF7EF),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(text, style: const TextStyle(color: Color(0xFF17633B))),
  );

  Widget _errorBanner(String text) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    margin: const EdgeInsets.only(bottom: 12),
    decoration: BoxDecoration(
      color: const Color(0xFFFFEEEE),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(text, style: const TextStyle(color: Color(0xFF982D36))),
  );
}
