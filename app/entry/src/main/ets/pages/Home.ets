import { Voice } from '../reading/Voice';
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { readBook } from '../learning/WordStore';
import { orderForReview } from '../learning/Words';
import { AppActionButton, AppStatusCard, StatusTone, TaskCard, TaskTone } from '../ui/AppComponents';

@Entry
@Component
struct Home {
  @State bookCount: number = 0;
  @State dueCount: number = 0;
  @State summaryError: boolean = false;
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
  aboutToAppear(): void {
    this.refresh();
    try {
      const db = preferences.getPreferencesSync(this.getUIContext().getHostContext() as common.UIAbilityContext, { name: 'guidance' });
      if (db.getSync('home-heard', false) !== true) {
        this.voice.say(this.guide, ok => {
          if (ok) { db.putSync('home-heard', true); db.flush().catch(() => {}); }
        });
      }
    } catch {}
  }
  onPageShow(): void { this.refresh(); }
  private go(page: string): void {
    this.voice.stop();
    this.getUIContext().getRouter().pushUrl({ url: 'pages/' + page });
  }
  onPageHide(): void { this.voice.close(); }
  aboutToDisappear(): void { this.voice.close(); }

  build() {
    Scroll() {
      Column({ space: 20 }) {
        Column({ space: 4 }) {
          Text('识伴').fontSize(32).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
          Text('今天想做什么').fontSize(20).fontColor($r('app.color.body'))
        }.width('100%').alignItems(HorizontalAlign.Start)
        TaskCard({ icon: $r('sys.symbol.camera'), title: '读生活文字', description: '拍照或选一张图片，点想听的文字',
          tone: TaskTone.Primary, onAction: () => this.go('Index') })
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
        if (this.summaryError) {
          AppStatusCard({ icon: $r('sys.symbol.exclamationmark_circle'),
            message: '暂时没读出字词本数量。原来的内容没有被删除，可以进入字词本重试。', tone: StatusTone.Error })
        }
        Grid() {
          GridItem() { AppActionButton({ icon: $r('sys.symbol.speaker_wave_2'), label: '听首页说明',
            onAction: () => this.voice.say(this.guide, () => {}) }) }
          GridItem() { AppActionButton({ icon: $r('sys.symbol.speaker_wave_2'), label: '朗读声音',
            onAction: () => this.go('Sound') }) }
        }.columnsTemplate('1fr 1fr').columnsGap(12).width('100%')
      }.width('100%').constraintSize({ minHeight: '100%', maxWidth: 440 })
        .padding({ left: 20, right: 20, top: 28, bottom: 28 })
    }.width('100%').height('100%').backgroundColor($r('app.color.canvas'))
  }
}
