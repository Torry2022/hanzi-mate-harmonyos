import { speechRecognizer } from '@kit.CoreSpeechKit';
import { abilityAccessCtrl, common } from '@kit.AbilityKit';
import { i18n } from '@kit.LocalizationKit';
import { Word } from './Words';

// Match against the user's entries, not an LLM's guess about a person's identity.
export function matches(words: Word[], heard: string): Word[] {
  const clean = heard.trim().replace(/[。！？!?，,\s]/g, '');
  if (!clean) return [];
  const latin = i18n.Transliterator.getInstance('Han-Latin');
  const key = latin.transform(clean).replace(/\s/g, '');
  return words.filter(w => w.text === clean || w.note === clean ||
    latin.transform(w.text).replace(/\s/g, '') === key);
}

function sessionLexicon(words: Word[]): string[] {
  const lexicon: string[] = [];
  for (let i = words.length - 1; i >= 0 && lexicon.length < 200; i--) {
    const candidates: string[] = [words[i].text, words[i].note];
    for (const candidate of candidates) {
      const text = candidate.trim();
      if (text.length >= 2 && text.length <= 20 && !lexicon.includes(text)) lexicon.push(text);
      if (lexicon.length === 200) break;
    }
  }
  return lexicon;
}

export class SpokenLookup {
  private version: number = 0;
  private engine?: speechRecognizer.SpeechRecognitionEngine;
  close(): void {
    this.version++;
    const e = this.engine;
    this.engine = undefined;
    if (e) { try { e.shutdown(); } catch {} }
  }
  async start(ctx: common.UIAbilityContext, words: Word[], result: (s: string) => void,
    error: (s: string) => void, prompt: (ready: () => void) => void, listening: () => void): Promise<void> {
    this.close();
    const n = this.version;
    let last: string = '';
    try {
      const p = await abilityAccessCtrl.createAtManager().requestPermissionsFromUser(ctx, ['ohos.permission.MICROPHONE']);
      if (n !== this.version) return;
      if (p.authResults[0] !== 0) { error('没有开启麦克风。可以直接浏览本里的字词。'); return; }
      const e = await speechRecognizer.createEngine({ language: 'zh-CN', online: 1 });
      if (n !== this.version) { e.shutdown(); return; }
      this.engine = e;
      e.setListener({
        onStart: () => { if (n === this.version) listening(); }, onEvent: () => {},
        onResult: (_, r) => { if (n === this.version && (r.isFinal || r.isLast) && r.result) last = r.result; },
        onComplete: () => { if (n === this.version) { this.close(); result(last); } },
        onError: () => { if (n === this.version) { this.close(); error('这次没听清，可以再说一次，也可以浏览字词。'); } }
      });
      let started = false;
      prompt(() => {
        if (n !== this.version || started) return;
        started = true;
        try {
          e.startListening({ sessionId: 'book' + n,
            audioInfo: { audioType: 'pcm', sampleRate: 16000, soundChannel: 1, sampleBit: 16 },
            extraParams: { 'recognitionMode': 0, 'vadEnd': 1000,
              'sessionGeneralLexicon': sessionLexicon(words) } });
        } catch {
          this.close(); error('当前不能语音查找，可以浏览字词。');
        }
      });
    } catch {
      if (n === this.version) { this.close(); error('当前不能语音查找，可以浏览字词。'); }
    }
  }
}
