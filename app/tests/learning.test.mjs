import test from 'node:test';
import assert from 'node:assert/strict';
import { makeWord, orderForReview, lessons, exerciseFor, scenePieces, sceneTargets, meaningsInNotice } from '../entry/src/main/ets/learning/Words.ts';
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
  assert.equal(finalText('“**去写着“服务台”的窗口。**”'),'去写着“服务台”的窗口。');
});


test('notice meanings match the selected phrase without making it a quiz or guessing a reopening date', () => {
  assert.deepEqual(meaningsInNotice('社区服务台暂停办理业务。').map(w => w.meaning),['暂时不能办了。']);
  assert.deepEqual(meaningsInNotice('窗帘恢复原状。'),[]);
  assert.deepEqual(meaningsInNotice('失主请到服务台认领。').map(w => w.text),['认领','失主']);
  assert.ok(!lessons.some(w => w.text === '暂停办理'));
});
