import test from 'node:test';
import assert from 'node:assert/strict';
import { canExtend, sourceWords } from '../entry/src/main/ets/learning/SourceWords.ts';

test('can join adjacent words from the source but cannot bridge punctuation or numbers', () => {
  const words = sourceWords('旧门牌，东门12号', [0,1, 1,3, 3,4, 4,6, 6,8, 8,9]);
  assert.deepEqual(words.map(w => w.text), ['旧','门牌','东门','号']);
  assert.equal(canExtend(words,0,0), true);
  assert.equal(canExtend(words,0,1), false);
  assert.equal(canExtend(words,2,2), false);
  assert.equal(canExtend(words,3,3), false);
});

test('offsets refer to original UTF-16 text; reject overlapping and out-of-range segments', () => {
  const words = sourceWords('🔑钥匙', [0,2, 2,4, 3,4, 4,9]);
  assert.deepEqual(words,[{ start:2, end:4, text:'钥匙' }]);
});
