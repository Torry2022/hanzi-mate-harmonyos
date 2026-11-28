import test from 'node:test';
import assert from 'node:assert/strict';
import { correctEntry, makeWord, needsNewEntry, recordPractice, reviewPlan } from '../entry/src/main/ets/learning/Words.ts';

function practiced() {
  const w = makeWord('温宁','楼上邻居',100);
  recordPractice(w,0,'answer',true,false,1000);
  return w;
}
test('correcting a note keeps the same spelling, identity and next practice', () => {
  const w = practiced(), other = makeWord('温凝','合唱队友',200);
  const rows = [other,w], plan = reviewPlan(w);
  const result = correctEntry(rows,w.added,' 温宁 ',' 原来的邻居 ',false,300);
  assert.equal(result, w); assert.deepEqual(rows,[other,w]);
  assert.equal(w.note,'原来的邻居'); assert.equal(w.history.length,1);
  assert.deepEqual(reviewPlan(w),plan); assert.equal(other.note,'合唱队友');
});
test('a practiced spelling is kept unless the user explicitly saves a second, fresh entry', () => {
  const w = practiced(), rows = [w], before = structuredClone(rows);
  assert.equal(needsNewEntry(w,'温凝'),true);
  assert.equal(correctEntry(rows,w.added,'温凝',w.note,false,100),undefined);
  assert.deepEqual(rows,before);
  const result = correctEntry(rows,w.added,'温凝',w.note,true,100);
  assert.deepEqual(rows[0],before[0]); assert.equal(rows.length,2);
  assert.equal(result.text,'温凝'); assert.notEqual(result.added,w.added);
  assert.equal(result.last,0); assert.equal(result.history,undefined);
});
test('unused spellings may be corrected; collisions, missing IDs and empty names change nothing', () => {
  const w=makeWord('温宁','同事',100), other=makeWord('温凝','邻居',200), rows=[w,other];
  assert.equal(correctEntry(rows,100,'温凝','同事',false,300),w);
  const before=structuredClone(rows);
  for (const [id,text,note] of [[100,'温凝','邻居'],[101,'温宁',''],[100,' ','备注']]) {
    assert.equal(correctEntry(rows,id,text,note,false,300),undefined);
    assert.deepEqual(rows,before);
  }
  assert.ok(needsNewEntry({...w,tries:1},'温宁')); // legacy entry without detailed history
});
