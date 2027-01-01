import test from 'node:test';
import assert from 'node:assert/strict';
import { validateQuestion, normalizeForExactDuplicate, trigramSimilarity, findPotentialDuplicates } from '../packages/core/src/question-quality.js';
import { recommendNextDifficulty, classifyObservedDifficulty } from '../packages/core/src/difficulty.js';

const good = {
  category: 'science',
  difficulty: 2,
  type: 'multiple_choice',
  language: 'ar',
  question: 'ما الكوكب المعروف بلقب الكوكب الأحمر؟',
  correctAnswer: 'المريخ',
  options: ['الأرض', 'المريخ', 'الزهرة', 'عطارد'],
  explanation: 'يبدو سطح المريخ أحمر بسبب أكاسيد الحديد المنتشرة في تربته.',
  hints: ['فكر في كواكب المجموعة الشمسية', 'يرتبط لونه بأكاسيد الحديد', 'اسمه يبدأ بحرف الميم'],
  sources: [{
    title: 'NASA Solar System Exploration',
    url: 'https://science.nasa.gov/solar-system/',
    sourceType: 'official',
    reliabilityScore: 0.95,
    evidenceExcerpt: 'Mars is often called the Red Planet because of iron minerals in its soil.',
  }],
  verification: { verdict: 'pass', confidence: 0.97 },
  reviewerDecision: 'approve',
  difficultyAssessment: { reasoningSteps: 1, estimatedSuccessRate: 0.78, rationale: 'يتطلب استدعاء معلومة علمية مألوفة وخطوة ربط بسيطة.' },
  status: 'approved',
};

test('accepts a structurally complete approved question with evidence and quality gates', () => assert.equal(validateQuestion(good).valid, true));
test('rejects missing progressive hints', () => assert.match(validateQuestion({ ...good, hints: ['one'] }).errors.join(' '), /three distinct/));
test('rejects a multiple-choice answer absent from options', () => assert.match(validateQuestion({ ...good, correctAnswer: 'زحل' }).errors.join(' '), /match exactly one option/));
test('rejects approved questions without sources', () => assert.match(validateQuestion({ ...good, sources: [] }).errors.join(' '), /at least one evidence source/));
test('rejects approved questions without independent verification', () => assert.match(validateQuestion({ ...good, verification: { verdict: 'uncertain', confidence: 0.99 } }).errors.join(' '), /passing verification/));
test('rejects a hint that reveals the full answer', () => assert.match(validateQuestion({ ...good, hints: ['المريخ هو الاختيار', 'يرتبط لونه بأكاسيد الحديد', 'اسمه يبدأ بحرف الميم'] }).errors.join(' '), /reveals the complete answer/));
test('rejects a difficulty assessment that does not fit the selected rubric', () => assert.match(validateQuestion({ ...good, difficultyAssessment: { reasoningSteps: 5, estimatedSuccessRate: 0.2, rationale: 'يتطلب استدعاء معلومة علمية مألوفة وخطوة ربط بسيطة.' } }).errors.join(' '), /difficulty assessment/));
test('requires a qualified reviewer and strong textual evidence for Islamic content', () => {
  const islamic = { ...good, category: 'islamic', reviewerQualified: false, sources: [{ title: 'Primary text', sourceType: 'primary_text', url: 'https://example.org/source', evidenceExcerpt: 'نص مرجعي موثق يشرح أصل المعلومة ومحل الاستدلال.', reliabilityScore: 0.99 }] };
  assert.match(validateQuestion(islamic).errors.join(' '), /qualified human reviewer/);
});
test('requires an as-of timestamp for football facts', () => assert.match(validateQuestion({ ...good, category: 'football' }).errors.join(' '), /as-of timestamp/));
test('normalizes Arabic orthographic and diacritic variants for exact duplicate checks', () => {
  assert.equal(normalizeForExactDuplicate('أينَ تقعُ مكة؟'), normalizeForExactDuplicate('اين تقع مكه'));
});
test('detects exact and near-duplicate candidates', () => {
  assert.ok(trigramSimilarity('ما عاصمة اليمن؟', 'ما هي عاصمة اليمن؟') > 0.7);
  assert.equal(findPotentialDuplicates('ما عاصمة اليمن؟', ['ما عاصمة اليمن؟']).length, 1);
});
test('waits for five results before changing difficulty', () => {
  const result = recommendNextDifficulty({ currentDifficulty: 2, recentResults: [true, true, true] });
  assert.equal(result.difficulty, 2);
  assert.equal(result.reason, 'insufficient_sample');
});
test('increases one level after strong performance', () => assert.equal(recommendNextDifficulty({ currentDifficulty: 2, recentResults: [true, true, true, true, false] }).difficulty, 3));
test('decreases one level after weak performance', () => assert.equal(recommendNextDifficulty({ currentDifficulty: 4, recentResults: [false, false, true, false, true] }).difficulty, 3));
test('never decreases below level one or increases above level five', () => {
  assert.equal(recommendNextDifficulty({ currentDifficulty: 1, recentResults: [false, false, false, false, false] }).difficulty, 1);
  assert.equal(recommendNextDifficulty({ currentDifficulty: 5, recentResults: [true, true, true, true, true] }).difficulty, 5);
});
test('does not classify item difficulty from a tiny analytics sample', () => {
  assert.equal(classifyObservedDifficulty({ level: 3, correctCount: 4, attemptCount: 10 }).status, 'insufficient_sample');
});
test('flags an item whose observed success rate is far outside its difficulty band', () => {
  assert.equal(classifyObservedDifficulty({ level: 4, correctCount: 70, attemptCount: 100 }).status, 'review_may_be_too_easy');
});
