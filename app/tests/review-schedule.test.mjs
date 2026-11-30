import test from 'node:test';
import assert from 'node:assert/strict';
import { makeWord, orderForReview, recordPractice, reviewPlan, lessons } from '../entry/src/main/ets/learning/Words.ts';

const at = (day, hour = 0) => new Date(2026, 10, day, hour, 0).getTime();
const make = (text = '绕行') => ({...makeWord(text, '', at(1, 15)), learnedFromText: true});
function practice(w, day, action, right = false, retry = false) {
  recordPractice(w, reviewPlan(w).mode, action, right, retry, at(day, 23));
}

test('a saved word is due tomorrow and available voluntarily today; independent success earns three days', () => {
  const w = make();
  assert.deepEqual(orderForReview([w], at(1, 16)), []);
  assert.deepEqual(orderForReview([w], at(1, 16), true), [w]);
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
  assert.deepEqual(reviewPlan(w), { due: at(4), mode: 1 });
});

test('skipping is not an error, does not shorten an existing interval or disqualify a later answer', () => {
  const w = make();
  practice(w, 2, 'skip');
  assert.equal(w.tries, 0);
  assert.deepEqual(reviewPlan(w), { due: at(2), mode: 0 });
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
  assert.deepEqual(reviewPlan(w), { due: at(4), mode: 1 });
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
      recordPractice(w, reviewPlan(w).mode, 'answer', true, false, reviewPlan(w).due + 12 * 3600000);
    }
  }
  for (const w of lessons) assert.ok(!w.meaning.includes(w.text), 'scene question says its answer: ' + w.text);
});

test('independent due answers progress through 3, 7, 14 and 30 days, capped at 30', () => {
  const w = make('窗口');
  for (const days of [3,7,14,30,30]) {
    const before = reviewPlan(w);
    recordPractice(w, before.mode, 'answer', true, false, before.due + 23 * 3600000);
    const date = new Date(before.due); date.setDate(date.getDate() + days);
    assert.equal(reviewPlan(w).due, date.getTime());
  }
  assert.deepEqual(reviewPlan(JSON.parse(JSON.stringify(w))),reviewPlan(w));
});

test('early answers and a long absence neither advance nor reset a schedule', () => {
  const w = make('窗口');
  practice(w, 1, 'answer', true);
  assert.deepEqual(reviewPlan(w), { due: at(2), mode: 0 });
  practice(w, 2, 'answer', true);
  practice(w, 4, 'answer', true);
  assert.deepEqual(reviewPlan(w), { due: at(5), mode: 1 });
  assert.deepEqual(orderForReview([w],at(25)),[w]);
  practice(w, 25, 'answer', true);
  assert.deepEqual(reviewPlan(w), { due: at(32), mode: 0 });
});

test('an error is followed next day and recovery reduces one interval rather than erasing progress', () => {
  const w = make('窗口');
  practice(w,2,'answer',true); practice(w,5,'answer',true); practice(w,12,'answer',true);
  assert.deepEqual(reviewPlan(w),{due:at(26),mode:1});
  practice(w,26,'answer'); practice(w,26,'answer',true,true);
  assert.deepEqual(reviewPlan(w),{due:at(27),mode:1});
  practice(w,27,'answer',true);
  assert.deepEqual(reviewPlan(w),{due:at(34),mode:0});
});

test('hearing options is allowed; a prior cue, a scene alone or repeated listening answers cannot unlock seven days', () => {
  const sceneOnly = make();
  recordPractice(sceneOnly,2,'answer',true,false,at(2));
  assert.equal(reviewPlan(sceneOnly).due,at(3));
  recordPractice(sceneOnly,2,'answer',true,false,at(3));
  assert.equal(reviewPlan(sceneOnly).due,at(4));
  const w = make('窗口');
  for (const day of [2,5,8]) recordPractice(w,0,'answer',true,false,at(day));
  assert.equal(reviewPlan(w).due,at(11));
  recordPractice(w,1,'answer',true,false,at(11),{origin:'photo',priorCue:false,targetPreviewRequested:true});
  assert.equal(reviewPlan(w).due,at(18));
  const scene = make();
  practice(scene,2,'answer',true);practice(scene,5,'answer',true);practice(scene,12,'answer',true);
  assert.equal(reviewPlan(scene).mode,2);
  practice(scene,26,'answer',true);
  assert.deepEqual(reviewPlan(scene),{due:at(27),mode:0});
  practice(scene,27,'answer',true);
  assert.equal(reviewPlan(scene).due,at(57));
});
