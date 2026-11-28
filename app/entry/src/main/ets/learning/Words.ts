export interface Word {
  text: string;
  note: string;
  added: number;
  tries: number;
  last: number;
  lastResult?: string;
  history?: Practice[];
}
export interface Practice { when: number; mode: number; outcome: string }
export interface LessonItem {
  text: string;
  meaning: string;
  example: string;
  options: string[];
  scene: string;
}
// Self-authored content, never inferred from a private photo.
export const lessons: LessonItem[] = [
  { text: '认领', meaning: '把自己丢的东西领回来。', example: '有人捡到一把雨伞，请失主到服务台认领。',
    options: ['领取', '认领', '招领'], scene: '服务台有一把雨伞，请失主前来认领。' },
  { text: '绕行', meaning: '这条路走不了，换一条路走。', example: '前方施工，请行人绕行。',
    options: ['通行', '绕行', '行人'], scene: '路面维修，车辆请绕行。' },
  { text: '冷藏', meaning: '放在冰箱的冷藏室里保存，不是放进冷冻室。', example: '这瓶果汁开封后请冷藏。',
    options: ['冷藏', '冷冻', '保存'], scene: '鲜奶请冷藏保存。' }
];
export function makeWord(text: string, note: string, now: number): Word {
  return { text: text.trim(), note: note.trim(), added: now, tries: 0, last: 0 };
}
export function orderForReview(words: Word[]): Word[] {
  return words.slice()
    .sort((a: Word, b: Word) => a.last - b.last || a.added - b.added);
}
export function exerciseFor(w: Word): LessonItem {
  const known = lessons.find(l => l.text === w.text);
  if (known) return known;
  // The verified written form alone is enough to rehear a custom name; do not invent its meaning.
  const choices = [w.text].concat(['出口','服务台','通道'].filter(s => s !== w.text).slice(0,2));
  return { text: w.text, meaning: w.note, example: '', options: choices, scene: '' };
}
export function sceneTargets(text: string): string[] {
  if (text === '认领') return ['服务台','失主','认领'];
  if (text === '绕行') return ['维修','车辆','绕行'];
  if (text === '冷藏') return ['鲜奶','冷藏','保存'];
  return [];
}
export function scenePieces(item: LessonItem): string[] {
  const words = sceneTargets(item.text);
  let tail = item.scene;
  const parts: string[] = [];
  for (const word of words) {
    const at = tail.indexOf(word);
    if (at < 0) return [];
    if (at) parts.push(tail.substring(0, at));
    parts.push(word);
    tail = tail.substring(at + word.length);
  }
  if (tail) parts.push(tail);
  return parts;
}
