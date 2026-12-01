export interface Word {
  learnedFromText?: boolean;
  text: string;
  note: string;
  added: number;
  tries: number;
  last: number;
  lastResult?: string;
  history?: Practice[];
}
// No source sentence, photo, voice recording or file identifier is saved.
export interface MaterialAttempt { origin: string; priorCue: boolean; targetPreviewRequested: boolean }
export interface Practice { when: number; mode: number; outcome: string; material?: MaterialAttempt }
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
  { text: '冷藏', meaning: '放进冰箱里保鲜，不是把它冻起来。', example: '这瓶果汁开封后请冷藏。',
    options: ['冷藏', '冷冻', '保存'], scene: '鲜奶请冷藏保存。' },
  { text: '行人', meaning: '走路的人。', example: '行人从西门进，车从北门进。',
    options: ['行人', '人行道', '车辆'], scene: '桥面有积水，行人请走便道。' }
];
interface NoticeTerm { text: string; meaning: string }
// A term can help explain a notice without becoming a lesson or a quiz.
const noticeTerms: NoticeTerm[] = [
  { text: '失主', meaning: '丢了东西的人。' },
  { text: '失物架', meaning: '专门放别人捡到的东西的架子。' },
  { text: '施工', meaning: '正在干工程活。' },
  { text: '开封', meaning: '把包装第一次打开。' },
  { text: '饮用', meaning: '喝。' },
  { text: '洗涤', meaning: '把衣物洗干净。' },
  { text: '不可漂白', meaning: '不能用漂白剂洗。' },
  { text: '取件码', meaning: '取包裹时要用的一组数字。' },
  { text: '领取', meaning: '去拿已经留好的东西。' },
  { text: '出示', meaning: '把东西拿出来，给对方看。' },
  { text: '恢复办理', meaning: '之前停了一阵，现在又能办了。' },
  { text: '暂停办理', meaning: '暂时不能办了。' }
];
export function meaningsInNotice(source: string): NoticeTerm[] {
  const known: NoticeTerm[] = lessons.map(w => ({text: w.text, meaning: w.meaning}));
  return known.concat(noticeTerms).filter(w => source.includes(w.text));
}
export function selectedMeaning(text: string): string {
  return lessons.find(w => w.text === text)?.meaning ?? noticeTerms.find(w => w.text === text)?.meaning ?? '';
}
export function makeWord(text: string, note: string, now: number): Word {
  return { text: text.trim(), note: note.trim(), added: now, tries: 0, last: 0, learnedFromText: false };
}
// Older entries did not store how they were added. Only an explicit learning
// action makes a word eligible; spelling, notes and past answers are not proof.
export function saveLearnedWord(rows: Word[], text: string, now: number): string {
  if (rows.some(w => w.text === text && w.learnedFromText)) return 'already';
  const existing = rows.find(w => w.text === text && !w.note);
  const word = existing ?? makeWord(text, '', Math.max(now, ...rows.map(w => w.added + 1)));
  word.learnedFromText = true;
  if (!existing) rows.push(word);
  return existing ? 'enrolled' : 'added';
}
export function needsNewEntry(w: Word, text: string): boolean {
  return w.text !== text.trim() && (!!w.last || w.tries > 0 || !!w.history?.length);
}
// Never transfer practice for one written form to a different one. The caller
// must explicitly offer saving a separate entry before taking that path.
export function correctEntry(rows: Word[], id: number, text: string, note: string,
  saveSeparate: boolean, now: number): Word | undefined {
  const old = rows.find(w => w.added === id);
  text = text.trim(); note = note.trim();
  if (!old || !text || rows.some(w => w.added !== id && w.text === text && w.note === note)) return undefined;
  if (needsNewEntry(old, text) !== saveSeparate) return undefined;
  if (!saveSeparate) {
    if (old.text !== text) old.learnedFromText = false;
    old.text = text; old.note = note; return old;
  }
  const next = makeWord(text, note, Math.max(now, ...rows.map(w => w.added + 1)));
  rows.push(next);
  return next;
}
// Use local calendar days: a late evening practice can be due the next morning.
function morning(time: number, days: number = 0): number {
  const d = new Date(time);
  return new Date(d.getFullYear(), d.getMonth(), d.getDate() + days).getTime();
}
interface ReviewPlan { due: number; mode: number }
export function reviewPlan(w: Word): ReviewPlan {
  const cycle = lessons.some(l => l.text === w.text && !!l.scene) ? [0,1,0,2] : [0,1];
  const intervals = [1,3,7,14,30];
  let due = morning(w.added, 1), step = 0, level = 0, creditedDay = -1, helpedDay = -1;
  let heardChoice = false, recovering = false;
  const history: Practice[] = w.history?.length ? w.history :
    w.last ? [{ when: w.last, mode: 0, outcome: w.lastResult ?? 'unknown' }] : [];
  for (const p of history) {
    const day = morning(p.when);
    if (p.outcome === 'skip') continue;
    if (p.outcome === 'correct' || p.outcome === 'repeat-correct') {
      if (day >= due && day !== creditedDay && day !== helpedDay && p.outcome === 'correct') {
        creditedDay = day; step++;
        // A scene can supplement recognition, not lengthen its interval.
        if (p.mode === 2) { due = morning(p.when, 1); continue; }
        if (p.mode === 1) heardChoice = true;
        level = recovering ? Math.max(0, level - 1) : Math.min(intervals.length - 1, level + 1);
        if (!heardChoice) level = Math.min(level, 1);
        recovering = false;
        due = morning(p.when, intervals[level]);
      }
    } else {
      // A retry, a revealed answer or an error warrants another visit, but
      // does not advance to a new question type or count as independent success.
      due = morning(p.when, 1); helpedDay = day; recovering = true;
    }
  }
  return { due: due, mode: cycle[step % cycle.length] };
}
interface ReviewEntry { word: Word; plan: ReviewPlan }
export function orderForReview(words: Word[], now: number = Date.now(), includeEarly: boolean = false): Word[] {
  const today = morning(now);
  const entries: ReviewEntry[] = words.filter(w => w.learnedFromText === true).map((word: Word): ReviewEntry => ({word: word, plan: reviewPlan(word)}));
  return entries.filter(e => includeEarly || e.plan.due <= today)
    .sort((a, b) => Number(a.plan.due > today) - Number(b.plan.due > today) ||
      a.plan.due - b.plan.due || a.word.last - b.word.last || a.word.added - b.word.added)
    .map(e => e.word);
}
export function recordPractice(row: Word, mode: number, action: string, correct: boolean, retry: boolean, now: number,
  material?: MaterialAttempt): void {
  const prior = (row.history ?? []).some(p => p.outcome !== 'skip' && morning(p.when) === morning(now)) ||
    (!!row.last && !row.history?.length && row.lastResult !== 'skip' && morning(row.last) === morning(now));
  if (!row.history?.length && row.last) {
    row.history = [{ when: row.last, mode: 0, outcome: row.lastResult ?? 'unknown' }];
  }
  if (!row.history) row.history = [];
  const result = correct ? 'correct' : 'incorrect';
  const outcome = action !== 'answer' ? action : (retry ? 'retry-' : material?.priorCue ? 'cued-' : prior ? 'repeat-' : '') + result;
  if (action === 'answer' && !retry) row.tries++;
  row.last = now; row.lastResult = outcome;
  const storedMaterial: MaterialAttempt | undefined = material ? {
    origin: material.origin, priorCue: material.priorCue,
    targetPreviewRequested: material.targetPreviewRequested
  } : undefined;
  row.history.push({ when: now, mode: mode, outcome: outcome, material: storedMaterial });
}
export function exerciseFor(w: Word): LessonItem | undefined {
  // Until two useful, checked alternatives are available, keep the word and
  // its due date without manufacturing a multiple-choice question.
  return lessons.find(l => l.text === w.text);
}
export function sceneTargets(text: string): string[] {
  if (text === '认领') return ['服务台','失主','认领'];
  if (text === '绕行') return ['维修','车辆','绕行'];
  if (text === '冷藏') return ['鲜奶','冷藏','保存'];
  if (text === '行人') return ['桥面','行人','便道'];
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
