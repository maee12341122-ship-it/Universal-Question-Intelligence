enum UqiDifficultyReason {
  insufficientSample,
  performanceAboveTarget,
  performanceBelowTarget,
  withinTargetBand,
  alreadyAtMinimum,
  alreadyAtMaximum,
}

class UqiDifficultyRecommendation {
  const UqiDifficultyRecommendation({
    required this.difficulty,
    required this.changed,
    required this.reason,
    required this.sampleSize,
    this.accuracy,
  });

  final int difficulty;
  final bool changed;
  final UqiDifficultyReason reason;
  final int sampleSize;
  final double? accuracy;
}

/// Shared five-level progression policy for UQI-enabled games.
///
/// It uses a rolling window of five correct/incorrect results, moves only one
/// level at a time and does not change the level after a tiny sample.
class UqiDifficulty {
  static const int minimumLevel = 1;
  static const int maximumLevel = 5;
  static const int windowSize = 5;
  static const double increaseAccuracy = 0.80;
  static const double decreaseAccuracy = 0.40;
  static const int rapidFailureStreak = 3;

  static UqiDifficultyRecommendation recommendNext({
    required int currentDifficulty,
    required List<bool> recentResults,
  }) {
    if (currentDifficulty < minimumLevel || currentDifficulty > maximumLevel) {
      throw RangeError.range(currentDifficulty, minimumLevel, maximumLevel, 'currentDifficulty');
    }

    final sample = recentResults.length <= windowSize
        ? List<bool>.from(recentResults)
        : recentResults.sublist(recentResults.length - windowSize);
    if (sample.length < windowSize) {
      return UqiDifficultyRecommendation(
        difficulty: currentDifficulty,
        changed: false,
        reason: UqiDifficultyReason.insufficientSample,
        sampleSize: sample.length,
        accuracy: sample.isEmpty
            ? null
            : sample.where((correct) => correct).length / sample.length,
      );
    }

    final correctCount = sample.where((correct) => correct).length;
    final accuracy = correctCount / sample.length;
    var trailingIncorrect = 0;
    for (var i = sample.length - 1; i >= 0 && !sample[i]; i--) {
      trailingIncorrect++;
    }

    if (accuracy <= decreaseAccuracy || trailingIncorrect >= rapidFailureStreak) {
      if (currentDifficulty == minimumLevel) {
        return UqiDifficultyRecommendation(
          difficulty: currentDifficulty,
          changed: false,
          reason: UqiDifficultyReason.alreadyAtMinimum,
          sampleSize: sample.length,
          accuracy: accuracy,
        );
      }
      return UqiDifficultyRecommendation(
        difficulty: currentDifficulty - 1,
        changed: true,
        reason: UqiDifficultyReason.performanceBelowTarget,
        sampleSize: sample.length,
        accuracy: accuracy,
      );
    }

    if (accuracy >= increaseAccuracy) {
      if (currentDifficulty == maximumLevel) {
        return UqiDifficultyRecommendation(
          difficulty: currentDifficulty,
          changed: false,
          reason: UqiDifficultyReason.alreadyAtMaximum,
          sampleSize: sample.length,
          accuracy: accuracy,
        );
      }
      return UqiDifficultyRecommendation(
        difficulty: currentDifficulty + 1,
        changed: true,
        reason: UqiDifficultyReason.performanceAboveTarget,
        sampleSize: sample.length,
        accuracy: accuracy,
      );
    }

    return UqiDifficultyRecommendation(
      difficulty: currentDifficulty,
      changed: false,
      reason: UqiDifficultyReason.withinTargetBand,
      sampleSize: sample.length,
      accuracy: accuracy,
    );
  }
}
