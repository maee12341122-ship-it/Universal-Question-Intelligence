export const CATEGORIES = Object.freeze(['culture', 'islamic', 'football', 'puzzles', 'science']);
export const DIFFICULTIES = Object.freeze([1, 2, 3, 4, 5]);
export const QUESTION_TYPES = Object.freeze(['multiple_choice', 'true_false', 'short_answer', 'logic_puzzle']);
export const STATUSES = Object.freeze(['draft', 'pending_review', 'verified', 'approved', 'rejected', 'needs_update']);
export const SOURCE_TYPES = Object.freeze(['official', 'academic', 'primary_text', 'reference', 'other']);

export const DIFFICULTY_RUBRICS = Object.freeze({
  1: Object.freeze({ label: 'very_easy', minSteps: 0, maxSteps: 1, minSuccess: 0.80, maxSuccess: 0.97 }),
  2: Object.freeze({ label: 'easy', minSteps: 1, maxSteps: 2, minSuccess: 0.68, maxSuccess: 0.88 }),
  3: Object.freeze({ label: 'medium', minSteps: 2, maxSteps: 3, minSuccess: 0.48, maxSuccess: 0.72 }),
  4: Object.freeze({ label: 'hard', minSteps: 3, maxSteps: 5, minSuccess: 0.28, maxSuccess: 0.55 }),
  5: Object.freeze({ label: 'very_hard', minSteps: 4, maxSteps: 8, minSuccess: 0.10, maxSuccess: 0.35 }),
});

export function normalizeForExactDuplicate(value) {
  return String(value ?? '')
    .normalize('NFKC')
    .toLocaleLowerCase()
    .replace(/[\u064B-\u065F\u0670\u0640]/g, '')
    .replace(/[أإآ]/g, 'ا')
    .replace(/ة/g, 'ه')
    .replace(/ى/g, 'ي')
    .replace(/ؤ/g, 'و')
    .replace(/ئ/g, 'ي')
    .replace(/[^\p{L}\p{N}\s]/gu, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

function characterTrigrams(value) {
  const normalized = normalizeForExactDuplicate(value);
  if (normalized.length < 3) return new Set(normalized ? [normalized] : []);
  const grams = new Set();
  for (let index = 0; index <= normalized.length - 3; index += 1) {
    grams.add(normalized.slice(index, index + 3));
  }
  return grams;
}

export function trigramSimilarity(left, right) {
  const a = characterTrigrams(left);
  const b = characterTrigrams(right);
  if (a.size === 0 || b.size === 0) return 0;
  let intersection = 0;
  for (const item of a) if (b.has(item)) intersection += 1;
  return (2 * intersection) / (a.size + b.size);
}

export function findPotentialDuplicates(question, existingQuestions = [], threshold = 0.82) {
  const normalized = normalizeForExactDuplicate(question);
  return existingQuestions
    .map((candidate) => {
      const candidateText = typeof candidate === 'string' ? candidate : candidate?.question;
      const score = trigramSimilarity(normalized, candidateText);
      return { candidate, score };
    })
    .filter(({ candidate, score }) => {
      const candidateText = typeof candidate === 'string' ? candidate : candidate?.question;
      return normalizeForExactDuplicate(candidateText) === normalized || score >= threshold;
    })
    .sort((a, b) => b.score - a.score);
}

function isHttpUrl(value) {
  try {
    const url = new URL(value);
    return url.protocol === 'https:' || url.protocol === 'http:';
  } catch {
    return false;
  }
}

export function validateQuestion(input, options = {}) {
  const errors = [];
  const warnings = [];
  const checks = {};

  if (!input || typeof input !== 'object' || Array.isArray(input)) {
    return { valid: false, errors: ['question must be an object'], warnings, checks };
  }

  if (!CATEGORIES.includes(input.category)) errors.push('unsupported category');
  if (!DIFFICULTIES.includes(input.difficulty)) errors.push('difficulty must be an integer from 1 to 5');
  if (!QUESTION_TYPES.includes(input.type)) errors.push('unsupported question type');
  if (!['ar', 'en'].includes(input.language)) errors.push('language must be ar or en');
  if (typeof input.question !== 'string' || input.question.trim().length < 8) errors.push('question must contain at least 8 characters');
  if (typeof input.correctAnswer !== 'string' || !input.correctAnswer.trim()) errors.push('correctAnswer is required');

  const hints = Array.isArray(input.hints) ? input.hints : [];
  const normalizedHints = hints.map(normalizeForExactDuplicate);
  checks.hints = hints.length === 3 && normalizedHints.every(Boolean) && new Set(normalizedHints).size === 3;
  if (!checks.hints) errors.push('exactly three distinct non-empty progressive hints are required');
  if (hints.some((hint) => typeof hint !== 'string' || hint.trim().length > 240)) errors.push('each hint must be text no longer than 240 characters');

  const normalizedAnswer = normalizeForExactDuplicate(input.correctAnswer);
  if (normalizedAnswer.length >= 4 && normalizedHints.some((hint) => hint.includes(normalizedAnswer))) {
    errors.push('a hint reveals the complete answer');
  }

  if (input.type === 'multiple_choice') {
    if (!Array.isArray(input.options) || input.options.length !== 4) {
      errors.push('multiple-choice questions require exactly four options');
    } else {
      const normalizedOptions = input.options.map(normalizeForExactDuplicate);
      if (normalizedOptions.some((option) => !option) || new Set(normalizedOptions).size !== 4) {
        errors.push('multiple-choice options must be non-empty and unique');
      }
      if (!normalizedOptions.includes(normalizedAnswer)) errors.push('correctAnswer must match exactly one option');
    }
  }

  if (input.type === 'true_false' && !['true', 'false', 'صح', 'صحيح', 'خطأ', 'خاطئ'].includes(normalizeForExactDuplicate(input.correctAnswer))) {
    errors.push('true_false correctAnswer must be true/false or صح/خطأ');
  }

  const isApproved = input.status === 'approved';
  if (isApproved) {
    if (typeof input.explanation !== 'string' || input.explanation.trim().length < 15) {
      errors.push('approved questions require a useful explanation of at least 15 characters');
    }

    const sources = Array.isArray(input.sources) ? input.sources : [];
    if (sources.length === 0) errors.push('approved questions require at least one evidence source');
    if (sources.some((source) => {
      if (!source || typeof source.title !== 'string' || !source.title.trim()) return true;
      if (!SOURCE_TYPES.includes(source.sourceType)) return true;
      if (!(typeof source.url === 'string' && isHttpUrl(source.url)) && !(typeof source.evidenceExcerpt === 'string' && source.evidenceExcerpt.trim().length >= 20)) return true;
      return Number(source.reliabilityScore ?? 0) < 0.65;
    })) errors.push('each source must have a valid title/type, URL or evidence excerpt, and reliability score >= 0.65');

    if (!input.verification || input.verification.verdict !== 'pass' || Number(input.verification.confidence) < 0.9) {
      errors.push('approved questions require a passing verification run with confidence >= 0.90');
    }
    if (input.reviewerDecision !== 'approve') errors.push('approved questions require an explicit human approval');

    const rubric = DIFFICULTY_RUBRICS[input.difficulty];
    const assessment = input.difficultyAssessment;
    if (!rubric || !assessment || !Number.isInteger(assessment.reasoningSteps)
      || assessment.reasoningSteps < rubric.minSteps || assessment.reasoningSteps > rubric.maxSteps
      || typeof assessment.rationale !== 'string' || assessment.rationale.trim().length < 20
      || !Number.isFinite(assessment.estimatedSuccessRate)
      || assessment.estimatedSuccessRate < rubric.minSuccess || assessment.estimatedSuccessRate > rubric.maxSuccess) {
      errors.push('difficulty assessment is missing or inconsistent with the selected difficulty rubric');
    }

    if (input.category === 'islamic') {
      const hasSuitableEvidence = sources.some((source) =>
        ['primary_text', 'academic', 'official'].includes(source.sourceType)
        && typeof source.evidenceExcerpt === 'string'
        && source.evidenceExcerpt.trim().length >= 20);
      if (!hasSuitableEvidence) errors.push('Islamic questions require primary-text or academic/official evidence excerpts');
      if (input.reviewerQualified !== true) errors.push('Islamic questions require a qualified human reviewer');
    }

    if (input.category === 'football' && !input.asOf) errors.push('football facts require an as-of timestamp');
    if (input.validUntil && Number.isFinite(Date.parse(input.validUntil)) && Date.parse(input.validUntil) <= Date.now()) {
      errors.push('approved question is expired');
    }

    const duplicates = findPotentialDuplicates(input.question, options.existingQuestions ?? [], options.similarityThreshold ?? 0.82);
    if (duplicates.length) errors.push('exact or near duplicate requires manual resolution');
    checks.evidence = sources.length > 0;
    checks.verification = input.verification?.verdict === 'pass' && Number(input.verification?.confidence) >= 0.9;
    checks.humanReview = input.reviewerDecision === 'approve';
    checks.difficulty = !errors.some((error) => error.startsWith('difficulty assessment'));
  } else if (!Array.isArray(input.sources) || input.sources.length === 0) {
    warnings.push('no evidence sources attached yet; evidence is mandatory before publication');
  }

  return { valid: errors.length === 0, errors, warnings, checks };
}
