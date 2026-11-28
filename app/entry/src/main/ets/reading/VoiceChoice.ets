import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { textToSpeech } from '@kit.CoreSpeechKit';

export const defaultVoice: number = 13;
let current: number = defaultVoice;
let settings: preferences.Preferences | undefined = undefined;

export function loadVoiceChoice(ctx: common.Context): void {
  try {
    settings = preferences.getPreferencesSync(ctx, { name: 'reading-voice' });
    const stored = settings.getSync('person', defaultVoice);
    if (typeof stored === 'number') current = stored;
  } catch { current = defaultVoice; }
}
export function chosenVoice(): number { return current; }
export async function saveVoice(person: number): Promise<void> {
  if (!settings) throw new Error('settings unavailable');
  settings.putSync('person', person);
  await settings.flush();
  current = person;
}

export async function deviceVoices(): Promise<number[]> {
  const engine = await textToSpeech.createEngine({ language: 'zh-CN', person: defaultVoice, online: 1 });
  try {
    const rows = await engine.listVoices({ requestId: 'readingVoices', online: 1 });
    const ids = [defaultVoice]; // opening this offline engine already succeeded
    for (const row of rows) {
      if (row.language.replace('_','-').toLowerCase() !== 'zh-cn' || row.status !== 'INSTALLED') continue;
      const id = row.person === 0 ? defaultVoice : row.person;
      if (!ids.includes(id)) ids.push(id);
    }
    return ids;
  } finally { engine.shutdown(); }
}
