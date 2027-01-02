import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:uqi_admin/question_batch_input.dart';

void main() {
  mainQualityValidationTests();

  test('accepts a single question object', () {
    final value = parseQuestionDraftInput('{"questionText":"ما عاصمة اليمن؟"}');
    expect(value, isA<Map<String, dynamic>>());
    expect((value as Map<String, dynamic>)['questionText'], 'ما عاصمة اليمن؟');
  });

  test('accepts a batch of question objects', () {
    final value = parseQuestionDraftInput(
      '[{"questionText":"سؤال 1"},{"questionText":"سؤال 2"}]',
    );
    expect(value, hasLength(2));
  });

  test('rejects an empty batch and more than 50 items', () {
    expect(() => parseQuestionDraftInput('[]'), throwsFormatException);
    final oversized = List.generate(51, (i) => '{"questionText":"س$i"}').join(',');
    expect(() => parseQuestionDraftInput('[$oversized]'), throwsFormatException);
  });

  test('rejects arrays containing non-object values', () {
    expect(() => parseQuestionDraftInput('[1,2,3]'), throwsFormatException);
  });

  test('rejects scalar JSON values', () {
    expect(() => parseQuestionDraftInput('true'), throwsFormatException);
  });
}


Map<String, dynamic> validDraft() => {
  'category': 'science',
  'questionType': 'multiple_choice',
  'difficulty': 1,
  'language': 'ar',
  'questionText': 'كم عدد كواكب المجموعة الشمسية؟',
  'correctAnswer': 'ثمانية',
  'explanation': 'تضم المجموعة الشمسية ثمانية كواكب تدور حول الشمس.',
  'targetAudience': 'children',
  'ageMin': 9,
  'ageMax': 11,
  'contentSafetyStatus': 'unreviewed',
  'isSensitive': false,
  'contentTheme': 'علوم: المجموعة الشمسية',
  'curriculumTag': 'SCI-SOLAR-SYSTEM',
  'questionPayload': {
    'learningObjective': 'تحديد عدد الكواكب في المجموعة الشمسية.',
    'skill': 'استرجاع معلومة فلكية موثقة.',
    'ageBand': '9-11',
    'cognitiveProcess': 'تذكر',
    'misconceptionTargeted': 'اعتبار بلوتو كوكباً رئيسياً.',
  },
  'options': [
    {'order': 1, 'text': 'ثمانية', 'isCorrect': true},
    {'order': 2, 'text': 'سبعة', 'isCorrect': false},
    {'order': 3, 'text': 'تسعة', 'isCorrect': false},
    {'order': 4, 'text': 'عشرة', 'isCorrect': false},
  ],
  'hints': [
    {'order': 1, 'text': 'العدد أكبر من سبعة.'},
    {'order': 2, 'text': 'بلوتو لا يُعد كوكباً رئيسياً.'},
    {'order': 3, 'text': 'ابدأ بعطارد وانتهِ بنبتون.'},
  ],
  'sources': [
    {
      'title': 'Solar System Facts',
      'url': 'https://science.nasa.gov/solar-system/solar-system-facts/',
      'publisher': 'NASA',
      'type': 'official',
      'evidenceExcerpt': 'Our solar system has one star and eight planets.',
      'reliabilityScore': 0.95,
    },
  ],
  'difficultyAssessment': {
    'reasoningSteps': 1,
    'rationale': 'يتطلب السؤال تذكر معلومة علمية مباشرة واحدة.',
    'estimatedSuccessRate': 0.85,
  },
};

void mainQualityValidationTests() {
  test('accepts a structurally complete draft without claiming factual approval', () {
    expect(validateQuestionDraftInput(validDraft()), isEmpty);
  });

  test('rejects placeholder sources and unsafe automatic approval state', () {
    final draft = validDraft();
    draft['contentSafetyStatus'] = 'approved';
    (draft['sources'] as List).first['url'] = 'https://example.org';
    final errors = validateQuestionDraftInput(draft);
    expect(errors, isNotEmpty);
    expect(errors.any((e) => e.contains('unreviewed')), isTrue);
    expect(errors.any((e) => e.contains('HTTPS')), isTrue);
  });

  test('rejects multiple-choice ambiguity and non-progressive hints', () {
    final draft = validDraft();
    (draft['options'] as List)[1]['isCorrect'] = true;
    (draft['hints'] as List)[2]['text'] = (draft['hints'] as List)[0]['text'];
    expect(validateQuestionDraftInput(draft), isNotEmpty);
  });

  test('validates sequence interaction payload without exposing its solution', () {
    final draft = validDraft()
      ..['questionType'] = 'short_answer'
      ..['correctAnswer'] = 'first,second,third';
    draft['questionPayload'] = {
      ...Map<String, dynamic>.from(draft['questionPayload'] as Map),
      'interactionMode': 'sequence',
      'instructionAr': 'رتب العناصر حسب التسلسل الصحيح.',
      'items': [
        {'id': 'third', 'text': 'المرحلة الثالثة'},
        {'id': 'first', 'text': 'المرحلة الأولى'},
        {'id': 'second', 'text': 'المرحلة الثانية'},
      ],
    };
    expect(validateQuestionDraftInput(draft), isEmpty);
  });

  test('validates one-to-one matching payload and rejects answer leakage', () {
    final draft = validDraft()
      ..['questionType'] = 'short_answer'
      ..['correctAnswer'] = 'a=1,b=2';
    draft['questionPayload'] = {
      ...Map<String, dynamic>.from(draft['questionPayload'] as Map),
      'interactionMode': 'matching',
      'leftItems': [
        {'id': 'a', 'text': 'العنصر أ'},
        {'id': 'b', 'text': 'العنصر ب'},
      ],
      'rightItems': [
        {'id': '2', 'text': 'الوصف الثاني'},
        {'id': '1', 'text': 'الوصف الأول'},
      ],
    };
    expect(validateQuestionDraftInput(draft), isEmpty);
    (draft['questionPayload'] as Map)['correctOrder'] = ['a', 'b'];
    expect(validateQuestionDraftInput(draft), isNotEmpty);
  });

  test('accepts an original logic proof without inventing an external URL', () {
    final draft = validDraft()
      ..['category'] = 'puzzles'
      ..['questionType'] = 'logic_puzzle';
    draft['sources'] = [
      {
        'title': 'برهان الحل الأصلي',
        'publisher': 'UQI Original Content',
        'type': 'other',
        'evidenceExcerpt': 'برهان مستقل يوضح خطوات الاستدلال ويثبت أن الحل الوحيد هو القيمة المحددة.',
        'reliabilityScore': 0.95,
      },
    ];
    expect(validateQuestionDraftInput(draft), isEmpty);
  });

  test('rejects batches over the RPC limit before submission', () {
    final drafts = List.generate(51, (index) => validDraft()
      ..['contentId'] = 'BATCH-$index'
      ..['questionText'] = 'سؤال تدريبي مختلف رقم $index حول المجموعة الشمسية.');
    expect(validateQuestionDraftInput(drafts), isNotEmpty);
    expect(
      () => parseQuestionDraftInput(jsonEncode(drafts)),
      throwsFormatException,
    );
  });
  test('allows repository draft import with reliability and calibration pending', () {
    final draft = validDraft();
    ((draft['sources'] as List).first as Map).remove('reliabilityScore');
    (draft['difficultyAssessment'] as Map).remove('estimatedSuccessRate');
    expect(validateQuestionDraftInput(draft), isEmpty);
  });

  test('still rejects numeric confidence values outside the supported range', () {
    final draft = validDraft();
    ((draft['sources'] as List).first as Map)['reliabilityScore'] = 1.5;
    expect(validateQuestionDraftInput(draft), isNotEmpty);

    final second = validDraft();
    (second['difficultyAssessment'] as Map)['estimatedSuccessRate'] = -0.1;
    expect(validateQuestionDraftInput(second), isNotEmpty);
  });

}
