import { abilityDelegatorRegistry, TestRunner } from '@kit.TestKit';
import { cancelExplanation, explainLocal } from '../../../main/ets/learning/LocalExplain';
import { matches } from '../../../main/ets/learning/SpokenLookup';
import { makeWord } from '../../../main/ets/learning/Words';
import { recogniseName } from './SpokenNameFixture';
import nativeReader from 'libreader_model.so';
import { checkOrientation } from './PhotoOrientation';

// These public fixtures are compiled into the test module only. No user photo,
// query, contact or saved word is read. Expected facts never enter the prompt.
export default class OpenHarmonyTestRunner implements TestRunner {
  onPrepare(): void {}
  async onRun(): Promise<void> {
    const d = abilityDelegatorRegistry.getAbilityDelegator();
    const params = abilityDelegatorRegistry.getArguments().parameters;
    const suite = params['class'] || params['-s class'];
    if (suite === 'PhotoOrientation') {
      try { await checkOrientation(); } catch (e) { await d.finishTest('PHOTO_ORIENTATION ' + (e as Error).message, 1); }
      return;
    }
    if (suite === 'CancelNotice') {
      try {
        const ctx = d.getAppContext().createModuleContext('entry');
        const start = Date.now();
        const first = explainLocal(ctx,'在小区门口捡到一串钥匙，请失主到门卫室认领。')
          .then((_value: string) => 'finished', (e: Error) => e.message);
        while (!nativeReader.decoding() && Date.now() - start < 60000) {
          await new Promise<void>(resolve => { setTimeout(resolve, 50); });
        }
        if (!nativeReader.decoding()) {
          cancelExplanation(); await first; await d.finishTest('CANCEL_NOTICE decode phase not observed', 1); return;
        }
        const stopped = Date.now();
        cancelExplanation();
        const second = explainLocal(ctx,'周三11点起，社区服务台恢复办理业务。')
          .then((s: string) => s.length > 0);
        const old = await first;
        const release = Date.now() - stopped;
        const next = await second;
        await d.print('Decode observed at ' + (stopped - start) + ' ms; OLD ' + old + '; release after ' + release + ' ms; NEXT ' + next + '\n');
        const pass = old === 'explanation cancelled' && release < 8000 && next;
        await d.finishTest(pass ? 'CANCEL_NOTICE PASS' : 'CANCEL_NOTICE failed', pass ? 0 : 1);
      } catch (e) { await d.finishTest('CANCEL_NOTICE ' + (e as Error).message, 1); }
      return;
    }
    if (suite === 'BookAudio' || suite === 'BookAudioNoHints') {
      try {
        const r = d.getAppContext().createModuleContext('entry_test').resourceManager;
        const rows = [makeWord('温宁','楼上邻居',1), makeWord('温凝','合唱队友',2),
          makeWord('王桂兰', '以前的同事', 3), makeWord('王桂蓝', '种菜的朋友', 4)];
        const words: string[] = suite === 'BookAudio' ? rows.map(w => w.text) : [];
        const name = await recogniseName(await r.getRawFileContent('spoken_name.pcm'), words);
        const byName = matches(rows, name);
        await d.print('Name: ' + name + '; matches: ' + byName.length + '\n');
        const note = await recogniseName(await r.getRawFileContent('spoken_note.pcm'), words);
        const byNote = matches(rows, note);
        await d.print('Note: ' + note + '; matches: ' + byNote.length + '\n');
        const longer = await recogniseName(await r.getRawFileContent('spoken_long_name.pcm'), words);
        const byLongName = matches(rows, longer);
        await d.print('Long name: ' + longer + '; matches: ' + byLongName.length + '\n');
        const score = (byName.length === 2 && byName.every(w => w.added <= 2) ? 1 : 0) +
          (byNote.length === 1 && byNote[0].added === 1 ? 1 : 0) +
          (byLongName.length === 2 && byLongName.every(w => w.added >= 3) ? 1 : 0);
        await d.finishTest((words.length ? 'BOOK_AUDIO ' : 'BOOK_AUDIO_NO_HINTS ') + score + '/3', score === 3 ? 0 : 1);
      } catch (e) { await d.finishTest('BOOK_AUDIO failed: ' + (e as Error).message, 1); }
      return;
    }
    if (suite === 'BookLookup') {
      try {
        const a = makeWord('温宁', '楼上邻居', 1), b = makeWord('温凝', '合唱队友', 2);
        const rows = [a, b];
        const both = matches(rows, '温宁。');
        const note = matches(rows, '合唱队友');
        const pass = both.length === 2 && both[0].added === 1 && both[1].added === 2 &&
          note.length === 1 && note[0].added === 2 && !matches(rows, '出口').length && !matches(rows, '').length;
        await d.finishTest(pass ? 'BOOK_LOOKUP PASS' : 'BOOK_LOOKUP mismatch', pass ? 0 : 1);
      } catch { await d.finishTest('BOOK_LOOKUP unavailable', 1); }
      return;
    }
    try {
      const ctx = d.getAppContext().createModuleContext('entry');
      const answer = await explainLocal(ctx, '请按顺序排队。');
      await d.finishTest('INFERENCE_RETURN', answer.length ? 0 : 1);
    } catch { await d.finishTest('INFERENCE_RETURN unavailable', 1); }
  }
}
