import { common } from '@kit.AbilityKit';
import { exerciseFor, LessonItem, orderForReview, recordPractice, reviewPlan, scenePieces, sceneTargets, Word } from '../learning/Words';
import { readBook, writeBook } from '../learning/WordStore';
import { Voice } from '../reading/Voice';

@Entry
@Component
struct Review {
  @State item: LessonItem | undefined = undefined;
  @State mode: number = 0;
  @State options: string[] = [];
  @State selected: number = -1;
  @State settled: boolean = false;
  @State feedback: string = '';
  @State saving: boolean = false;
  @State retry: boolean = false;
  @State wrong: boolean = false;
  private wordId: number = -1;
  private seen: number[] = [];
  private voluntary: boolean = false;
  @State hasBook: boolean = false;
  private voice: Voice = new Voice();
  private ctx(): common.UIAbilityContext { return this.getUIContext().getHostContext() as common.UIAbilityContext; }
  private question(): string {
    const w = this.item;
    if (!w) return !this.hasBook ? '本里还没有可练的词。先读一份材料，留下一个想认的词。' :
      this.seen.length ? '这次练完了。' : '今天没有到时间要复习的词。想练的话，也可以现在练。';
    return this.mode === 0 ? '听读音，选写法。' + w.text :
      this.mode === 1 ? '看这个词，点喇叭听选项。选好后再确认。' : '在这句话里找出这个意思：' + w.meaning;
  }
  private load(): void {
    try {
      const rows = readBook(this.ctx());
      this.hasBook = rows.length > 0;
      const list = orderForReview(rows, Date.now(), this.voluntary).filter(w => !this.seen.includes(w.added));
      this.item = undefined;
      if (list.length) {
        const next: Word = list[0];
        this.wordId = next.added;
        this.item = exerciseFor(next);
        this.mode = reviewPlan(next).mode;
        const opts = this.item!.options;
        const n = Math.floor(Math.random() * opts.length);
        this.options = this.mode === 2 ? sceneTargets(next.text) : opts.slice(n).concat(opts.slice(0, n));
      }
      this.selected = -1; this.settled = false; this.feedback = ''; this.retry = false; this.wrong = false;
      this.voice.say(this.question(), () => {});
    } catch { this.feedback = '复习记录暂时打不开。'; }
  }
  aboutToAppear(): void { this.load(); }
  onPageHide(): void { this.voice.stop(); }
  aboutToDisappear(): void { this.voice.close(); }
  private async confirm(action: string = 'answer'): Promise<void> {
    if (!this.item || (action === 'answer' && this.selected < 0) || this.settled || this.saving) return;
    this.saving = true;
    this.voice.stop();
    try {
      const rows = readBook(this.ctx());
      const row = rows.find(w => w.added === this.wordId);
      if (!row) { this.feedback = '本里已经没有这个词了。'; return; }
      const correct = this.options[this.selected] === this.item.text;
      recordPractice(row, this.mode, action, correct, this.retry, Date.now());
      await writeBook(this.ctx(), rows);
      if (!this.seen.includes(this.wordId)) this.seen.push(this.wordId);
      if (action === 'skip') { this.load(); return; }
      this.settled = true; this.wrong = action === 'answer' && !correct;
      this.feedback = this.wrong ? '这次没有选中。可以再试一次，也可以听答案。' :
        (action === 'reveal' ? '这个词是' : '选对了。') + this.item.text + '。' + this.item.meaning;
      this.voice.say(this.feedback, () => {});
    } catch { this.feedback = '这次练习没有记下，请重试或回首页。'; }
    finally { this.saving = false; }
  }
  build() {
    Scroll() {
      Column({ space: 16 }) {
        Text('复习字词').fontSize(26)
        if (this.item) {
          Text(['听音选字','看字选音','场景辨认'][this.mode]).fontSize(20)
          if (this.mode === 1) { Text(this.item.text).fontSize(40) }
          Button('听题').onClick(() => this.voice.say(this.question(), () => {}))
          if (this.mode === 2) {
            Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
              ForEach(scenePieces(this.item), (piece: string) => {
                if (this.options.includes(piece)) {
                  Button(String(this.options.indexOf(piece) + 1) + ' ' + piece + (this.options[this.selected] === piece ? ' ✓' : ''))
                    .enabled(!this.settled && !this.saving).onClick(() => this.selected = this.options.indexOf(piece))
                } else { Text(piece).fontSize(20) }
              }, (piece: string, i: number) => String(i) + piece)
            }
          } else {
          ForEach(this.options, (s: string, i: number) => {
            Button(String(i + 1) + '　' + (this.mode === 1 ? '试听' : s) + (this.selected === i ? '　✓' : ''))
              .enabled(!this.settled && !this.saving).width('90%').onClick(() => {
                this.selected = i;
                if (this.mode === 1) this.voice.say(s, () => {});
              })
          }, (s: string) => s)
          }
          if (!this.settled) { Button('确认选择').enabled(this.selected >= 0 && !this.saving).onClick(() => this.confirm()) }
          if (this.wrong && this.settled) {
            Button('再试一次').onClick(() => {
              this.voice.stop(); this.retry = true; this.selected = -1; this.settled = false; this.wrong = false; this.feedback = '';
            })
          }
          if (!this.settled || this.wrong) {
            Button('听答案').enabled(!this.saving).onClick(() => { this.settled = false; this.confirm('reveal'); })
          }
          if (!this.settled) { Button('跳过').enabled(!this.saving).onClick(() => this.confirm('skip')) }
          if (this.settled) { Button('继续复习').onClick(() => this.load()) }
        } else {
          Text(this.question())
          if (this.hasBook && !this.voluntary) {
            Button('现在再练').onClick(() => { this.voluntary = true; this.seen = []; this.load(); })
          }
        }
        Text(this.feedback).fontSize(19)
        Button('停止朗读').onClick(() => this.voice.stop())
        Button('回首页').onClick(() => this.getUIContext().getRouter().back())
      }.width('100%').constraintSize({ maxWidth: 440 }).padding(16)
    }.width('100%').height('100%')
  }
}
