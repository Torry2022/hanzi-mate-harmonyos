import test from 'node:test';
import assert from 'node:assert/strict';
import { canExtend, firstWholeTerm, preferWholeTerms, sourceWords } from '../entry/src/main/ets/learning/SourceWords.ts';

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

test('finds the saved term at its original position even when ICU splits it, without crossing gaps or cutting another term', () => {
  assert.deepEqual(firstWholeTerm(sourceWords('值班室认领。', [0,3,3,4,4,5]), ['认领']), {start:3,end:5,text:'认领'});
  assert.equal(firstWholeTerm(sourceWords('认，领', [0,1,2,3]), ['认领']), undefined);
  assert.equal(firstWholeTerm(sourceWords('自行人事安排', [0,2,2,4,4,6]), ['行人']), undefined);
});

test('shows a checked whole term in the picker without changing unrelated source tokens', () => {
  const words = sourceWords('请失主到门卫室认领。', [0,1,1,3,3,4,4,5,5,6,6,7,7,8,8,9]);
  assert.deepEqual(preferWholeTerms(words, ['失主', '认领']).map(w => w.text),
    ['请', '失主', '到', '门', '卫', '室', '认领']);
  assert.deepEqual(preferWholeTerms(sourceWords('认，领', [0,1,2,3]), ['认领']).map(w => w.text), ['认', '领']);
});
