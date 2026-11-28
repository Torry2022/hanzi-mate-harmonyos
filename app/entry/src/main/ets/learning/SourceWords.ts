export interface SourceWord { start: number; end: number; text: string }

export function sourceWords(source: string, boundaries: number[]): SourceWord[] {
  const words: SourceWord[] = [];
  let previous = 0;
  for (let i = 0; i + 1 < boundaries.length; i += 2) {
    const start = boundaries[i], end = boundaries[i+1];
    if (start < previous || end <= start || end > source.length) continue;
    previous = end;
    const text = source.slice(start, end);
    if (text.length <= 32 && /[\u3400-\u9fff]/.test(text)) words.push({ start: start, end: end, text: text });
  }
  return words;
}

export function canExtend(words: SourceWord[], first: number, last: number): boolean {
  return first >= 0 && first <= last && last + 1 < words.length &&
    words[last].end === words[last+1].start && words[last+1].end - words[first].start <= 32;
}
