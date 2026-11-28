import { speechRecognizer } from '@kit.CoreSpeechKit';

// File-stream ASR. This test neither requests the microphone nor reads the real book.
export async function recogniseName(audio: Uint8Array, hotwords: string[]): Promise<string> {
  const engine = await speechRecognizer.createEngine({ language: 'zh-CN', online: 1 });
  const session = 'bookfixture';
  let feeding = false;
  let timer = -1;
  try {
    const heard = await new Promise<string>((resolve, reject) => {
      let last = '';
      timer = setTimeout(() => { reject(new Error('timed out')); }, 20000);
      engine.setListener({
        onStart: () => {
          if (feeding) return;
          feeding = true;
          let pos = 0;
          const next = (): void => {
            if (!feeding) return;
            try {
              // 40 ms at mono 16 kHz / 16 bit. Silence finishes the last frame.
              if (pos >= audio.length + 16000) { engine.finish(session); return; }
              const frame = new Uint8Array(1280);
              if (pos < audio.length) frame.set(audio.subarray(pos, pos + frame.length));
              engine.writeAudio(session, frame); pos += frame.length;
              setTimeout(next, 40);
            } catch { reject(new Error('file write failed')); }
          };
          next();
        },
        onEvent: () => {},
        onResult: (_, r) => { if (r.isFinal || r.isLast) last = r.result; },
        onComplete: () => resolve(last),
        onError: (_, code) => reject(new Error('ASR ' + String(code)))
      });
      const extra: Record<string, Object> = { 'recognitionMode': 1 };
      if (hotwords.length) extra['sessionGeneralLexicon'] = hotwords;
      engine.startListening({ sessionId: session,
        audioInfo: { audioType: 'pcm', sampleRate: 16000, soundChannel: 1, sampleBit: 16 },
        extraParams: extra });
    });
    return heard;
  } finally { feeding = false; clearTimeout(timer); engine.shutdown(); }
}
