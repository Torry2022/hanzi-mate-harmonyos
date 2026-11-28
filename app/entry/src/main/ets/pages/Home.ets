import { Voice } from '../reading/Voice';
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

@Entry
@Component
struct Home {
  private voice: Voice = new Voice();
  private guide: string = '上面是读生活文字，中间是字词本，下面是复习。';
  aboutToAppear(): void {
    try {
      const db = preferences.getPreferencesSync(this.getUIContext().getHostContext() as common.UIAbilityContext, { name: 'guidance' });
      if (db.getSync('home-heard', false) !== true) {
        this.voice.say(this.guide, ok => {
          if (ok) { db.putSync('home-heard', true); db.flush().catch(() => {}); }
        });
      }
    } catch {}
  }
  private go(page: string): void {
    this.voice.stop();
    this.getUIContext().getRouter().pushUrl({ url: 'pages/' + page });
  }
  onPageHide(): void { this.voice.close(); }
  aboutToDisappear(): void { this.voice.close(); }

  @Builder task(icon: Resource, title: string, page: string) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 16 }) {
        SymbolGlyph(icon).fontSize(32).fontColor([Color.White])
        Text(title).fontSize(23).fontColor(Color.White)
      }.padding(12)
    }.borderRadius(14).width('100%').height(76).backgroundColor('#285752')
    .accessibilityText(title).onClick(() => this.go(page))
  }
  build() {
    Column() {
      Column({ space: 16 }) {
        Text('识伴').fontSize(32).alignSelf(ItemAlign.Start)
        Button('听首页说明').onClick(() => this.voice.say(this.guide, () => {}))
        this.task($r('sys.symbol.camera'), '读生活文字', 'Index')
        this.task($r('sys.symbol.book'), '我的字词本', 'Book')
        this.task($r('sys.symbol.speaker_wave_2'), '复习字词', 'Review')
        Button('朗读声音').onClick(() => this.go('Sound'))
      }.width('100%').constraintSize({ maxWidth: 440 }).padding(20)
    }.width('100%').height('100%').justifyContent(FlexAlign.Center)
  }
}
