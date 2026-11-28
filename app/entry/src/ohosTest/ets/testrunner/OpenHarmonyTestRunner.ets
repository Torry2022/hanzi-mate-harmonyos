import { abilityDelegatorRegistry, TestRunner } from '@kit.TestKit';
import { explainLocal } from '../../../main/ets/learning/LocalExplain';

// These public fixtures are compiled into the test module only. No user photo,
// query, contact or saved word is read. Expected facts never enter the prompt.
export default class OpenHarmonyTestRunner implements TestRunner {
  onPrepare(): void {}
  async onRun(): Promise<void> {
    const d = abilityDelegatorRegistry.getAbilityDelegator();
    try {
      const ctx = d.getAppContext().createModuleContext('entry');
      const answer = await explainLocal(ctx, '请按顺序排队。');
      await d.finishTest('INFERENCE_RETURN', answer.length ? 0 : 1);
    } catch { await d.finishTest('INFERENCE_RETURN unavailable', 1); }
  }
}
