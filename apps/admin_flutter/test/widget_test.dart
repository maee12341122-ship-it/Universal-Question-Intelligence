import 'package:flutter_test/flutter_test.dart';
import 'package:uqi_admin/question_batch_input.dart';

void main() {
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
