import { UIAbility } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { loadVoiceChoice } from './reading/VoiceChoice';

export default class EntryAbility extends UIAbility {
  onWindowStageCreate(stage: window.WindowStage): void {
    loadVoiceChoice(this.context);
    stage.loadContent('pages/Home');
  }
}
