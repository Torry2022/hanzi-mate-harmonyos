import { Voice } from '../reading/Voice';
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { readBook } from '../learning/WordStore';
import { orderForReview } from '../learning/Words';
import { AppQuietActionRow, AppStatusCard, StatusTone, TaskCard, TaskTone } from '../ui/AppComponents';

@Entry
@Component
struct Home {
  @State bookCount: number = 0;
  @State dueCount: number = 0;
  @State summaryError: boolean = false;
  @State largeText: boolean = false;
  private voice: Voice = new Voice();
  private guide: string = '最大的相机卡片是读生活文字。下面左边是字词本，右边是练一练。';
  private refresh(): void {
    try {
      const rows = readBook(this.getUIContext().getHostContext() as common.UIAbilityContext);
      this.bookCount = rows.length;
      this.dueCount = orderForReview(rows).length;
      this.summaryError = false;
    } catch { this.summaryError = true; }
  }
  private refreshLayout(): void {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      this.largeText = (context.config.fontSizeScale ?? 1) > 1.5;
    } catch { this.largeText = false; }
  }
  aboutToAppear(): void {
    this.refresh();
    this.refreshLayout();
    try {
      const db = preferences.getPreferencesSync(this.getUIContext().getHostContext() as common.UIAbilityContext, { name: 'guidance' });
      if (db.getSync('home-heard', false) !== true) {
        this.voice.say(this.guide, ok => {
          if (ok) { db.putSync('home-heard', true); db.flush().catch(() => {}); }
        });
      }
    } catch {}
  }
  onPageShow(): void { this.refresh(); this.refreshLayout(); }
  private go(page: string): void {
    this.voice.stop();
    this.getUIContext().getRouter().pushUrl({ url: 'pages/' + page });
  }
  onPageHide(): void { this.voice.close(); }
  aboutToDisappear(): void { this.voice.close(); }

  build() {
    Scroll() {
      Column({ space: 22 }) {
        Column({ space: 8 }) {
          Row({ space: 12 }) {
            Image($r('app.media.book')).width(40).height(40).borderRadius(10)
            Text('识伴').fontSize(32).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
          }
          Text('认清生活里的字，办自己的事').fontSize(19).fontColor($r('app.color.body'))
        }.width('100%').alignItems(HorizontalAlign.Start)
        TaskCard({ icon: $r('sys.symbol.camera'), title: '读生活文字', description: '拍照或选一张图片，点想听的文字',
          tone: TaskTone.Primary, onAction: () => this.go('Index') })
        if (this.largeText) {
          Column({ space: 12 }) {
            TaskCard({ icon: $r('sys.symbol.book'), title: '字词本', description: '查找和听读存下的字词',
              badge: String(this.bookCount), compact: true, tone: TaskTone.Soft, onAction: () => this.go('Book') })
            TaskCard({ icon: $r('sys.symbol.checkmark_circle'), title: '练一练', description: '复习从生活文字里学过的词',
              badge: String(this.dueCount), compact: true, tone: TaskTone.Warm, onAction: () => this.go('Review') })
          }.width('100%')
        } else {
          Grid() {
            GridItem() {
              TaskCard({ icon: $r('sys.symbol.book'), title: '字词本', description: '查找和听读存下的字词',
                badge: String(this.bookCount), compact: true, tone: TaskTone.Soft, onAction: () => this.go('Book') })
            }
            GridItem() {
              TaskCard({ icon: $r('sys.symbol.checkmark_circle'), title: '练一练', description: '复习从生活文字里学过的词',
                badge: String(this.dueCount), compact: true, tone: TaskTone.Warm, onAction: () => this.go('Review') })
            }
          }.columnsTemplate('1fr 1fr').columnsGap(12).width('100%')
        }
        if (this.summaryError) {
          AppStatusCard({ icon: $r('sys.symbol.exclamationmark_circle'),
            message: '暂时没读出字词本数量。原来的内容没有被删除，可以进入字词本重试。', tone: StatusTone.Error })
        }
        Column() {
          AppQuietActionRow({ icon: $r('sys.symbol.speaker_wave_2'), label: '听首页说明', showArrow: true,
            onAction: () => this.voice.say(this.guide, () => {}) })
          Divider().color($r('app.color.hairline')).margin({ left: 68, right: 16 })
          AppQuietActionRow({ icon: $r('sys.symbol.speaker_wave_2'), label: '朗读声音', showArrow: true,
            onAction: () => this.go('Sound') })
        }.width('100%').backgroundColor($r('app.color.surface_quiet')).borderRadius(24).clip(true)
      }.width('100%').constraintSize({ minHeight: '100%', maxWidth: 440 })
        .padding({ left: 20, right: 20, top: 28, bottom: 28 })
    }.width('100%').height('100%').backgroundColor($r('app.color.canvas'))
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
