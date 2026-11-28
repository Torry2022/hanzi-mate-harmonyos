import test from 'node:test';
import assert from 'node:assert/strict';
import { fit, hit, span } from '../entry/src/main/ets/reading/Selection.ts';

// Deliberately interleave the right-hand poster with the notice in OCR order.
const lines = [
  { text:'请失主到门卫室认领。', x:40,y:130,w:280,h:26 },
  { text:'周六上午九点', x:630,y:75,w:200,h:30 },
  { text:'在小区门口捡到一串钥匙，', x:40,y:80,w:310,h:26 }
];
test('fit: landscape letterbox, portrait pillarbox, no hit in margins', () => {
  const v=fit(1000,500,400,500);
  assert.deepEqual(v,{x:0,y:150,scale:.4});
  assert.equal(hit(lines,v,32,190),2);
  assert.equal(hit(lines,v,32,40),-1);
  assert.deepEqual(fit(500,1000,500,400),{x:150,y:0,scale:.4});
  assert.equal(hit(lines,fit(1000,500,0,0),0,0),-1);
});
test('selection reads top to bottom, keeps a single line, excludes the poster', () => {
  assert.deepEqual(span(lines,0,0),[0]);
  for (const ids of [[0,2],[2,0]]) {
    const s=span(lines,...ids);
    assert.deepEqual(s,[2,0]);
    assert.equal(s.map(i=>lines[i].text).join(''),'在小区门口捡到一串钥匙，请失主到门卫室认领。');
  }
});
test('rejects cross-column endpoints, invalid IDs, and ambiguous same-row hits in a span', () => {
  assert.deepEqual(span(lines,2,1),[]);
  assert.deepEqual(span(lines,-1,2),[]);
  assert.deepEqual(span([...lines,{text:'另一块文字',x:85,y:83,w:80,h:26}],2,0),[]);
});
