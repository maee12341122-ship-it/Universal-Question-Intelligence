export const CATEGORIES = Object.freeze(['culture', 'islamic', 'football', 'puzzles', 'science']);
export const DIFFICULTIES = Object.freeze([1, 2, 3, 4, 5]);
export const QUESTION_TYPES = Object.freeze(['multiple_choice', 'true_false', 'short_answer', 'logic_puzzle']);
export const STATUSES = Object.freeze(['draft', 'pending_review', 'verified', 'approved', 'rejected', 'needs_update']);

export function validateQuestion(input) {
  const errors = [];
  if (!input || typeof input !== 'object' || Array.isArray(input)) return { valid: false, errors: ['question must be an object'] };
  if (!CATEGORIES.includes(input.category)) errors.push('unsupported category');
  if (!DIFFICULTIES.includes(input.difficulty)) errors.push('difficulty must be an integer from 1 to 5');
  if (!QUESTION_TYPES.includes(input.type)) errors.push('unsupported question type');
  if (!['ar', 'en'].includes(input.language)) errors.push('language must be ar or en');
  if (typeof input.question !== 'string' || input.question.trim().length < 8) errors.push('question must contain at least 8 characters');
  if (typeof input.correctAnswer !== 'string' || !input.correctAnswer.trim()) errors.push('correctAnswer is required');
  if (!Array.isArray(input.hints) || input.hints.length !== 3 || input.hints.some(h => typeof h !== 'string' || !h.trim())) errors.push('exactly three non-empty hints are required');
  if (input.type === 'multiple_choice') {
    if (!Array.isArray(input.options) || input.options.length !== 4) errors.push('multiple-choice questions require exactly four options');
    else {
      const normalized = input.options.map(x => String(x).trim().toLocaleLowerCase());
      if (new Set(normalized).size !== 4) errors.push('options must be unique');
      if (!input.options.some(x => String(x).trim() === input.correctAnswer.trim())) errors.push('correctAnswer must match one option');
    }
  }
  if (input.status === 'approved' && (!Array.isArray(input.sources) || input.sources.length === 0)) errors.push('approved questions require at least one source');
  return { valid: errors.length === 0, errors };
}

export function normalizeForExactDuplicate(text) {
  return String(text ?? '')
    .normalize('NFKC')
    .toLocaleLowerCase()
    .replace(/[\u064B-\u065F\u0670]/g, '')
    .replace(/[أإآ]/g, 'ا')
    .replace(/ة/g, 'ه')
    .replace(/ى/g, 'ي')
    .replace(/[^\p{L}\p{N}\s]/gu, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}
