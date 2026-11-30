import { textToSpeech } from '@kit.CoreSpeechKit';
import { chosenVoice, defaultVoice } from './VoiceChoice';

// Only the latest request may start speaking or report status, including while
// the offline engine is starting. No OCR text is logged or stored here.
export class Voice {
  private ticket: number = 0;
  private engine?: textToSpeech.TextToSpeechEngine;
  private pending?: Promise<textToSpeech.TextToSpeechEngine>;
  private done?: (ok: boolean) => void;
  private person: number = -1;

  stop(): void {
    this.ticket++;
    this.done = undefined;
    try { this.engine?.stop(); }
    catch { /* A failed stop must not trap the user on the current page. */ }
  }

  private async open(person: number): Promise<textToSpeech.TextToSpeechEngine> {
    const e = await textToSpeech.createEngine({ language: 'zh-CN', person: person, online: 1 });
    e.setListener({
      onStart: () => {},
      onStop: () => {},
      onComplete: (id, r) => {
        if (id === String(this.ticket) && r.type === 1) this.done?.(true);
      },
      onError: (id) => { if (id === String(this.ticket)) this.done?.(false); }
    });
    return e;
  }

  async say(text: string, done: (ok: boolean) => void, preview?: number): Promise<void> {
    const person = preview ?? chosenVoice();
    if (person !== this.person) { this.close(); this.person = person; }
    this.stop();
    const id = this.ticket;
    this.done = done;
    try {
      if (!this.pending) {
        this.pending = this.open(person).catch(() => {
          if (preview !== undefined || person === defaultVoice) throw new Error('voice unavailable');
          return this.open(defaultVoice);
        });
      }
      const e = await this.pending;
      if (id !== this.ticket) return;
      this.engine = e;
      e.speak(text, { requestId: String(id), extraParams: { 'playType': 1 } });
    } catch {
      if (id === this.ticket) {
        if (!this.engine) this.pending = undefined;
        done(false);
      }
    }
  }

  close(): void {
    this.stop();
    const p = this.pending;
    this.pending = undefined;
    this.engine = undefined;
    p?.then(e => e.shutdown()).catch(() => {});
  }
}
