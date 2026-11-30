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

// Prefer a checked whole term when the tokenizer split it into adjacent
// characters. Other tokens stay available and no punctuation is crossed.
export function preferWholeTerms(words: SourceWord[], allowed: string[]): SourceWord[] {
  const result: SourceWord[] = [];
  for (let i = 0; i < words.length; i++) {
    let text = words[i].text;
    let best = allowed.includes(text) ? i : -1;
    for (let j = i; allowed.some(s => s.startsWith(text)) && canExtend(words, i, j); j++) {
      text += words[j + 1].text;
      if (allowed.includes(text)) best = j + 1;
    }
    if (best > i) {
      result.push({ start: words[i].start, end: words[best].end,
        text: words.slice(i, best + 1).map(w => w.text).join('') });
      i = best;
    } else {
      result.push(words[i]);
    }
  }
  return result;
}

// ICU may return 认 / 领. Match the saved spelling across whole adjacent
// tokens, never part of another token or across a gap in the original.
export function firstWholeTerm(words: SourceWord[], allowed: string[]): SourceWord | undefined {
  for (let i = 0; i < words.length; i++) {
    let text = words[i].text;
    for (let j = i; ; j++) {
      if (allowed.includes(text)) return { start: words[i].start, end: words[j].end, text: text };
      if (!allowed.some(s => s.startsWith(text)) || !canExtend(words, i, j)) break;
      text += words[j+1].text;
    }
  }
  return undefined;
}
