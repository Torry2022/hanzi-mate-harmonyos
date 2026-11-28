import test from 'node:test';
import assert from 'node:assert/strict';
import { makeWord, orderForReview, lessons, exerciseFor, scenePieces, sceneTargets } from '../entry/src/main/ets/learning/Words.ts';
import { finalText } from '../entry/src/main/ets/learning/ExplainCheck.ts';

test('personal name can be rehearsed without inventing meaning or a scene', () => {
  const name = makeWord(' 王桂兰 ', '', 2), notice = makeWord('认领','',1);
  notice.last = 5;
  assert.deepEqual(orderForReview([notice,name]),[name,notice]);
  const q = exerciseFor(name);
  assert.equal(q.meaning,''); assert.equal(q.scene,'');
  assert.equal(new Set(q.options).size,3); assert.ok(q.options.includes(name.text));
});
test('scenario answers occur in the new text and preserve exact reading order', () => {
  for (const item of lessons) {
    assert.equal(scenePieces(item).join(''),item.scene);
    assert.ok(sceneTargets(item.text).includes(item.text));
  }
});
test('extracts final text from model output', () => {
  assert.equal(finalText('<think>test</think>\n改写：回答示例'),'回答示例');
  assert.equal(finalText('<think>unfinished'),'');
});

