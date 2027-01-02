import 'package:flutter_test/flutter_test.dart';
import 'package:uqi_admin/question_batch_validator.dart';

Map<String, dynamic> validChildQuestion({
  String questionText = 'أي جزء من النبات يمتص الماء من التربة؟',
  String answer = 'الجذر',
  List<Map<String, dynamic>>? hints,
}) {
  return {
    'category': 'science',
    'questionType': 'multiple_choice',
    'difficulty': 1,
    'language': 'ar',
    'questionText': questionText,
    'correctAnswer': answer,
    'explanation': 'يمتص الجذر الماء من التربة ويساعد على تثبيت النبات.',
    'targetAudience': 'children',
    'contentSafetyStatus': 'unreviewed',
    'ageMin': 6,
    'ageMax': 8,
    'contentTheme': 'plants',
    'curriculumTag': 'plant_basics',
    'questionPayload': {
      'learningObjective': 'التعرف إلى وظيفة الجذر في النبات',
      'skill': 'الملاحظة والاستنتاج',
      'ageBand': '6-8',
      'cognitiveProcess': 'فهم',
      'misconceptionTargeted': 'الخلط بين الجذر والورقة',
    },
    'options': [
      {'order': 1, 'text': 'الجذر', 'isCorrect': true},
      {'order': 2, 'text': 'الورقة', 'isCorrect': false},
      {'order': 3, 'text': 'الزهرة', 'isCorrect': false},
      {'order': 4, 'text': 'الثمرة', 'isCorrect': false},
    ],
    'hints': hints ?? [
      {
        'order': 1,
        'text': 'فكر في الجزء الموجود عادة تحت سطح التربة.',
        'payload': {'action': 'eliminate_options', 'optionOrders': [2]},
      },
      {
        'order': 2,
        'text': 'هذا الجزء يثبت النبات ويساعده على امتصاص الماء.',
        'payload': {'action': 'eliminate_options', 'optionOrders': [3]},
      },
      {
        'order': 3,
        'text': 'إنه ليس الورقة أو الزهرة، بل الجزء الذي يلامس التربة.',
        'payload': {'action': 'eliminate_options', 'optionOrders': [4]},
      },
    ],
    'sources': [
      {
        'title': 'Plant structure reference',
        'url': 'https://www.kew.org/',
        'publisher': 'Royal Botanic Gardens, Kew',
        'type': 'reference',
        'evidenceExcerpt': 'A specific evidence note for the fact being tested.',
        'reliabilityScore': 0.85,
      },
    ],
    'difficultyAssessment': {
      'reasoningSteps': 1,
      'rationale': 'يتطلب السؤال تمييز وظيفة أساسية واحدة في النبات.',
      'estimatedSuccessRate': 0.90,
    },
  };
}

void main() {
  test('accepts a complete child-safe draft with an educational objective', () {
    expect(validateQuestionDraftInput(validChildQuestion()), isEmpty);
  });

  test('rejects missing learning objective and age-band metadata', () {
    final question = validChildQuestion();
    (question['questionPayload'] as Map).remove('learningObjective');
    (question['questionPayload'] as Map).remove('ageBand');
    expect(validateQuestionDraftInput(question), isNotEmpty);
  });

  test('rejects wrong MCQ count and wrong correct-answer mapping', () {
    final question = validChildQuestion();
    (question['options'] as List).removeLast();
    expect(validateQuestionDraftInput(question), isNotEmpty);

    final second = validChildQuestion();
    (second['options'] as List).first['isCorrect'] = false;
    expect(validateQuestionDraftInput(second), isNotEmpty);
  });

  test('rejects an answer disclosed in a hint', () {
    final question = validChildQuestion(
      hints: [
        {'order': 1, 'text': 'فكر في الجزء الموجود تحت التربة.'},
        {'order': 2, 'text': 'هذا الجزء يثبت النبات.'},
        {'order': 3, 'text': 'الإجابة هي الجذر.'},
      ],
    );
    expect(validateQuestionDraftInput(question).join(' '), contains('يكشف الإجابة'));
  });


  test('rejects action payloads that expose an answer key', () {
    final question = validChildQuestion();
    final hints = question['hints'] as List;
    (hints.first as Map)['payload'] = {
      'action': 'eliminate_options',
      'optionOrders': [2],
      'correctAnswer': 'الجذر',
    };
    expect(validateQuestionDraftInput(question).join(' '), contains('مفتاح إجابة'));
  });

  test('rejects a hint action that removes all answer choices', () {
    final question = validChildQuestion();
    final hints = question['hints'] as List;
    (hints.first as Map)['payload'] = {
      'action': 'eliminate_options',
      'optionOrders': [1, 2, 3, 4],
    };
    expect(validateQuestionDraftInput(question).join(' '), contains('يحذف كل الخيارات'));
  });

  test('rejects a hint action that points to an unknown item', () {
    final question = validChildQuestion();
    final hints = question['hints'] as List;
    (hints.first as Map)['payload'] = {
      'action': 'highlight_items',
      'itemIds': ['not-in-the-question'],
    };
    expect(validateQuestionDraftInput(question).join(' '), contains('معرفات موجودة'));
  });

  test('rejects weak evidence and placeholder source URLs', () {
    final question = validChildQuestion();
    final source = (question['sources'] as List).first;
    source['url'] = 'https://example.org';
    source['evidenceExcerpt'] = '';
    expect(validateQuestionDraftInput(question), isNotEmpty);
  });

  test('rejects difficulty values outside the rubric band', () {
    final question = validChildQuestion();
    question['difficulty'] = 5;
    question['difficultyAssessment'] = {
      'reasoningSteps': 1,
      'rationale': 'خطوة واحدة لا تمثل المستوى الخامس المتقدم.',
      'estimatedSuccessRate': 0.90,
    };
    expect(validateQuestionDraftInput(question), isNotEmpty);
  });

  test('rejects child age ranges outside the chosen age band', () {
    final question = validChildQuestion();
    question['ageMin'] = 9;
    question['ageMax'] = 11;
    expect(validateQuestionDraftInput(question), isNotEmpty);
  });

  test('rejects repeated questions within one batch', () {
    final first = validChildQuestion();
    final second = validChildQuestion(questionText: 'أي جزء من النبات يمتص الماء من التربة؟');
    expect(validateQuestionDraftInput([first, second]).join(' '), contains('متشابهان جداً'));
  });

  test('rejects batches outside the 1 to 50 limit', () {
    expect(validateQuestionDraftInput([]), isNotEmpty);
    expect(validateQuestionDraftInput(List.generate(51, (_) => validChildQuestion())), isNotEmpty);
  });
}
