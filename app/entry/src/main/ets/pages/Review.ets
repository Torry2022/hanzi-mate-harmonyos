import { common } from '@kit.AbilityKit';
import { exerciseFor, LessonItem, orderForReview, recordPractice, reviewPlan, scenePieces, sceneTargets, Word } from '../learning/Words';
import { readBook, writeBook } from '../learning/WordStore';
import { Voice } from '../reading/Voice';
import { NoticeQuestion } from '../learning/NoticePractice';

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
  @State notice: NoticeQuestion | undefined = undefined;
  private targetPreviewRequested: boolean = false;
  private wordId: number = -1;
  private seen: number[] = [];
  private voluntary: boolean = false;
  @State hasBook: boolean = false;
  @State hasPrepared: boolean = false;
  @State unready: number = 0;
  private voice: Voice = new Voice();
  private ctx(): common.UIAbilityContext { return this.getUIContext().getHostContext() as common.UIAbilityContext; }
  private question(): string {
    const w = this.item;
    if (this.notice) return w ? '看原文里画线的词。下面三个编号，点哪个就听哪个。选好后点确认，不想练就返回原文。' : '这个词现在不能练。可以返回原文。';
    if (!w) return !this.hasBook ? '本里还没有可练的词。先读一份材料，留下一个想认的词。' :
      this.unready ? (this.voluntary ? '有些词还没有合适的复习题。可以到字词本听读。' :
        '有到复习时间的词还没有合适的题目。可以到字词本听读，复习日期会保留。') :
      this.seen.length ? '这次能练的词已经练完了。' :
      this.hasPrepared ? '今天没有到时间要复习的词。想练的话，也可以现在练。' :
        '字词本里有学过的词，但还没有合适的复习题。可以先到字词本听读。';
    return this.mode === 0 ? '听读音，选写法。' + w.text :
      this.mode === 1 ? '看这个词。下面三个编号，点哪个就听哪个。选好后再确认。' : '在这句话里找出这个意思：' + w.meaning;
  }
  private load(): void {
    try {
      const rows = readBook(this.ctx());
      this.hasBook = rows.some(w => w.learnedFromText === true);
      this.hasPrepared = rows.some(w => w.learnedFromText === true && exerciseFor(w) !== undefined);
      const q = this.notice;
      const list = q ? rows.filter(w => w.learnedFromText && w.added === q.wordId && q.source.slice(q.offset, q.offset + w.text.length) === w.text) :
        orderForReview(rows, Date.now(), this.voluntary).filter(w => !this.seen.includes(w.added));
      this.item = undefined;
      this.unready = 0;
      let next: Word | undefined = undefined;
      let prepared: LessonItem | undefined = undefined;
      for (const candidate of list) {
        const exercise = exerciseFor(candidate);
        if (!exercise) { this.unready++; continue; }
        if (!next) { next = candidate; prepared = exercise; }
      }
      if (next && prepared) {
        this.wordId = next.added;
        this.item = prepared;
        this.mode = q ? 1 : reviewPlan(next).mode;
        const opts = prepared.options;
        const n = Math.floor(Math.random() * opts.length);
        this.options = this.mode === 2 ? sceneTargets(next.text) : opts.slice(n).concat(opts.slice(0, n));
      }
      this.selected = -1; this.settled = false; this.feedback = ''; this.retry = false; this.wrong = false;
      this.voice.say(this.question(), () => {});
    } catch { this.feedback = '复习记录暂时打不开。'; }
  }
  aboutToAppear(): void {
    const p = this.getUIContext().getRouter().getParams() as NoticeQuestion;
    if (p?.source && (p.origin === 'sample' || p.origin === 'photo')) this.notice = p;
    this.load();
  }
  onPageHide(): void { this.voice.stop(); }
  aboutToDisappear(): void { this.voice.close(); }
  private async confirm(action: string = 'answer'): Promise<void> {
    if (!this.item || (action === 'answer' && this.selected < 0) || this.settled || this.saving) return;
    this.saving = true;
    this.voice.stop();
    try {
      const rows = readBook(this.ctx());
      const row = rows.find(w => w.added === this.wordId);
      if (!row?.learnedFromText) { this.feedback = '这个词现在不能练。'; return; }
      const correct = this.options[this.selected] === this.item.text;
      const q = this.notice;
      recordPractice(row, this.mode, action, correct, this.retry, Date.now(), q ?
        { origin: q.origin, priorCue: q.priorCue, targetPreviewRequested: this.targetPreviewRequested } : undefined);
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
        Text(this.notice ? (this.notice.origin === 'sample' ? '在示例里认词' : '在选中的原文里认词') : '复习字词').fontSize(26)
        if (this.item) {
          Text(['听音选字','看字选音','场景辨认'][this.mode]).fontSize(20)
          if (this.unready) { Text('另有词还没有合适的题目，复习日期已经保留。').fontSize(17) }
          if (this.notice) {
            Text() {
              Span(this.notice.source.slice(0, this.notice.offset))
              Span(this.item.text).fontWeight(FontWeight.Bold).decoration({ type: TextDecorationType.Underline })
              Span(this.notice.source.slice(this.notice.offset + this.item.text.length))
            }.fontSize(26)
            Button('返回原文').enabled(!this.saving).onClick(() => this.getUIContext().getRouter().back())
          } else if (this.mode === 1) { Text(this.item.text).fontSize(40) }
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
                if (this.mode === 1) {
                  if (s === this.item?.text) this.targetPreviewRequested = true;
                  this.voice.say(s, () => {});
                }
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
          if (!this.notice && !this.settled) { Button('跳过').enabled(!this.saving).onClick(() => this.confirm('skip')) }
          if (!this.notice && this.settled) { Button('继续复习').onClick(() => this.load()) }
        } else {
          Text(this.question())
          if (this.notice) { Button('返回原文').onClick(() => this.getUIContext().getRouter().back()) }
          if (!this.notice && this.hasPrepared && !this.voluntary) {
            Button('现在再练').onClick(() => { this.voluntary = true; this.seen = []; this.load(); })
          }
          if (!this.notice && (!this.hasPrepared || this.unready)) {
            Button('去字词本听读').onClick(() => this.getUIContext().getRouter().pushUrl({ url: 'pages/Book' }))
          }
        }
        Text(this.feedback).fontSize(19)
        Button('停止朗读').onClick(() => this.voice.stop())
        Button('回首页').enabled(!this.saving).onClick(() => this.getUIContext().getRouter().back({ url: 'pages/Home' }))
      }.width('100%').constraintSize({ maxWidth: 440 }).padding(16)
    }.width('100%').height('100%')
  }
}
