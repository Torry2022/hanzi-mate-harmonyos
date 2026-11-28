import nativeReader from 'libreader_model.so';
import { Word, lessons } from './Words';
import { firstWholeTerm, sourceWords } from './SourceWords';

export interface NoticeQuestion {
  wordId: number;
  source: string;
  offset: number;
  origin: string;
  priorCue: boolean;
}

// Only offer vetted, distinguishable audio choices. A family member's name
// is not a vocabulary lesson, even if its spelling occurs inside the notice.
export function noticeQuestion(source: string, rows: Word[], origin: string, priorCue: boolean): NoticeQuestion | undefined {
  const tokens = sourceWords(source, nativeReader.wordSpans(source));
  const eligible = lessons.map(l => l.text).filter(s => {
    const matches = rows.filter(w => w.text === s);
    return matches.length === 1 && !matches[0].note;
  });
  const token = firstWholeTerm(tokens, eligible);
  if (!token) return undefined;
  return { wordId: rows.find(w => w.text === token.text)!.added, source: source, offset: token.start, origin: origin, priorCue: priorCue };
}
