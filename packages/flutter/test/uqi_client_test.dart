import 'package:flutter_test/flutter_test.dart';
import 'package:uqi_flutter/uqi_client.dart';
import 'package:uqi_flutter/uqi_difficulty.dart';

void main() {
  group('UqiStageBundle parsing', () {
    test('parses a multi-question stage without answer keys', () {
      final bundle = UqiStageBundle.fromJson({
        'gameCode': 'little_genius',
        'stageNumber': 1001,
        'worldNumber': 11,
        'targetDifficulty': 1,
        'engine': 'sequence',
        'engineMode': 'sequence',
        'status': 'published',
        'questions': [
          {
            'questionId': 'q-1',
            'ticketId': 't-1',
            'question': 'ما لون السماء في النهار؟',
            'type': 'short_answer',
            'interactionMode': 'sequence',
            'difficulty': 1,
            'language': 'ar',
            'hintCount': 3,
            'maxAttempts': 3,
            'options': [
              {'order': 1, 'text': 'أزرق'},
              {'order': 2, 'text': 'أخضر'},
            ],
            'payload': {'illustration': 'sky'},
          }
        ],
      });

      expect(bundle.gameCode, 'little_genius');
      expect(bundle.stageNumber, 1001);
      expect(bundle.worldNumber, 11);
      expect(bundle.engine, 'sequence');
      expect(bundle.engineMode, 'sequence');
      expect(bundle.questions, hasLength(1));
      expect(bundle.questions.single.options.first.text, 'أزرق');
      expect(bundle.questions.single.ticketId, 't-1');
      expect(bundle.questions.single.interactionMode, 'sequence');
      expect(bundle.questions.single.payload['illustration'], 'sky');
    });
  });

  group('UqiWorldSummary parsing', () {
    test('parses the 50-world catalogue metadata', () {
      final world = UqiWorldSummary.fromJson({
        'worldNumber': 11,
        'titleAr': 'العالم 11',
        'titleEn': 'World 11',
        'themeCode': 'world_11',
        'difficultyTier': 2,
        'totalStages': 100,
        'publishedStages': 0,
      });
      expect(world.worldNumber, 11);
      expect(world.totalStages, 100);
      expect(world.publishedStages, 0);
    });
  });

  group('UqiStageSummary parsing', () {
    test('keeps planned stages unavailable to play', () {
      final stage = UqiStageSummary.fromJson({
        'stageNumber': 1001,
        'stageInWorld': 1,
        'status': 'planned',
        'difficulty': 1,
        'difficultyTier': 2,
        'engine': 'memory',
        'engineMode': 'matching',
        'language': 'ar',
        'requiredQuestions': 1,
      });
      expect(stage.stageNumber, 1001);
      expect(stage.engine, 'memory');
      expect(stage.isPlayable, isFalse);
    });

    test('only published stages are playable', () {
      final stage = UqiStageSummary.fromJson({
        'stageNumber': 1002,
        'stageInWorld': 2,
        'status': 'published',
        'difficultyTier': 2,
        'engine': 'choice',
        'engineMode': 'multiple_choice',
        'language': 'ar',
        'requiredQuestions': 1,
      });
      expect(stage.isPlayable, isTrue);
    });
  });

  group('UqiAnswerResult parsing', () {
    test('parses server-side answer feedback', () {
      final result = UqiAnswerResult.fromJson({
        'correct': false,
        'attemptsUsed': 1,
        'attemptsRemaining': 2,
        'completed': false,
        'explanation': null,
      });
      expect(result.correct, isFalse);
      expect(result.attemptsRemaining, 2);
    });
  });

  group('UqiHintResult parsing', () {
    test('preserves the structured visual action payload', () {
      final hint = UqiHintResult.fromJson({
        'hintOrder': 2,
        'hintText': 'editorial text is not the player-facing hint',
        'billingMode': 'free',
        'coinCost': 0,
        'hintPayload': {
          'action': 'restrict_matching_candidates',
          'leftId': 'two',
          'allowedRightIds': ['four', 'sixteen'],
        },
      });

      expect(hint.hintOrder, 2);
      expect(hint.billingMode, 'free');
      expect(hint.payload['action'], 'restrict_matching_candidates');
      expect(hint.payload['leftId'], 'two');
      expect(hint.payload['allowedRightIds'], ['four', 'sixteen']);
    });
  });

  group('UqiDifficulty progression', () {
    test('waits for five answers before changing level', () {
      final result = UqiDifficulty.recommendNext(
        currentDifficulty: 2,
        recentResults: [true, true, true],
      );
      expect(result.difficulty, 2);
      expect(result.reason, UqiDifficultyReason.insufficientSample);
    });

    test('increases one level after a strong result window', () {
      final result = UqiDifficulty.recommendNext(
        currentDifficulty: 2,
        recentResults: [true, true, true, true, false],
      );
      expect(result.difficulty, 3);
      expect(result.changed, isTrue);
    });

    test('decreases one level after weak performance', () {
      final result = UqiDifficulty.recommendNext(
        currentDifficulty: 4,
        recentResults: [false, false, true, false, true],
      );
      expect(result.difficulty, 3);
    });

    test('does not move outside levels one to five', () {
      final low = UqiDifficulty.recommendNext(
        currentDifficulty: 1,
        recentResults: [false, false, false, false, false],
      );
      final high = UqiDifficulty.recommendNext(
        currentDifficulty: 5,
        recentResults: [true, true, true, true, true],
      );
      expect(low.difficulty, 1);
      expect(high.difficulty, 5);
    });
  });
}
