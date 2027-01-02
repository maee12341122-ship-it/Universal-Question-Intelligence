import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:uqi_admin/question_batch_input.dart';

void main() {
  test('all manifest pilot packs pass draft preflight without fabricated scores', () {
    final candidates = [
      Directory('../../content/pilot'),
      Directory('content/pilot'),
    ];
    final pilotDirectory = candidates.firstWhere(
      (directory) => directory.existsSync(),
      orElse: () => throw StateError(
        'Could not locate content/pilot from the Flutter test working directory.',
      ),
    );

    final manifest = jsonDecode(
      File('${pilotDirectory.path}/manifest-ar.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final packs = (manifest['packs'] as List).cast<Map<String, dynamic>>();
    var totalQuestions = 0;
    final seenContentIds = <String>{};
    final seenGameAssignments = <String, String>{};
    final seenHintTexts = <String, String>{};
    final allQuestions = <Map<String, dynamic>>[];

    for (final pack in packs) {
      final filename = pack['file'] as String;
      final expectedCount = (pack['count'] as num).toInt();
      final game = pack['game'] as String;
      final content = jsonDecode(
        File('${pilotDirectory.path}/$filename').readAsStringSync(),
      ) as List<dynamic>;

      expect(content, hasLength(expectedCount), reason: filename);
      final errors = validateQuestionDraftInput(content);
      expect(
        errors,
        isEmpty,
        reason: '$filename failed preflight: ${errors.join(' | ')}',
      );

      for (final entry in content) {
        final question = Map<String, dynamic>.from(entry as Map);
        allQuestions.add(question);
        final id = question['contentId']?.toString() ?? '';
        expect(id, isNotEmpty, reason: filename);
        expect(seenContentIds.add(id), isTrue, reason: 'Duplicate contentId: $id');
        expect(question['contentSafetyStatus'], 'unreviewed', reason: id);
        expect(question['difficultyAssessment'], isA<Map>(), reason: id);
        expect(
          (question['difficultyAssessment'] as Map)['estimatedSuccessRate'],
          isNull,
          reason: '$id must remain uncalibrated until pilot data exists.',
        );
        for (final source in (question['sources'] as List).cast<Map>()) {
          expect(
            source['reliabilityScore'],
            isNull,
            reason: '$id must not contain an unassessed source score.',
          );
        }
        final hints = (question['hints'] as List).cast<Map>();
        expect(hints, hasLength(3), reason: id);
        for (var hintIndex = 0; hintIndex < hints.length; hintIndex++) {
          final hint = hints[hintIndex];
          expect(hint['order'], hintIndex + 1, reason: id);
          final normalizedHint = (hint['text']?.toString() ?? '')
              .toLowerCase()
              .replaceAll(RegExp(r'[\\u064B-\\u065F\\u0670\\u0640]'), '')
              .replaceAll(RegExp(r'\\s+'), ' ')
              .trim();
          expect(normalizedHint, isNotEmpty, reason: id);
          final previousQuestion = seenHintTexts[normalizedHint];
          expect(
            previousQuestion,
            isNull,
            reason: 'Hint text is reused by $previousQuestion and $id.',
          );
          seenHintTexts[normalizedHint] = id;
          expect(
            normalizedHint.contains('ابدأ بتحديد المطلوب في التعليمات') ||
                normalizedHint.contains('افحص العناصر واحداً واحداً قبل ترتيبها أو مطابقتها') ||
                normalizedHint.contains('راجع أن كل عنصر استُخدم مرة واحدة'),
            isFalse,
            reason: '$id contains a generic interaction hint.',
          );
        }
        expect(seenGameAssignments.putIfAbsent(id, () => game), game, reason: id);
      }
      totalQuestions += content.length;
    }

    expect(manifest['status'], 'draft_only_not_imported');
    expect(totalQuestions, 84);
    expect(seenContentIds, hasLength(84));
    expect(seenHintTexts, hasLength(252));
    expect(
      findSemanticDuplicateIssues(allQuestions),
      isEmpty,
      reason: 'The full pilot set must not contain high-similarity question pairs.',
    );
  });

  test('semantic duplicate preflight catches Arabic orthographic variants', () {
    final questions = [
      {'contentId': 'A', 'questionText': 'ما ترتيب الأرض من حيث القرب من الشمس؟'},
      {'contentId': 'B', 'questionText': 'ما ترتيب الارض من حيث القرب من الشمس؟'},
    ];
    expect(findSemanticDuplicateIssues(questions), hasLength(1));
  });
}
