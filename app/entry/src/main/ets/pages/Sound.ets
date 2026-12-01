import { chosenVoice, defaultVoice, deviceVoices, saveVoice } from '../reading/VoiceChoice';
import { Voice } from '../reading/Voice';
import { ActionTone, AppActionButton, AppHeader, AppStatusCard, StatusTone } from '../ui/AppComponents';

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
    Column() {
      AppHeader({ title: '朗读声音', showHome: true,
        onBack: () => { this.voice.close(); this.getUIContext().getRouter().back(); },
        onHome: () => { this.voice.close(); this.getUIContext().getRouter().back({ url: 'pages/Home' }); } })
        .padding({ left: 20, right: 20, top: 20, bottom: 12 })
      Scroll() {
        Column({ space: 18 }) {
        AppStatusCard({ icon: this.message.includes('正在') ? $r('sys.symbol.clock') : $r('sys.symbol.speaker_wave_2'),
          message: this.message,
          tone: this.message.includes('正在') ? StatusTone.Warm :
            this.message.includes('没有') || this.message.includes('不能') ? StatusTone.Error :
            this.message.includes('已保存') ? StatusTone.Success : StatusTone.Info })
        ForEach(this.voices, (id: number) => {
          Button({ type: ButtonType.Normal }) {
            Row({ space: 14 }) {
              Row() {
                SymbolGlyph($r('sys.symbol.speaker_wave_2')).fontSize(26).fontColor([$r('app.color.primary')])
              }.width(48).height(48).justifyContent(FlexAlign.Center).borderRadius(24)
                .backgroundColor($r('app.color.surface_icon'))
              Column({ space: 4 }) {
                Text(this.label(id)).fontSize(22).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
                Text(id === this.current ? '当前使用，点这里试听' : '点这里试听')
                  .fontSize(17).fontColor($r('app.color.body'))
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              if (id === this.current) {
                SymbolGlyph($r('sys.symbol.checkmark_circle')).fontSize(27).fontColor([$r('app.color.primary')])
              }
            }.width('100%')
          }.width('100%').constraintSize({ minHeight: 82 }).padding(16).borderRadius(24)
            .backgroundColor(id === this.current ? $r('app.color.primary_soft') : $r('app.color.surface_card'))
            .enabled(!this.saving).stateEffect(true).accessibilityText('试听' + this.label(id) +
              (id === this.current ? '，当前使用' : '')).onClick(() => this.preview(id))
        }, (id: number) => String(id))
        if (this.heard >= 0 && this.heard !== this.current) {
          AppActionButton({ icon: $r('sys.symbol.checkmark_circle'), label: '用这个声音',
            tone: ActionTone.Primary, available: !this.saving, onAction: () => this.choose() })
        }
        }.width('100%').constraintSize({ minHeight: '100%', maxWidth: 440 })
          .padding({ left: 20, right: 20, top: 4, bottom: 28 })
      }.width('100%').layoutWeight(1)
    }.width('100%').height('100%').backgroundColor($r('app.color.canvas'))
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
