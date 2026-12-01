import test from 'node:test';
import assert from 'node:assert/strict';
import { makeWord, saveLearnedWord, orderForReview, recordPractice, lessons, exerciseFor, scenePieces, sceneTargets, meaningsInNotice, selectedMeaning } from '../entry/src/main/ets/learning/Words.ts';
import { finalText } from '../entry/src/main/ets/learning/FinalText.ts';

test('manual and unmarked entries remain in the book but never enter either review queue', () => {
  const rows = [makeWord(' 王桂兰 ', '邻居', 1), makeWord('认领','',2), makeWord('钥匙','',3)];
  delete rows[2].learnedFromText;
  rows[2].tries = 1;
  for (const early of [false,true]) assert.deepEqual(orderForReview(rows, Date.now(), early),[]);
  assert.equal(saveLearnedWord(rows,'认领',4),'enrolled');
  assert.equal(saveLearnedWord(rows,'认领',5),'already');
  assert.equal(saveLearnedWord(rows,'施工',6),'added');
  const restored = JSON.parse(JSON.stringify(rows));
  assert.deepEqual(restored.map(w=>w.text),['王桂兰','认领','钥匙','施工']);
  assert.deepEqual(orderForReview(restored).map(w=>w.text),['认领','施工']);
  assert.equal(exerciseFor(restored[3]),undefined);
  assert.ok(orderForReview(restored).includes(restored[3]), 'its due date remains even when no checked question exists');
});

test('saved learning records exclude the source material and media identifiers', () => {
  const rows = [];
  assert.equal(saveLearnedWord(rows, '认领', 1), 'added');
  recordPractice(rows[0], 0, 'answer', true, false, 2,
    { origin: 'photo', priorCue: false, targetPreviewRequested: false,
      source: '在小区门口捡到一串钥匙', photoUri: 'private-photo', recording: 'private-audio' });
  const saved = JSON.parse(JSON.stringify(rows));
  assert.deepEqual(Object.keys(saved[0].history[0].material).sort(),
    ['origin', 'priorCue', 'targetPreviewRequested']);
  assert.equal(JSON.stringify(saved).includes('在小区门口捡到一串钥匙'), false);
  assert.equal(JSON.stringify(saved).includes('photoUri'), false);
  assert.equal(JSON.stringify(saved).includes('recording'), false);
});

test('unknown words never receive unrelated filler choices', () => {
  for (const text of ['施工','钥匙','窗口','王桂兰']) {
    const word = {...makeWord(text,'',1),learnedFromText:true};
    assert.equal(exerciseFor(word),undefined);
    assert.equal(word.history,undefined);
  }
  for (const lesson of lessons) assert.equal(exerciseFor({...makeWord(lesson.text,'',1),learnedFromText:true}),lesson);
});
test('a manual entry with a note stays separate when the same spelling is learned from text', () => {
  const manual = makeWord('绕行','常见路牌',1), rows = [manual];
  assert.equal(saveLearnedWord(rows,'绕行',2),'added');
  assert.deepEqual(orderForReview(rows),[rows[1]]);
  assert.equal(manual.learnedFromText,false);
  assert.equal(manual.note,'常见路牌');
});
test('scenario answers occur in the new text and preserve exact reading order', () => {
  for (const item of lessons) {
    assert.equal(scenePieces(item).join(''),item.scene);
    assert.ok(sceneTargets(item.text).includes(item.text));
  }
});
test('deliver the final answer without judging or rewriting its wording', () => {
  assert.equal(finalText('<think>test</think>\n改写：回答示例'),'改写：回答示例');
  assert.equal(finalText('<think>unfinished'),'');
  assert.equal(finalText('社区活动室这周五又开放了。'),'社区活动室这周五又开放了。');
  assert.equal(finalText('“**去写着“服务台”的窗口。**”'),'“**去写着“服务台”的窗口。**”');
});
test('notice meanings match the selected phrase without making it a quiz or guessing a reopening date', () => {
  assert.deepEqual(meaningsInNotice('社区服务台暂停办理业务。').map(w => w.meaning),['暂时不能办了。']);
  assert.deepEqual(meaningsInNotice('窗帘恢复原状。'),[]);
  assert.deepEqual(meaningsInNotice('失主请到服务台认领。').map(w => w.text),['认领','失主']);
  assert.ok(!lessons.some(w => w.text === '暂停办理'));
});
test('authored glossary includes the selected instruction across document pairs', () => {
  for (const [show,optional] of [['借书证','身份证'],['身份证','借书证'],['学生证','公交卡']]) {
    const src = '进活动室请出示'+show+'，不用带'+optional+'。';
    assert.deepEqual(meaningsInNotice(src).map(w => w.text),['出示']);
  }
});

test('authored glossary covers common written terms across sample materials', () => {
  assert.deepEqual(meaningsInNotice('失物架上有一副眼镜，请到值班室认领。').map(w => w.text), ['认领', '失物架']);
  assert.deepEqual(meaningsInNotice('这瓶鲜奶开封后请冷藏，2天内饮用完。').map(w => w.text), ['冷藏', '开封', '饮用']);
  assert.deepEqual(meaningsInNotice('深色衣物和浅色衣物分开洗涤，不可漂白。').map(w => w.text),
    ['洗涤', '不可漂白']);
  assert.deepEqual(meaningsInNotice('取件码是1862，请在24小时内领取。').map(w => w.text), ['取件码', '领取']);
});

test('a selected written term can be explained without reading an unrelated term or inventing a meaning', () => {
  assert.equal(selectedMeaning('施工'), '正在干工程活。');
  assert.equal(selectedMeaning('行人'), '走路的人。');
  assert.equal(selectedMeaning('认'), '');
  assert.equal(selectedMeaning('请失主到门卫室认领'), '');
  assert.equal(selectedMeaning('温宁'), '');
});
