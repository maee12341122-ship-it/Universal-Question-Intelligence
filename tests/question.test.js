import test from 'node:test';
import assert from 'node:assert/strict';
import { validateQuestion, normalizeForExactDuplicate } from '../packages/core/src/question.js';

const good = {
  category: 'science', difficulty: 2, type: 'multiple_choice', language: 'ar',
  question: 'ما الكوكب المعروف بالكوكب الأحمر؟', correctAnswer: 'المريخ',
  options: ['الأرض', 'المريخ', 'الزهرة', 'عطارد'],
  hints: ['ابحث في المجموعة الشمسية', 'يتميز بلونه المائل للحمرة', 'اسمه يبدأ بحرف الميم'],
  sources: [{ title: 'NASA Solar System Exploration', url: 'https://science.nasa.gov/solar-system/' }], status: 'approved'
};

test('accepts a structurally valid approved question', () => assert.equal(validateQuestion(good).valid, true));
test('rejects missing progressive hints', () => assert.match(validateQuestion({ ...good, hints: ['one'] }).errors.join(' '), /exactly three/));
test('rejects a multiple-choice answer absent from options', () => assert.match(validateQuestion({ ...good, correctAnswer: 'زحل' }).errors.join(' '), /must match one option/));
test('rejects approved questions without sources', () => assert.match(validateQuestion({ ...good, sources: [] }).errors.join(' '), /at least one source/));
test('normalizes common Arabic orthographic variants for exact duplicate checks', () => {
  assert.equal(normalizeForExactDuplicate('أينَ تقعُ مكة؟'), normalizeForExactDuplicate('اين تقع مكه'));
});
