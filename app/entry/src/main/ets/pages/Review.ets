import { common } from '@kit.AbilityKit';
import { exerciseFor, LessonItem, orderForReview, recordPractice, reviewPlan, scenePieces, sceneTargets, Word } from '../learning/Words';
import { readBook, writeBook } from '../learning/WordStore';
import { Voice } from '../reading/Voice';
import { NoticeQuestion } from '../learning/NoticePractice';
import { ActionTone, AppActionButton, AppCardLabel, AppHeader, AppStatusCard, StatusTone } from '../ui/AppComponents';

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
  private nextPractice(row: Word, now: number): string {
    const today = new Date(now);
    today.setHours(0, 0, 0, 0);
    const days = Math.max(0, Math.round((reviewPlan(row).due - today.getTime()) / 86400000));
    if (days === 0) return '今天还可以再练。';
    if (days === 1) return '明天再练。';
    return String(days) + '天后再练。';
  }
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
      const now = Date.now();
      recordPractice(row, this.mode, action, correct, this.retry, now, q ?
        { origin: q.origin, priorCue: q.priorCue, targetPreviewRequested: this.targetPreviewRequested } : undefined);
      await writeBook(this.ctx(), rows);
      if (!this.seen.includes(this.wordId)) this.seen.push(this.wordId);
      if (action === 'skip') { this.load(); return; }
      this.settled = true; this.wrong = action === 'answer' && !correct;
      this.feedback = this.wrong ? '这次没有选中。可以再试一次，也可以听答案。' :
        (action === 'reveal' ? '这个词是' : '选对了。') + this.item.text + '。' + this.item.meaning + this.nextPractice(row, now);
      this.voice.say(this.feedback, () => {});
    } catch { this.feedback = '这次练习没有记下，请重试或回首页。'; }
    finally { this.saving = false; }
  }
  build() {
    Column() {
      AppHeader({ title: this.notice ? (this.notice.origin === 'sample' ? '在示例里认词' : '在原文里认词') : '练一练',
        showHome: true, onBack: () => this.getUIContext().getRouter().back(),
        onHome: () => this.getUIContext().getRouter().back({ url: 'pages/Home' }) })
        .padding({ left: 20, right: 20, top: 20, bottom: 12 })
      Scroll() {
      Column({ space: 16 }) {
        if (this.item) {
          Row({ space: 10 }) {
            SymbolGlyph(this.mode === 0 ? $r('sys.symbol.speaker_wave_2') :
              this.mode === 1 ? $r('sys.symbol.book') : $r('sys.symbol.doc_text'))
              .fontSize(25).fontColor([$r('app.color.primary')])
            Text(['听音选字','看字选音','场景辨认'][this.mode]).fontSize(21).fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.ink'))
          }.padding({ left: 16, right: 16, top: 11, bottom: 11 }).borderRadius(20)
            .backgroundColor($r('app.color.primary_soft'))
          if (this.unready) {
            AppStatusCard({ icon: $r('sys.symbol.clock'), message: '另有词还没有合适的题目，复习日期已经保留。', tone: StatusTone.Info })
          }
          if (this.notice) {
            Column({ space: 8 }) {
              AppCardLabel({ icon: $r('sys.symbol.doc_text'), label: '原文' })
              Text() {
                Span(this.notice.source.slice(0, this.notice.offset))
                Span(this.item.text).fontWeight(FontWeight.Bold).decoration({ type: TextDecorationType.Underline })
                Span(this.notice.source.slice(this.notice.offset + this.item.text.length))
              }.fontSize(24).lineHeight(36).fontColor($r('app.color.ink'))
            }.width('100%').padding(20).borderRadius(26).backgroundColor($r('app.color.surface_card'))
              .shadow({ radius: 6, color: '#0D0E342F', offsetX: 0, offsetY: 2 }).alignItems(HorizontalAlign.Start)
          } else if (this.mode === 1) {
            Column({ space: 6 }) {
              AppCardLabel({ icon: $r('sys.symbol.book'), label: '看这个词' })
              Text(this.item.text).fontSize(42).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
            }.width('100%').padding(20).borderRadius(26).backgroundColor($r('app.color.accent_soft'))
              .alignItems(HorizontalAlign.Start)
          }
          AppActionButton({ icon: $r('sys.symbol.speaker_wave_2'), label: '听题', onAction: () => this.voice.say(this.question(), () => {}) })
          if (this.mode === 2) {
            Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
              ForEach(scenePieces(this.item), (piece: string) => {
                if (this.options.includes(piece)) {
                  Button({ type: ButtonType.Normal }) {
                    Text(String(this.options.indexOf(piece) + 1) + ' ' + piece)
                      .fontSize(21).fontWeight(FontWeight.Medium)
                      .fontColor(this.options[this.selected] === piece ? $r('app.color.on_primary') : $r('app.color.ink'))
                  }.constraintSize({ minHeight: 54 }).margin(4)
                    .padding({ left: 14, right: 14, top: 10, bottom: 10 }).borderRadius(18)
                    .backgroundColor(this.options[this.selected] === piece ? $r('app.color.primary') : $r('app.color.surface_card'))
                    .border({ width: 1, color: this.options[this.selected] === piece ? $r('app.color.primary') : $r('app.color.control_border') })
                    .accessibilityText(String(this.options.indexOf(piece) + 1) + ' ' + piece)
                    .enabled(!this.settled && !this.saving).onClick(() => this.selected = this.options.indexOf(piece))
                } else { Text(piece).fontSize(21).fontColor($r('app.color.ink')).margin({ left: 2, right: 2 }) }
              }, (piece: string, i: number) => String(i) + piece)
            }.width('100%').padding(16).borderRadius(24).backgroundColor($r('app.color.surface_card'))
              .shadow({ radius: 6, color: '#0D0E342F', offsetX: 0, offsetY: 2 })
          } else {
          ForEach(this.options, (s: string, i: number) => {
            Button({ type: ButtonType.Normal }) {
              Row({ space: 14 }) {
                Text(String(i + 1) + ' ' + (this.mode === 1 ? '试听' : s)).fontSize(23).fontWeight(FontWeight.Medium)
                  .fontColor(this.selected === i ? $r('app.color.on_primary') : $r('app.color.ink'))
                Blank()
                if (this.selected === i) {
                  SymbolGlyph($r('sys.symbol.checkmark_circle')).fontSize(25).fontColor([$r('app.color.on_primary')])
                }
              }.width('100%')
            }.enabled(!this.settled && !this.saving).width('100%').constraintSize({ minHeight: 68 })
              .padding({ left: 18, right: 18, top: 16, bottom: 16 })
              .borderRadius(22).backgroundColor(this.selected === i ? $r('app.color.primary') : $r('app.color.surface_card'))
              .border({ width: 1, color: this.selected === i ? $r('app.color.primary') : $r('app.color.control_border') })
              .accessibilityText(String(i + 1) + ' ' + (this.mode === 1 ? '试听' : s)).onClick(() => {
                this.selected = i;
                if (this.mode === 1) {
                  if (s === this.item?.text) this.targetPreviewRequested = true;
                  this.voice.say(s, () => {});
                }
              })
          }, (s: string) => s)
          }
          if (!this.settled) {
            AppActionButton({ icon: $r('sys.symbol.checkmark_circle'), label: '确认选择', tone: ActionTone.Primary,
              available: this.selected >= 0 && !this.saving, onAction: () => this.confirm() })
          }
          if (this.wrong && this.settled) {
            AppActionButton({ icon: $r('sys.symbol.arrow_clockwise'), label: '再试一次', onAction: () => {
              this.voice.stop(); this.retry = true; this.selected = -1; this.settled = false; this.wrong = false; this.feedback = '';
            } })
          }
          if (!this.settled || this.wrong) {
            AppActionButton({ icon: $r('sys.symbol.speaker_wave_2'), label: '听答案', available: !this.saving,
              onAction: () => { this.settled = false; this.confirm('reveal'); } })
          }
          if (!this.notice && !this.settled) {
            AppActionButton({ icon: $r('sys.symbol.arrow_right'), label: '跳过', available: !this.saving,
              onAction: () => this.confirm('skip') })
          }
          if (!this.notice && this.settled) {
            AppActionButton({ icon: $r('sys.symbol.arrow_right'), label: '继续复习', tone: ActionTone.Primary,
              onAction: () => this.load() })
          }
        } else {
          AppStatusCard({ icon: $r('sys.symbol.book'), message: this.question(),
            tone: this.feedback.includes('打不开') ? StatusTone.Error : StatusTone.Info })
          if (this.notice) {
            AppActionButton({ icon: $r('sys.symbol.chevron_left'), label: '返回原文',
              onAction: () => this.getUIContext().getRouter().back() })
          }
          if (!this.notice && this.hasPrepared && !this.voluntary) {
            AppActionButton({ icon: $r('sys.symbol.arrow_clockwise'), label: '现在再练', tone: ActionTone.Primary,
              onAction: () => { this.voluntary = true; this.seen = []; this.load(); } })
          }
          if (!this.notice && (!this.hasPrepared || this.unready)) {
            AppActionButton({ icon: $r('sys.symbol.book'), label: '去字词本听读',
              onAction: () => this.getUIContext().getRouter().pushUrl({ url: 'pages/Book' }) })
          }
        }
        if (this.feedback) {
          AppStatusCard({ icon: this.wrong ? $r('sys.symbol.exclamationmark_circle') : $r('sys.symbol.checkmark_circle'),
            message: this.feedback, tone: this.wrong || this.feedback.includes('打不开') || this.feedback.includes('没有记下') ?
              StatusTone.Error : StatusTone.Success })
        }
        AppActionButton({ icon: $r('sys.symbol.stop_circle'), label: '停止朗读', onAction: () => this.voice.stop() })
      }.width('100%').constraintSize({ minHeight: '100%', maxWidth: 440 })
        .padding({ left: 20, right: 20, top: 4, bottom: 28 })
      }.width('100%').layoutWeight(1)
    }.width('100%').height('100%').backgroundColor($r('app.color.canvas'))
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
