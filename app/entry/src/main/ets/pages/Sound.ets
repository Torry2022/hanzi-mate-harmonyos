import { chosenVoice, defaultVoice, deviceVoices, saveVoice } from '../reading/VoiceChoice';
import { Voice } from '../reading/Voice';

@Entry
@Component
struct Sound {
  @State voices: number[] = [];
  @State current: number = chosenVoice();
  @State heard: number = -1;
  @State message: string = '正在查看本机的朗读声音。';
  @State saving: boolean = false;
  private voice: Voice = new Voice();
  private active: boolean = false;
  aboutToAppear(): void { this.active = true; this.load(); }
  onPageHide(): void { this.voice.stop(); }
  aboutToDisappear(): void { this.active = false; this.voice.close(); }
  private async load(): Promise<void> {
    try {
      const ids = await deviceVoices();
      if (!this.active) return;
      this.voices = ids;
      this.message = ids.length === 1 ? '这台设备目前只有一种普通话声音，可以试听。' : '点一个声音试听，听完再决定是否使用。';
    } catch { if (this.active) this.message = '暂时查不到本机的朗读声音。原来的设置没有变。'; }
  }
  private label(id: number): string {
    return id === defaultVoice ? '普通话女声' : id === 21 ? '普通话男声' : '声音 ' + String(this.voices.indexOf(id) + 1);
  }
  private preview(id: number): void {
    this.heard = -1; this.message = '正在试听。';
    this.voice.say('这是识伴的朗读声音。', ok => {
      if (!this.active) return;
      this.heard = ok ? id : -1;
      this.message = !ok ? '这个声音暂时不能播放，没有更改设置。' : id === this.current ? '这是当前使用的声音。' : '如果听得清，可以用这个声音朗读。';
    }, id);
  }
  private async choose(): Promise<void> {
    const id = this.heard;
    if (id < 0 || this.saving) return;
    this.saving = true;
    try {
      await saveVoice(id);
      if (this.active) { this.current = id; this.message = '已保存。以后读文字和练习都用这个声音。'; this.voice.say(this.message, () => {}); }
    } catch { if (this.active) this.message = '没有保存成功，可以再试一次。'; }
    finally { this.saving = false; }
  }
  build() {
    Scroll() {
      Column({ space: 16 }) {
        Text('朗读声音').fontSize(26)
        Text(this.message).fontSize(20)
        ForEach(this.voices, (id: number) => {
          Button('试听：' + this.label(id) + (id === this.current ? '（当前）' : '')).enabled(!this.saving).onClick(() => this.preview(id))
        }, (id: number) => String(id))
        if (this.heard >= 0 && this.heard !== this.current) {
          Button('用这个声音').enabled(!this.saving).onClick(() => this.choose())
        }
        Button('回首页').onClick(() => { this.voice.close(); this.getUIContext().getRouter().back(); })
      }.width('100%').constraintSize({ maxWidth: 440 }).padding(20)
    }.width('100%').height('100%')
  }
}
