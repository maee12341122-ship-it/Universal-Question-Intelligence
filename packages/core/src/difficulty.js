import { DIFFICULTIES, DIFFICULTY_RUBRICS } from './question-quality.js';

/**
 * Adaptive progression intentionally moves only one level at a time.
 * It waits for a five-answer window to reduce reactions to a single lucky
 * guess or one unusually difficult question. Per-player progression stays
 * in the game; UQI only supplies the shared, deterministic rule.
 */
export function recommendNextDifficulty({
  currentDifficulty = 1,
  recentResults = [],
  windowSize = 5,
  minimumSampleSize = 5,
  increaseAccuracy = 0.8,
  decreaseAccuracy = 0.4,
  rapidFailureStreak = 3,
} = {}) {
  if (!DIFFICULTIES.includes(currentDifficulty)) {
    throw new RangeError('currentDifficulty must be an integer from 1 to 5');
  }
  if (!Array.isArray(recentResults) || recentResults.some((result) => typeof result !== 'boolean')) {
    throw new TypeError('recentResults must be an array of boolean correctness results');
  }

  const sample = recentResults.slice(-windowSize);
  if (sample.length < minimumSampleSize) {
    return {
      difficulty: currentDifficulty,
      changed: false,
      reason: 'insufficient_sample',
      sampleSize: sample.length,
      accuracy: sample.length ? sample.filter(Boolean).length / sample.length : null,
    };
  }

  const accuracy = sample.filter(Boolean).length / sample.length;
  let trailingIncorrect = 0;
  for (let index = sample.length - 1; index >= 0 && sample[index] === false; index -= 1) {
    trailingIncorrect += 1;
  }

  if (accuracy <= decreaseAccuracy || trailingIncorrect >= rapidFailureStreak) {
    const next = Math.max(1, currentDifficulty - 1);
    return {
      difficulty: next,
      changed: next !== currentDifficulty,
      reason: next === currentDifficulty ? 'already_at_minimum' : 'performance_below_target',
      sampleSize: sample.length,
      accuracy,
    };
  }

  if (accuracy >= increaseAccuracy) {
    const next = Math.min(5, currentDifficulty + 1);
    return {
      difficulty: next,
      changed: next !== currentDifficulty,
      reason: next === currentDifficulty ? 'already_at_maximum' : 'performance_above_target',
      sampleSize: sample.length,
      accuracy,
    };
  }

  return { difficulty: currentDifficulty, changed: false, reason: 'within_target_band', sampleSize: sample.length, accuracy };
}

export function getDifficultyRubric(level) {
  if (!DIFFICULTIES.includes(level)) throw new RangeError('difficulty must be an integer from 1 to 5');
  return DIFFICULTY_RUBRICS[level];
}

export function classifyObservedDifficulty({ level, correctCount, attemptCount }) {
  if (!DIFFICULTIES.includes(level)) throw new RangeError('difficulty must be an integer from 1 to 5');
  if (!Number.isInteger(correctCount) || !Number.isInteger(attemptCount) || attemptCount < 0 || correctCount < 0 || correctCount > attemptCount) {
    throw new RangeError('correctCount and attemptCount must be valid non-negative counts');
  }
  if (attemptCount < 30) return { status: 'insufficient_sample', observedSuccessRate: null };

  const observedSuccessRate = correctCount / attemptCount;
  const rubric = DIFFICULTY_RUBRICS[level];
  if (observedSuccessRate > rubric.maxSuccess) return { status: 'review_may_be_too_easy', observedSuccessRate };
  if (observedSuccessRate < rubric.minSuccess) return { status: 'review_may_be_too_hard_or_ambiguous', observedSuccessRate };
  return { status: 'within_calibration_band', observedSuccessRate };
}
