import 'dart:convert';

/// Parses one draft object or a batch of up to 50 question objects.
Object parseQuestionDraftInput(String source) {
  final decoded = jsonDecode(source);
  if (decoded is Map) return Map<String, dynamic>.from(decoded);
  if (decoded is List) {
    if (decoded.isEmpty || decoded.length > 50) {
      throw const FormatException('حجم الدفعة يجب أن يكون من 1 إلى 50 سؤالاً.');
    }
    if (decoded.any((item) => item is! Map)) {
      throw const FormatException('كل عنصر في الدفعة يجب أن يكون كائن سؤال.');
    }
    return decoded
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList(growable: false);
  }
  throw const FormatException('يجب إدخال كائن سؤال أو مصفوفة أسئلة.');
}

String _normalizeQuestionSimilarity(String value) {
  return value.toLowerCase()
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
      .replaceAll(RegExp(r'[أإآ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ؤ', 'و')
      .replaceAll('ئ', 'ي')
      .replaceAll(RegExp(r'[^a-z0-9\u0621-\u064A\u0660-\u0669]+'), ' ')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');
}

Set<String> _questionTrigrams(String value) {
  final padded = '  $value  ';
  if (padded.length < 3) return {padded};
  return {
    for (var i = 0; i <= padded.length - 3; i++)
      padded.substring(i, i + 3),
  };
}

double _questionDiceSimilarity(String a, String b) {
  final left = _questionTrigrams(a);
  final right = _questionTrigrams(b);
  return (2 * left.intersection(right).length) / (left.length + right.length);
}

/// Returns likely duplicate pairs across one or more draft packs.
/// The threshold is a preflight signal, not a human duplicate decision.
List<String> findSemanticDuplicateIssues(
  List<Map<String, dynamic>> questions, {
  double threshold = 0.82,
}) {
  final findings = <String>[];
  final normalized = questions
      .map((question) =>
          _normalizeQuestionSimilarity(question['questionText']?.toString() ?? ''))
      .toList(growable: false);
  for (var i = 0; i < questions.length; i++) {
    if (normalized[i].isEmpty) continue;
    for (var j = i + 1; j < questions.length; j++) {
      if (normalized[j].isEmpty) continue;
      final score = _questionDiceSimilarity(normalized[i], normalized[j]);
      if (score >= threshold) {
        final leftId = questions[i]['contentId']?.toString() ?? 'index-$i';
        final rightId = questions[j]['contentId']?.toString() ?? 'index-$j';
        findings.add('$leftId|$rightId|score=${score.toStringAsFixed(3)}');
      }
    }
  }
  return findings;
}

bool _containsPrivateAnswerKey(Object? value) {
  const forbidden = {
    'answer', 'correctanswer', 'correct_answer', 'solution', 'answer_key',
    'iscorrect', 'is_correct', 'correctoption', 'correct_option',
    'correctorder', 'correct_order', 'answerindex', 'answer_index',
  };
  if (value is Map) {
    for (final entry in value.entries) {
      if (forbidden.contains(entry.key.toString().toLowerCase()) ||
          _containsPrivateAnswerKey(entry.value)) {
        return true;
      }
    }
  } else if (value is List) {
    return value.any(_containsPrivateAnswerKey);
  }
  return false;
}

/// Structural preflight only. It never claims that a source or answer is true;
/// human domain and child-safety review remain mandatory.
List<String> validateQuestionDraftInput(Object decoded) {
  final questions = decoded is List
      ? decoded.cast<Map<String, dynamic>>()
      : <Map<String, dynamic>>[Map<String, dynamic>.from(decoded as Map)];
  final errors = <String>[];
  if (questions.isEmpty || questions.length > 50) {
    return ['حجم دفعة التأليف يجب أن يكون بين سؤال واحد و50 سؤالاً.'];
  }
  const categories = {'culture', 'islamic', 'football', 'puzzles', 'science'};
  const types = {
    'multiple_choice',
    'true_false',
    'short_answer',
    'logic_puzzle',
  };
  const audiences = {'children', 'family', 'general'};
  const sourceTypes = {'official', 'academic', 'primary_text', 'reference', 'other'};

  for (var i = 0; i < questions.length; i++) {
    final q = questions[i];
    final prefix = 'السؤال ${i + 1}: ';
    if (q['gameTarget'] != null &&
        !{'little_genius','world_alabqari'}.contains(q['gameTarget'])) {
      errors.add('${prefix}gameTarget يجب أن يكون little_genius أو world_alabqari.');
    }
    if (!categories.contains(q['category'])) {
      errors.add('${prefix}الفئة غير معروفة.');
    }
    if (!types.contains(q['questionType'])) {
      errors.add('${prefix}نوع السؤال غير مدعوم.');
    }
    final difficulty = q['difficulty'];
    if (difficulty is! num || difficulty % 1 != 0 || difficulty < 1 || difficulty > 5) {
      errors.add('${prefix}الصعوبة يجب أن تكون من 1 إلى 5.');
    }
    if ((q['language'] ?? 'ar') != 'ar' && q['language'] != 'en') {
      errors.add('${prefix}اللغة يجب أن تكون ar أو en.');
    }
    if ((q['questionText']?.toString().trim().length ?? 0) < 8) {
      errors.add('${prefix}نص السؤال قصير أو مفقود.');
    }
    if ((q['correctAnswer']?.toString().trim().length ?? 0) < 1) {
      errors.add('${prefix}الإجابة المعيارية مفقودة.');
    }
    if ((q['explanation']?.toString().trim().length ?? 0) < 15) {
      errors.add('${prefix}الشرح قصير؛ أضف سبب صحة الإجابة.');
    }
    if (!audiences.contains(q['targetAudience'])) {
      errors.add('${prefix}حدد الجمهور: children أو family أو general.');
    }
    if (q['contentSafetyStatus'] != 'unreviewed') {
      errors.add('${prefix}يجب أن تبقى حالة السلامة unreviewed حتى يراجعها مختص.');
    }
    final needsChildGate =
        q['targetAudience'] == 'children' || q['targetAudience'] == 'family';
    if (needsChildGate) {
      final ageMin = q['ageMin'];
      final ageMax = q['ageMax'];
      if (ageMin is! num || ageMax is! num ||
          ageMin % 1 != 0 || ageMax % 1 != 0 ||
          ageMin < 3 || ageMax > 14 || ageMin > ageMax) {
        errors.add('${prefix}حدد نطاق عمر صحيحاً من 3 إلى 14 سنة لجمهور الأطفال/العائلة.');
      }
      if ((q['contentTheme']?.toString().trim().length ?? 0) < 2 ||
          (q['curriculumTag']?.toString().trim().length ?? 0) < 2) {
        errors.add('${prefix}محتوى الأطفال/العائلة يحتاج موضوعاً تعليمياً ووسماً منهجياً.');
      }
      if (q['isSensitive'] != false) {
        errors.add('${prefix}لا يسمح المحتوى الحساس لجمهور الأطفال/العائلة.');
      }
      final payload = q['questionPayload'];
      if (payload is! Map) {
        errors.add('${prefix}محتوى الأطفال/العائلة يحتاج questionPayload تعليمياً.');
      } else {
        const learningFields = [
          'learningObjective',
          'skill',
          'ageBand',
          'cognitiveProcess',
          'misconceptionTargeted',
        ];
        for (final field in learningFields) {
          if ((payload[field]?.toString().trim().length ?? 0) < 3) {
            errors.add('${prefix}بيانات التعلم ناقصة: $field.');
          }
        }
        const bands = {
          '3-5': [3, 5],
          '6-8': [6, 8],
          '9-11': [9, 11],
          '12-14': [12, 14],
        };
        final band = bands[payload['ageBand']];
        if (band == null ||
            ageMin is! num || ageMax is! num ||
            ageMin < band[0] || ageMax > band[1]) {
          errors.add('${prefix}الفئة العمرية داخل questionPayload لا تطابق ageMin وageMax.');
        }
      }
    }
    if (q['category'] == 'football') {
      final asOf = DateTime.tryParse(q['asOfAt']?.toString() ?? '');
      final validUntil = DateTime.tryParse(q['validUntil']?.toString() ?? '');
      if (asOf == null || validUntil == null || !validUntil.isAfter(asOf)) {
        errors.add('${prefix}حقائق كرة القدم تحتاج تاريخ تحقق وتاريخ انتهاء صلاحية.');
      }
    }

    final hints = q['hints'];
    if (hints is! List || hints.length != 3) {
      errors.add('${prefix}يلزم ثلاثة تلميحات متدرجة.');
    } else {
      final texts = hints.map((h) => h is Map ? h['text']?.toString().trim() ?? '' : '').toList();
      if (texts.any((t) => t.isEmpty || t.length > 240) ||
          texts.map((t) => t.toLowerCase()).toSet().length != 3) {
        errors.add('${prefix}التلميحات الثلاثة يجب أن تكون فريدة وغير فارغة وأقل من 240 حرفاً.');
      }
    }

    if (q['questionType'] == 'multiple_choice') {
      final options = q['options'];
      if (options is! List || options.length != 4) {
        errors.add('${prefix}الاختيار المتعدد يتطلب أربعة خيارات بالضبط.');
      } else {
        final optionTexts = options.map((o) => o is Map ? o['text']?.toString().trim() ?? '' : '').toList();
        final correct = options.where((o) => o is Map && o['isCorrect'] == true).length;
        if (optionTexts.any((t) => t.isEmpty) ||
            optionTexts.map((t) => t.toLowerCase()).toSet().length != 4 ||
            correct != 1) {
          errors.add('${prefix}الخيارات يجب أن تكون فريدة مع إجابة صحيحة واحدة فقط.');
        } else {
          final answer = q['correctAnswer']?.toString().trim().toLowerCase();
          final marked = options.firstWhere((o) => o['isCorrect'] == true)['text']
              .toString().trim().toLowerCase();
          if (answer != marked) errors.add('${prefix}الإجابة لا تطابق الخيار الصحيح المحدد.');
        }
      }
    }

    if (q['questionType'] == 'true_false') {
      final options = q['options'];
      if (options is! List || options.length != 2) {
        errors.add('${prefix}سؤال الصح/الخطأ يتطلب خيارين بالضبط.');
      } else {
        final optionTexts = options
            .map((o) => o is Map ? o['text']?.toString().trim() ?? '' : '')
            .toList();
        final correct = options.where((o) => o is Map && o['isCorrect'] == true).length;
        if (optionTexts.any((text) => text.isEmpty) ||
            optionTexts.map((text) => text.toLowerCase()).toSet().length != 2 ||
            correct != 1) {
          errors.add('${prefix}خيارا الصح/الخطأ يجب أن يكونا مختلفين مع إجابة صحيحة واحدة.');
        } else {
          final answer = q['correctAnswer']?.toString().trim().toLowerCase();
          final marked = options
              .firstWhere((o) => o['isCorrect'] == true)['text']
              .toString().trim().toLowerCase();
          if (answer != marked) {
            errors.add('${prefix}الإجابة المعيارية لا تطابق خيار الصح/الخطأ المحدد.');
          }
        }
      }
    }

    final questionPayload = q['questionPayload'];
    if (questionPayload != null) {
      if (questionPayload is! Map) {
        errors.add('${prefix}questionPayload يجب أن يكون كائناً.');
      } else {
        if (_containsPrivateAnswerKey(questionPayload)) {
          errors.add('${prefix}questionPayload لا يجوز أن يحتوي مفاتيح الإجابة أو الحل.');
        }
        final interaction = questionPayload['interactionMode'];
        if ((interaction == 'matching' ||
                interaction == 'sequence' || interaction == 'word_order') &&
            !{'short_answer','logic_puzzle'}.contains(q['questionType'])) {
          errors.add('${prefix}أنماط المطابقة والترتيب تتطلب short_answer أو logic_puzzle.');
        }
        if (interaction == 'matching') {
          final left = questionPayload['leftItems'];
          final right = questionPayload['rightItems'];
          bool validItems(Object? raw) {
            if (raw is! List || raw.length < 2) return false;
            final ids = <String>{};
            for (final item in raw) {
              if (item is! Map ||
                  (item['id']?.toString().trim().isEmpty ?? true) ||
                  (item['text']?.toString().trim().isEmpty ?? true) ||
                  !ids.add(item['id'].toString())) return false;
            }
            return true;
          }
          if (!validItems(left) || !validItems(right) ||
              (left is List && right is List && left.length != right.length)) {
            errors.add('${prefix}نمط المطابقة يتطلب قائمتين متساويتين بعناصر ومعرفات فريدة.');
          } else {
            final leftIds = (left as List).map((item) => item['id'].toString()).toSet();
            final rightIds = (right as List).map((item) => item['id'].toString()).toSet();
            final pairs = q['correctAnswer'].toString().split(',')
                .map((pair) => pair.split('=')).toList();
            final answerLeft = pairs.where((pair) => pair.length == 2)
                .map((pair) => pair[0].trim()).toSet();
            final answerRight = pairs.where((pair) => pair.length == 2)
                .map((pair) => pair[1].trim()).toSet();
            if (pairs.length != leftIds.length ||
                pairs.any((pair) => pair.length != 2) ||
                answerLeft.length != leftIds.length ||
                answerRight.length != rightIds.length ||
                !answerLeft.containsAll(leftIds) ||
                !answerRight.containsAll(rightIds)) {
              errors.add('${prefix}الإجابة المعيارية للمطابقة يجب أن تربط كل معرف أيسر بمعرف أيمن مرة واحدة.');
            }
          }
        } else if (interaction == 'sequence' || interaction == 'word_order') {
          final items = questionPayload['items'];
          if (items is! List || items.length < 2) {
            errors.add('${prefix}نمط الترتيب يتطلب عنصرين على الأقل.');
          } else {
            final ids = <String>{};
            if (items.any((item) => item is! Map ||
                (item['id']?.toString().trim().isEmpty ?? true) ||
                (item['text']?.toString().trim().isEmpty ?? true) ||
                !ids.add(item['id'].toString()))) {
              errors.add('${prefix}عناصر الترتيب يجب أن تملك معرفات ونصوصاً فريدة.');
            } else {
              final expected = ids;
              final ordered = q['correctAnswer'].toString().split(',')
                  .map((id) => id.trim()).toList();
              if (ordered.length != expected.length ||
                  ordered.toSet().length != expected.length ||
                  !ordered.toSet().containsAll(expected)) {
                errors.add('${prefix}الإجابة المعيارية للترتيب يجب أن تكون تسلسلاً كاملاً لمعرفات العناصر.');
              }
            }
          }
        } else if (interaction != null &&
            !{'multiple_choice','true_false','short_answer','logic_puzzle','arithmetic'}
                .contains(interaction)) {
          errors.add('${prefix}نمط التفاعل غير مدعوم في عقد UQI الحالي.');
        }
      }
    }

    final sources = q['sources'];
    if (sources is! List || sources.isEmpty) {
      errors.add('${prefix}أضف مصدراً ودليلاً قابلاً للفحص؛ لا تستخدم مصادر مختلقة.');
    } else {
      for (final source in sources) {
        if (source is! Map) {
          errors.add('${prefix}صيغة المصدر غير صحيحة.');
          continue;
        }
        final originalProof = q['category'] == 'puzzles' &&
            source['type'] == 'other' &&
            source['publisher'] == 'UQI Original Content' &&
            (source['evidenceExcerpt']?.toString().trim().length ?? 0) >= 20;
        final uri = Uri.tryParse(source['url']?.toString() ?? '');
        if (!originalProof &&
            (uri == null || uri.scheme != 'https' || uri.host.isEmpty ||
                uri.host == 'example.org' || uri.host.endsWith('.example.org'))) {
          errors.add('${prefix}رابط المصدر يجب أن يكون HTTPS حقيقياً، أو برهاناً أصلياً موثقاً للغز.');
        }
        if ((source['title']?.toString().trim().isEmpty ?? true) ||
            (source['publisher']?.toString().trim().isEmpty ?? true) ||
            (source['evidenceExcerpt']?.toString().trim().length ?? 0) < 20 ||
            !sourceTypes.contains(source['type'])) {
          errors.add('${prefix}أكمل عنوان المصدر والناشر ونوعه ومقتطف الدليل (20 حرفاً على الأقل).');
        }
        // Draft imports may omit reliability scores until an independent reviewer
        // assesses the source. The database defaults missing scores to 0.50 and the
        // queue gate still requires >= 0.65, so this never enables review/publication.
        final score = source['reliabilityScore'];
        if (score != null && (score is! num || score < 0 || score > 1)) {
          errors.add('${prefix}درجة موثوقية المصدر إن وُجدت يجب أن تكون بين 0 و1.');
        }
      }
    }

    final assessment = q['difficultyAssessment'];
    final reasoningSteps = assessment is Map ? assessment['reasoningSteps'] : null;
    final estimatedSuccess =
        assessment is Map ? assessment['estimatedSuccessRate'] : null;
    const reasoningRanges = {
      1: [0, 1],
      2: [1, 2],
      3: [2, 3],
      4: [3, 5],
      5: [4, 8],
    };
    const successRanges = {
      1: [0.80, 0.97],
      2: [0.68, 0.88],
      3: [0.48, 0.72],
      4: [0.28, 0.55],
      5: [0.10, 0.35],
    };
    final difficultyLevel = difficulty is num ? difficulty.toInt() : null;
    final reasoningRange =
        difficultyLevel == null ? null : reasoningRanges[difficultyLevel];
    final successRange =
        difficultyLevel == null ? null : successRanges[difficultyLevel];
    if (assessment is! Map ||
        reasoningSteps is! num ||
        (assessment['rationale']?.toString().trim().length ?? 0) < 20 ||
        reasoningRange == null ||
        reasoningSteps < reasoningRange[0] ||
        reasoningSteps > reasoningRange[1] ||
        (estimatedSuccess != null &&
            (estimatedSuccess is! num ||
                successRange == null ||
                estimatedSuccess < successRange[0] ||
                estimatedSuccess > successRange[1]))) {
      errors.add('${prefix}خطوات التفكير يجب أن تطابق مستوى الصعوبة ومبرره واضح؛ اترك معدل النجاح فارغاً حتى تتم معايرته.');
    }
  }

  final semanticDuplicates = findSemanticDuplicateIssues(questions);
  for (final pair in semanticDuplicates) {
    errors.add('توجد أسئلة متقاربة دلالياً تحتاج مراجعة: $pair.');
  }
  return errors;
}
