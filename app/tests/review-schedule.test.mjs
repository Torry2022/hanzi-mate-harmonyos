import test from 'node:test';
import assert from 'node:assert/strict';
import { makeWord, orderForReview, recordPractice, reviewPlan, lessons } from '../entry/src/main/ets/learning/Words.ts';

const at = (day, hour = 0) => new Date(2026, 10, day, hour, 0).getTime();
const make = (text = '绕行') => ({...makeWord(text, '', at(1, 15)), learnedFromText: true});
function practice(w, day, action, right = false, retry = false) {
  recordPractice(w, reviewPlan(w).mode, action, right, retry, at(day, 23));
}

test('a newly saved word is available now; an independent answer is due on the third morning', () => {
  const w = make();
  assert.deepEqual(orderForReview([w], at(1, 16)), [w]);
  practice(w, 2, 'answer', true);
  assert.deepEqual(reviewPlan(w), { due: at(5), mode: 1 });
  for (const d of [2,3,4]) assert.deepEqual(orderForReview([w], at(d, 23)), []);
  assert.deepEqual(orderForReview([w], at(4), true), [w]);
  assert.deepEqual(orderForReview([w], at(5)), [w]);
  practice(w, 2, 'answer', true);
  assert.equal(w.lastResult, 'repeat-correct');
  assert.deepEqual(reviewPlan(w), { due: at(5), mode: 1 });
});

test('errors, hearing an answer, and retries do not advance a question', () => {
  const w = make();
  practice(w, 2, 'answer');
  practice(w, 2, 'answer', true, true);
  practice(w, 2, 'reveal');
  practice(w, 2, 'answer', true);
  assert.deepEqual(w.history.map(p => p.outcome), ['incorrect','retry-correct','reveal','repeat-correct']);
  assert.deepEqual(reviewPlan(JSON.parse(JSON.stringify(w))), { due: at(3), mode: 0 });
  practice(w, 3, 'answer', true);
  assert.deepEqual(reviewPlan(w), { due: at(6), mode: 1 });
});

test('skipping is not an error, does not shorten an existing interval or disqualify a later answer', () => {
  const w = make();
  practice(w, 2, 'skip');
  assert.equal(w.tries, 0);
  assert.deepEqual(reviewPlan(w), { due: at(3), mode: 0 });
  practice(w, 2, 'answer', true);
  practice(w, 3, 'skip');
  assert.deepEqual(reviewPlan(w), { due: at(5), mode: 1 });
  assert.equal(w.tries, 1);
});

test('older records without history keep their last result across an upgrade', () => {
  const w = { ...make(), last: at(2, 22), lastResult: 'reveal', tries: 1 };
  practice(w, 2, 'answer', true);
  assert.deepEqual(w.history.map(p => p.outcome), ['reveal','repeat-correct']);
  assert.equal(reviewPlan(w).mode, 0);
  w.history[1].outcome = 'correct'; // Older versions sometimes labelled a same-day second visit as independent.
  assert.deepEqual(reviewPlan(w), { due: at(3), mode: 0 });
});

test('notice recognition records option preview separately from a prior cue, without saving the material', () => {
  const w = make();
  recordPractice(w, 1, 'answer', true, false, at(2), { origin: 'sample', priorCue: true, targetPreviewRequested: true });
  assert.equal(w.lastResult, 'cued-correct');
  assert.deepEqual(reviewPlan(w), { due: at(3), mode: 0 });
  recordPractice(w, 1, 'answer', true, false, at(3), { origin: 'photo', priorCue: false, targetPreviewRequested: true });
  assert.deepEqual(reviewPlan(w), { due: at(6), mode: 1 });
  assert.deepEqual(JSON.parse(JSON.stringify(w.history)), [
    { when: at(2), mode: 1, outcome: 'cued-correct', material: { origin: 'sample', priorCue: true, targetPreviewRequested: true } },
    { when: at(3), mode: 1, outcome: 'correct', material: { origin: 'photo', priorCue: false, targetPreviewRequested: true } }
  ]);
});

test('listening stays the main exercise; only a word with a separate scene gets a scene question', () => {
  for (const [text, expected] of [['绕行',[0,1,0,2,0]], ['温宁',[0,1,0,1,0]]]) {
    const w = make(text);
    for (let i = 0; i < expected.length; i++) {
      assert.equal(reviewPlan(w).mode, expected[i]);
      practice(w, 2 + i * 3, 'answer', true);
    }
  }
  for (const w of lessons) assert.ok(!w.meaning.includes(w.text), 'scene question says its answer: ' + w.text);
});
