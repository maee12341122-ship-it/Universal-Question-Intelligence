/// Deterministic preflight checks for UQI question authoring.
/// These checks do not replace source inspection, independent verification,
/// qualified human review, or the database publication gate.
List<String> validateQuestionDraftInput(Object? decoded) {
  final items = <Map<String, dynamic>>[];
  if (decoded is Map) {
    items.add(_toStringMap(decoded));
  } else if (decoded is List) {
    if (decoded.isEmpty || decoded.length > 50) {
      return ['حجم الدفعة يجب أن يكون من 1 إلى 50 سؤالاً.'];
    }
    for (var i = 0; i < decoded.length; i++) {
      final map = _tryMap(decoded[i]);
      if (map == null) return ['العنصر ' + (i + 1).toString() + ': يجب أن يكون كائن سؤال.'];
      items.add(map);
    }
  } else {
    return ['يجب إدخال كائن سؤال أو قائمة أسئلة.'];
  }

  final errors = <String>[];
  final normalizedQuestions = <({int index, String text})>[];

  for (var i = 0; i < items.length; i++) {
    final item = items[i];
    final prefix = 'السؤال ' + (i + 1).toString() + ': ';
    void add(String message) => errors.add(prefix + message);

    final category = _string(item['category']);
    if (!const {'culture', 'football', 'islamic', 'puzzles', 'science'}.contains(category)) {
      add('التصنيف غير موجود أو غير نشط في البنك.');
    }

    final type = _string(item['questionType']);
    if (!const {'multiple_choice', 'true_false', 'short_answer', 'logic_puzzle'}.contains(type)) {
      add('نوع السؤال غير مدعوم.');
    }

    final difficulty = _integer(item['difficulty']);
    if (difficulty == null || difficulty < 1 || difficulty > 5) {
      add('الصعوبة يجب أن تكون رقماً صحيحاً من 1 إلى 5.');
    }
    if (!const {'ar', 'en'}.contains(_string(item['language']))) {
      add('اللغة يجب أن تكون ar أو en.');
    }

    final questionText = _string(item['questionText']);
    if (questionText.length < 8 || _isPlaceholder(questionText)) {
      add('نص السؤال قصير أو ما زال نصاً تجريبياً.');
    }
    final answer = _string(item['correctAnswer']);
    if (answer.isEmpty || _isPlaceholder(answer)) {
      add('الإجابة الصحيحة مفقودة أو ما زالت نصاً تجريبياً.');
    }
    final explanation = _string(item['explanation']);
    if (explanation.length < 15 || _isPlaceholder(explanation)) {
      add('الشرح يجب أن يوضح سبب صحة الإجابة، وبحد أدنى 15 حرفاً.');
    }

    final audience = _string(item['targetAudience']);
    if (!const {'general', 'children', 'family'}.contains(audience)) {
      add('الجمهور المستهدف غير صالح.');
    }
    final safety = _string(item['contentSafetyStatus']);
    if (!const {'unreviewed', 'approved', 'blocked'}.contains(safety)) {
      add('حالة سلامة المحتوى غير صالحة.');
    }

    if (audience == 'children') {
      final minAge = _integer(item['ageMin']);
      final maxAge = _integer(item['ageMax']);
      if (minAge == null || maxAge == null || minAge < 3 || maxAge > 14 || minAge > maxAge) {
        add('أسئلة الأطفال تحتاج عمراً أدنى وأقصى صحيحين ضمن 3–14 سنة.');
      }
      if (safety == 'blocked' || item['isSensitive'] == true) {
        add('لا يسمح بمحتوى محظور أو حساس للأطفال.');
      }
      final payload = _tryMap(item['questionPayload']);
      if (payload == null) {
        add('questionPayload مطلوب لتوثيق الهدف التعليمي ومهارة السؤال.');
      } else {
        for (final field in const [
          'learningObjective', 'skill', 'ageBand', 'cognitiveProcess', 'misconceptionTargeted',
        ]) {
          final value = _string(payload[field]);
          if (value.length < 3 || _isPlaceholder(value)) {
            add('بيانات السؤال التعليمية تحتاج قيمة حقيقية للحقل ' + field + '.');
          }
        }
        const bands = {'3-5', '6-8', '9-11', '12-14'};
        final band = _string(payload['ageBand']);
        if (!bands.contains(band)) {
          add('الفئة العمرية يجب أن تكون 3-5 أو 6-8 أو 9-11 أو 12-14.');
        } else {
          final bounds = band.split('-').map(int.parse).toList();
          final minAge = _integer(item['ageMin']);
          final maxAge = _integer(item['ageMax']);
          if (minAge != null && maxAge != null &&
              (minAge < bounds[0] || maxAge > bounds[1])) {
            add('العمر المحدد لا يتوافق مع الفئة العمرية ' + band + '.');
          }
        }
      }
      if (_string(item['contentTheme']).isEmpty || _string(item['curriculumTag']).isEmpty) {
        add('أسئلة الأطفال تحتاج موضوعاً تعليمياً ووسماً منهجياً.');
      }
    }

    final optionsValue = item['options'];
    final options = _mapList(optionsValue);
    if (type == 'multiple_choice' || type == 'true_false') {
      final expected = type == 'multiple_choice' ? 4 : 2;
      if (optionsValue is! List || options.length != expected || optionsValue.length != expected) {
        add(type == 'multiple_choice'
            ? 'سؤال الاختيار من متعدد يحتاج أربعة خيارات بالضبط.'
            : 'سؤال الصح والخطأ يحتاج خيارين بالضبط.');
      } else {
        final texts = options.map((option) => _normalize(_string(option['text']))).toList();
        if (texts.any((text) => text.isEmpty) || texts.toSet().length != expected) {
          add('الخيارات يجب أن تكون مكتملة وغير مكررة.');
        }
        final orders = options.map((option) => _integer(option['order'])).toSet();
        final expectedOrders = type == 'multiple_choice' ? {1, 2, 3, 4} : {1, 2};
        if (orders.length != expected || !orders.containsAll(expectedOrders)) {
          add('ترتيب الخيارات غير صحيح.');
        }
        final correct = options.where((option) => option['isCorrect'] == true).toList();
        if (correct.length != 1) {
          add('يجب تحديد خيار صحيح واحد فقط.');
        } else if (_normalize(_string(correct.first['text'])) != _normalize(answer)) {
          add('الإجابة الصحيحة لا تطابق نص الخيار المحدد.');
        }
      }
    } else if (optionsValue != null && optionsValue is! List) {
      add('الخيارات يجب أن تكون قائمة عند وجودها.');
    }

    final hintsValue = item['hints'];
    final hints = _mapList(hintsValue);
    if (hintsValue is! List || hints.length != 3 || hintsValue.length != 3) {
      add('يجب توفير ثلاثة تلميحات متدرجة بالضبط.');
    } else {
      final hintTexts = hints.map((hint) => _string(hint['text'])).toList();
      final normalizedHints = hintTexts.map(_normalize).toList();
      if (hintTexts.any((hint) => hint.length < 6 || _isPlaceholder(hint)) ||
          normalizedHints.toSet().length != 3) {
        add('التلميحات يجب أن تكون واضحة ومختلفة وليست نصوصاً تجريبية.');
      }
      final orders = hints.map((hint) => _integer(hint['order'])).toSet();
      if (orders.length != 3 || !orders.containsAll({1, 2, 3})) {
        add('ترتيب التلميحات يجب أن يكون 1 ثم 2 ثم 3.');
      }
      if (answer.isNotEmpty && hintTexts.any((hint) => _revealsAnswer(hint, answer))) {
        add('أحد التلميحات يكشف الإجابة مباشرة؛ أعد صياغته.');
      }

      final questionPayload = _tryMap(item['questionPayload']) ?? <String, dynamic>{};
      final interactionMode = _string(questionPayload['interactionMode']).isEmpty
          ? (type == 'multiple_choice' ? 'multiple_choice' : type)
          : _string(questionPayload['interactionMode']);
      final optionOrders = options
          .map((option) => _integer(option['order']))
          .whereType<int>()
          .toSet();
      final sequenceItems = _mapList(questionPayload['items']);
      final leftItems = _mapList(questionPayload['leftItems']);
      final rightItems = _mapList(questionPayload['rightItems']);
      final allItemIds = <String>{
        ...sequenceItems.map((entry) => _string(entry['id'])).where((id) => id.isNotEmpty),
        ...leftItems.map((entry) => _string(entry['id'])).where((id) => id.isNotEmpty),
        ...rightItems.map((entry) => _string(entry['id'])).where((id) => id.isNotEmpty),
      };
      final leftIds = leftItems.map((entry) => _string(entry['id'])).where((id) => id.isNotEmpty).toSet();
      final rightIds = rightItems.map((entry) => _string(entry['id'])).where((id) => id.isNotEmpty).toSet();

      for (var hintIndex = 0; hintIndex < hints.length; hintIndex++) {
        final payload = _tryMap(hints[hintIndex]['payload']);
        if (payload == null || payload.isEmpty) {
          add('التلميح ${hintIndex + 1} يحتاج payload يحوّله إلى إجراء مرئي داخل اللعبة.');
          continue;
        }
        if (_containsPrivateHintKey(payload)) {
          add('payload التلميح يحتوي مفتاح إجابة أو حقلاً خاصاً ممنوعاً.');
          continue;
        }
        final action = _string(payload['action']);
        if (action == 'eliminate_options') {
          final rawOrders = payload['optionOrders'];
          final removed = rawOrders is List
              ? rawOrders.map(_integer).whereType<int>().toSet()
              : <int>{};
          if (interactionMode != 'multiple_choice' ||
              removed.isEmpty ||
              !optionOrders.containsAll(removed) ||
              removed.length >= optionOrders.length) {
            add('إجراء حذف الخيارات غير صالح لهذا النمط أو يحذف كل الخيارات.');
          }
        } else if (action == 'highlight_items') {
          final rawIds = payload['itemIds'];
          final highlighted = rawIds is List
              ? rawIds.map((value) => value.toString()).toSet()
              : <String>{};
          if (!const {'sequence', 'word_order', 'matching'}.contains(interactionMode) ||
              highlighted.isEmpty ||
              !allItemIds.containsAll(highlighted)) {
            add('إجراء تمييز العناصر يحتاج معرفات موجودة في questionPayload ونمطاً مدعوماً.');
          }
        } else if (action == 'restrict_matching_candidates') {
          final leftId = _string(payload['leftId']);
          final rawIds = payload['allowedRightIds'];
          final allowed = rawIds is List
              ? rawIds.map((value) => value.toString()).toSet()
              : <String>{};
          if (interactionMode != 'matching' ||
              !leftIds.contains(leftId) ||
              allowed.isEmpty ||
              !rightIds.containsAll(allowed)) {
            add('إجراء تضييق المطابقة يحتاج طرفاً أيسر ومعرفات يمين موجودة.');
          }
        } else {
          add('نوع إجراء التلميح غير مدعوم؛ استخدم eliminate_options أو highlight_items أو restrict_matching_candidates.');
        }
      }
    }

    final sourcesValue = item['sources'];
    final sources = _mapList(sourcesValue);
    if (sourcesValue is! List || sources.isEmpty || sourcesValue.length != sources.length) {
      add('أضف مصدراً واحداً على الأقل بصيغة صحيحة.');
    } else {
      var hasAdequateEvidence = false;
      for (final source in sources) {
        final title = _string(source['title']);
        final publisher = _string(source['publisher']);
        final sourceType = _string(source['type']);
        final excerpt = _string(source['evidenceExcerpt']);
        final urlText = _string(source['url']);
        final score = _number(source['reliabilityScore']);
        var urlValid = false;
        if (urlText.isNotEmpty) {
          final uri = Uri.tryParse(urlText);
          urlValid = uri != null &&
              (uri.scheme == 'https' || uri.scheme == 'http') &&
              uri.host.isNotEmpty &&
              !const {'example.com', 'example.org', 'example.net'}.contains(uri.host.toLowerCase());
        }
        if (title.isEmpty || publisher.isEmpty || _isPlaceholder(title) || _isPlaceholder(publisher) ||
            _isPlaceholder(excerpt) ||
            !const {'official', 'academic', 'primary_text', 'reference', 'other'}.contains(sourceType)) {
          add('بيانات المصدر أو نوعه غير مكتملة.');
          break;
        }
        if (score == null || score < 0.65 || score > 1) {
          add('موثوقية المصدر يجب أن تكون بين 0.65 و1.');
          break;
        }
        if (!urlValid || excerpt.length < 20 || _isPlaceholder(excerpt)) {
          add('المصدر يحتاج رابطاً حقيقياً أو مقتطف دليل محدداً (20 حرفاً على الأقل).');
          break;
        }
        if (urlValid || excerpt.length >= 20) hasAdequateEvidence = true;
      }
      if (!hasAdequateEvidence) add('لم يتم توفير دليل قابل للتتبع.');
    }

    final assessment = _tryMap(item['difficultyAssessment']);
    if (assessment == null) {
      add('تقييم الصعوبة مطلوب.');
    } else {
      final steps = _integer(assessment['reasoningSteps']);
      final success = _number(assessment['estimatedSuccessRate']);
      final rationale = _string(assessment['rationale']);
      const ranges = {
        1: [0, 1, 0.80, 0.97],
        2: [1, 2, 0.68, 0.88],
        3: [2, 3, 0.48, 0.72],
        4: [3, 5, 0.28, 0.55],
        5: [4, 8, 0.10, 0.35],
      };
      final rubric = difficulty == null ? null : ranges[difficulty];
      if (rubric == null || steps == null ||
          steps < rubric[0] || steps > rubric[1] ||
          success == null || success < rubric[2] || success > rubric[3] ||
          rationale.length < 20) {
        add('تقييم الصعوبة لا يتوافق مع مقياس المستوى المختار أو يفتقر للتبرير.');
      }
    }

    final normalized = _normalize(questionText);
    if (normalized.isNotEmpty) normalizedQuestions.add((index: i + 1, text: normalized));
  }

  for (var i = 0; i < normalizedQuestions.length; i++) {
    for (var j = i + 1; j < normalizedQuestions.length; j++) {
      final left = normalizedQuestions[i];
      final right = normalizedQuestions[j];
      if (left.text == right.text || _diceSimilarity(left.text, right.text) >= 0.82) {
        errors.add('السؤالان ' + left.index.toString() + ' و' +
            right.index.toString() + ' متشابهان جداً؛ راجع التكرار.');
      }
    }
  }
  return errors;
}

Map<String, dynamic> _toStringMap(Map value) =>
    value.map((key, value) => MapEntry(key.toString(), value));

Map<String, dynamic>? _tryMap(Object? value) {
  if (value is! Map) return null;
  return _toStringMap(value);
}

List<Map<String, dynamic>> _mapList(Object? value) {
  if (value is! List) return [];
  return value.map(_tryMap).whereType<Map<String, dynamic>>().toList();
}

bool _containsPrivateHintKey(Object? value) {
  const forbidden = {
    'answer', 'correctanswer', 'correct_answer', 'solution', 'answer_key',
    'iscorrect', 'is_correct', 'correctoption', 'correct_option',
    'correctorder', 'correct_order', 'answerindex', 'answer_index',
  };
  if (value is Map) {
    for (final entry in value.entries) {
      if (forbidden.contains(entry.key.toString().toLowerCase()) ||
          _containsPrivateHintKey(entry.value)) {
        return true;
      }
    }
  } else if (value is List) {
    return value.any(_containsPrivateHintKey);
  }
  return false;
}

String _string(Object? value) => value is String ? value.trim() : '';

int? _integer(Object? value) {
  if (value is int) return value;
  if (value is num && value == value.roundToDouble()) return value.toInt();
  return null;
}

double? _number(Object? value) => value is num ? value.toDouble() : null;

bool _isPlaceholder(String value) {
  final text = _normalize(value);
  return text.contains('اكتب') || text.contains('ضع نص') ||
      text.contains('اسم المصدر الحقيقي') || text.contains('الخيار الاول') ||
      text.contains('الخيار الثاني') || text.contains('الاجابة الصحيحة') ||
      text.contains('الاجابه الصحيحه') ||
      text.contains('example.org') || text.contains('example.com') ||
      text.contains('lorem ipsum');
}

String _normalize(String value) {
  return value.toLowerCase()
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
      .replaceAll(RegExp(r'[أإآ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ؤ', 'و')
      .replaceAll('ئ', 'ي')
      .replaceAll(RegExp(r'[^a-z0-9\u0600-\u06FF٠-٩]+'), ' ')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');
}

bool _revealsAnswer(String hint, String answer) {
  final normalizedHint = _normalize(hint);
  final normalizedAnswer = _normalize(answer);
  if (normalizedAnswer.length < 2) return false;
  if (normalizedAnswer.contains(' ')) return normalizedHint.contains(normalizedAnswer);
  return normalizedHint.split(' ').contains(normalizedAnswer);
}

Set<String> _trigrams(String value) {
  final padded = '  ' + value + '  ';
  if (padded.length < 3) return {padded};
  return {for (var i = 0; i <= padded.length - 3; i++) padded.substring(i, i + 3)};
}

double _diceSimilarity(String a, String b) {
  final left = _trigrams(a);
  final right = _trigrams(b);
  return (2 * left.intersection(right).length) / (left.length + right.length);
}
