import { common } from '@kit.AbilityKit';
import { saveLearnedWord, meaningsInNotice, selectedMeaning } from '../learning/Words';
import { readBook, writeBook } from '../learning/WordStore';
import { Voice } from '../reading/Voice';
import { cancelExplanation, explainLocal } from '../learning/LocalExplain';
import nativeReader from 'libreader_model.so';
import { canExtend, preferWholeTerms, sourceWords, SourceWord } from '../learning/SourceWords';
import { noticeQuestion, NoticeQuestion } from '../learning/NoticePractice';
import { ActionTone, AppActionButton, AppCardLabel, AppHeader, AppQuietActionRow, AppStatusCard,
  StatusTone } from '../ui/AppComponents';

interface SourceParams { source?: string; samplePhoto?: boolean; priorCues?: string[] }
interface SampleText { title: string; text: string }
const sampleTexts: SampleText[] = [
  { title: '失物招领', text: '在小区门口捡到一串钥匙，请失主到门卫室认领。' },
  { title: '道路施工', text: '东门施工，行人请从西门绕行。' },
  { title: '值班室告示', text: '失物架上有一副眼镜，请到值班室认领。' },
  { title: '食品包装', text: '这瓶鲜奶开封后请冷藏，并在2天内饮用完。' },
  { title: '衣物洗护', text: '深色衣物和浅色衣物请分开洗涤，不可漂白。' },
  { title: '快递取件', text: '包裹已放在东门快递柜，取件码是1862，请在24小时内领取。' }
];
@Entry
@Component
struct Lesson {
  @State source: string = sampleTexts[0].text;
  @State sample: boolean = true;
  @State sampleIndex: number = 0;
  @State question: NoticeQuestion | undefined = undefined;
  private origin: string = 'sample';
  private cued: Set<string> = new Set();
  private priorCues: string[] = [];
  @State detail: string = '';
  @State explanation: string = '';
  @State studying: string = '';
  @State saving: boolean = false;
  @State generating: boolean = false;
  @State choosing: boolean = false;
  @State candidates: SourceWord[] = [];
  @State group: number = 0;
  @State first: number = -1;
  @State last: number = -1;
  @State saved: boolean = false;
  private request: number = 0;
  private voice: Voice = new Voice();
  aboutToAppear(): void {
    const p = this.getUIContext().getRouter().getParams() as SourceParams;
    if (p && p.source) {
      this.source = p.source; this.sample = false; this.origin = p.samplePhoto ? 'sample' : 'photo';
      this.priorCues = p.priorCues ?? [];
    }
    this.matchQuestion();
  }
  private matchQuestion(): void {
    try {
      const rows = readBook(this.getUIContext().getHostContext() as common.UIAbilityContext);
      const q = noticeQuestion(this.source, rows,
        this.origin, this.cued.has(this.source));
      if (q && rows.some(w => w.added === q.wordId && this.priorCues.includes(w.text))) q.priorCue = true;
      this.question = q;
    } catch { this.question = undefined; }
  }
  private practice(): void {
    this.cancel(); this.matchQuestion();
    const q = this.question;
    if (!q) return;
    this.cued.add(this.source);
    this.getUIContext().getRouter().pushUrl({ url: 'pages/Review', params: q });
  }
  private cancel(): void {
    if (this.generating) cancelExplanation();
    this.request++; this.generating = false; this.voice.stop();
  }
  onPageHide(): void { this.cancel(); }
  aboutToDisappear(): void { this.cancel(); this.voice.close(); }
  private async explain(): Promise<void> {
    this.cancel();
    this.cued.add(this.source);
    const id = this.request;
    this.explanation = '';
    this.generating = true; this.say('正在解释。想先听原文，可以点“听原文”。');
    const timer = setTimeout(() => {
      if (id === this.request) { this.cancel(); this.say('这次等待时间较长，可以先听原文。'); }
    }, 90000);
    try {
      const s = await explainLocal(this.getUIContext().getHostContext() as common.UIAbilityContext, this.source);
      if (id === this.request) this.showExplanation(s);
    } catch (e) {
      if (id === this.request) {
        if ((e as Error).message === 'previous request busy') {
          this.say('上一段还没处理完，可以先听原文。');
        } else {
          const items = meaningsInNotice(this.source);
          this.say('这次没能解释整段。' + (items.length ? '已有词义：' + items[0].text + '，' + items[0].meaning : '可以重听原文。') +
            (items.length > 1 ? '想听别的词，可以点“从原文选词”。' : ''));
        }
      }
    } finally {
      clearTimeout(timer);
      if (id === this.request) this.generating = false;
    }
  }
  private say(s: string): void {
    this.detail = s;
    this.voice.say(s, ok => { if (!ok) this.detail = s + '（语音暂不可用）'; });
  }
  private showExplanation(s: string): void {
    this.detail = '';
    this.explanation = s;
    this.voice.say('解释。' + s, ok => { if (!ok) this.detail = '解释已经显示，语音暂不可用。'; });
  }
  private openWords(): void {
    this.cancel();
    const tokens = sourceWords(this.source, nativeReader.wordSpans(this.source));
    this.candidates = preferWholeTerms(tokens, meaningsInNotice(this.source).map(w => w.text));
    if (!this.candidates.length) { this.say('这段里没有可单独保存的汉字。'); return; }
    this.choosing = true; this.group = 0; this.first = -1; this.last = -1; this.studying = ''; this.saved = false;
    this.say('点一个词听读音。有词义的，还可以点“听这个词的意思”。想留下就点“加入字词本”。');
  }
  private preview(first: number, last: number): void {
    this.cued.add(this.source);
    this.first = first; this.last = last;
    this.studying = this.source.slice(this.candidates[first].start, this.candidates[last].end);
    this.saved = false;
    this.say(this.studying);
  }
  private leaveWords(): void {
    this.cancel(); this.choosing = false; this.studying = ''; this.detail = ''; this.saved = false;
  }
  onBackPress(): boolean {
    if (!this.choosing) return false;
    if (!this.saving) this.leaveWords();
    return true;
  }
  private async save(): Promise<void> {
    if (!this.studying || this.saving) return;
    this.saving = true;
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const rows = readBook(ctx);
      const result = saveLearnedWord(rows, this.studying, Date.now());
      if (result === 'already') {
        this.saved = true;
        this.say('这个词已经在字词本里了。'); return;
      }
      await writeBook(ctx, rows);
      this.saved = true;
      this.matchQuestion();
      this.say((result === 'enrolled' ? '已加入复习：' : '已保存：') + this.studying);
    } catch { this.say('没有保存成功，请重试。'); }
    finally { this.saving = false; }
  }
  @Builder wordPicker() {
    Column({ space: 8 }) {
      AppCardLabel({ icon: $r('sys.symbol.doc_text'), label: '原文' })
      Text(this.source).width('100%').fontSize(21).lineHeight(31).fontColor($r('app.color.ink'))
        .maxLines(4).textOverflow({ overflow: TextOverflow.Ellipsis })
    }.width('100%').padding(18).borderRadius(24).backgroundColor($r('app.color.surface_card'))
      .shadow({ radius: 6, color: '#0D0E342F', offsetX: 0, offsetY: 2 }).alignItems(HorizontalAlign.Start)
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.candidates.slice(this.group * 8, this.group * 8 + 8), (w: SourceWord, local: number) => {
        Button({ type: ButtonType.Normal }) {
          Text(w.text).fontSize(21).fontWeight(FontWeight.Medium)
            .fontColor(this.group * 8 + local >= this.first && this.group * 8 + local <= this.last ?
              $r('app.color.on_primary') : $r('app.color.ink'))
        }.id('word-at-' + String(w.start)).margin(4).constraintSize({ minHeight: 52 })
          .padding({ left: 16, right: 16, top: 10, bottom: 10 }).borderRadius(18)
          .backgroundColor(this.group * 8 + local >= this.first && this.group * 8 + local <= this.last ?
            $r('app.color.primary') : $r('app.color.surface_card'))
          .border({ width: 1, color: this.group * 8 + local >= this.first && this.group * 8 + local <= this.last ?
            $r('app.color.primary') : $r('app.color.control_border') })
          .accessibilityText('选择' + w.text)
          .enabled(!this.saving).onClick(() => this.preview(this.group * 8 + local, this.group * 8 + local))
      }, (w: SourceWord) => String(w.start))
    }.width('100%')
    if (this.candidates.length > 8) {
      Grid() {
        GridItem() { AppActionButton({ icon: $r('sys.symbol.chevron_left'), label: '上一组',
          available: this.group > 0 && !this.saving,
          onAction: () => { this.group--; this.studying = ''; this.saved = false; this.first = -1; this.last = -1; this.say('上一组。'); } }) }
        GridItem() { AppActionButton({ icon: $r('sys.symbol.chevron_right'), label: '下一组',
          available: (this.group + 1) * 8 < this.candidates.length && !this.saving,
          onAction: () => { this.group++; this.studying = ''; this.saved = false; this.first = -1; this.last = -1; this.say('下一组。'); } }) }
      }.columnsTemplate('1fr 1fr').columnsGap(10).width('100%')
    }
    if (this.studying) {
      Column({ space: 6 }) {
        AppCardLabel({ icon: $r('sys.symbol.book'), label: '准备保存' })
        Text(this.studying).fontSize(34).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
      }.width('100%').padding(18).borderRadius(24).backgroundColor($r('app.color.accent_soft'))
        .alignItems(HorizontalAlign.Start)
      Column() {
        AppQuietActionRow({ icon: $r('sys.symbol.speaker_wave_2'), label: '再听一次',
          onAction: () => this.say(this.studying) })
        if (selectedMeaning(this.studying)) {
          Divider().color($r('app.color.hairline')).margin({ left: 68, right: 16 })
          AppQuietActionRow({ icon: $r('sys.symbol.speaker_wave_2'), label: '听这个词的意思',
            onAction: () => this.say(this.studying + '，' + selectedMeaning(this.studying)) })
        }
        if (canExtend(this.candidates, this.first, this.last)) {
          Divider().color($r('app.color.hairline')).margin({ left: 68, right: 16 })
          AppQuietActionRow({ icon: $r('sys.symbol.arrow_right'), label: '连着下一个词读', available: !this.saving,
            onAction: () => { this.preview(this.first, this.last + 1); this.group = Math.floor(this.last / 8); } })
        }
      }.width('100%').backgroundColor($r('app.color.surface_quiet')).borderRadius(24).clip(true)
      AppActionButton({ icon: this.saved ? $r('sys.symbol.checkmark_circle') : $r('sys.symbol.book'),
        label: this.saved ? '已加入字词本' : '加入字词本', tone: this.saved ? ActionTone.Secondary : ActionTone.Primary,
        available: !this.saving && !this.saved, onAction: () => this.save() })
    }
    if (this.detail) {
      AppStatusCard({ icon: $r('sys.symbol.speaker_wave_2'), message: this.detail,
        tone: this.detail.includes('没有') || this.detail.includes('不可用') ? StatusTone.Error : StatusTone.Info })
    }
    Column() {
      AppQuietActionRow({ icon: $r('sys.symbol.stop_circle'), label: '停止朗读', onAction: () => this.voice.stop() })
      Divider().color($r('app.color.hairline')).margin({ left: 68, right: 16 })
      AppQuietActionRow({ icon: $r('sys.symbol.chevron_left'), label: '返回原文', available: !this.saving,
        showArrow: true, onAction: () => this.leaveWords() })
    }.width('100%').backgroundColor($r('app.color.surface_quiet')).borderRadius(24).clip(true)
  }
  build() {
    Column() {
      AppHeader({ title: this.choosing ? '从原文选词' :
        (this.sample ? '试读：' + sampleTexts[this.sampleIndex].title : '听解释与学词'),
        showHome: true,
        onBack: () => { if (this.choosing) this.leaveWords(); else this.getUIContext().getRouter().back(); },
        onHome: () => { this.cancel(); this.getUIContext().getRouter().back({ url: 'pages/Home' }); } })
        .padding({ left: 20, right: 20, top: 20, bottom: 12 })
      Scroll() {
      Column({ space: 16 }) {
        if (this.choosing) { this.wordPicker() } else {
        Column({ space: 8 }) {
          AppCardLabel({ icon: $r('sys.symbol.doc_text'), label: this.sample ? '示例原文' : '选中的原文' })
          Text(this.source).fontSize(25).lineHeight(37).fontColor($r('app.color.ink'))
        }.width('100%').padding(20).borderRadius(26).backgroundColor($r('app.color.surface_card'))
          .shadow({ radius: 6, color: '#0D0E342F', offsetX: 0, offsetY: 2 }).alignItems(HorizontalAlign.Start)
        if (this.studying) {
          Column({ space: 6 }) {
            AppCardLabel({ icon: $r('sys.symbol.book'), label: '正在学' })
            Text(this.studying).fontSize(34).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
          }.width('100%').padding(18).borderRadius(24).backgroundColor($r('app.color.accent_soft'))
            .alignItems(HorizontalAlign.Start)
          AppActionButton({ icon: this.saved ? $r('sys.symbol.checkmark_circle') : $r('sys.symbol.book'),
            label: this.saved ? '已加入字词本' : '加入字词本', tone: this.saved ? ActionTone.Secondary : ActionTone.Primary,
            available: !this.saving && !this.saved, onAction: () => this.save() })
          if (this.detail) {
            AppStatusCard({ icon: $r('sys.symbol.speaker_wave_2'), message: this.detail,
              tone: this.detail.includes('没能') || this.detail.includes('不可用') ? StatusTone.Error : StatusTone.Info })
          }
          AppActionButton({ icon: $r('sys.symbol.chevron_left'), label: '返回其他操作', available: !this.saving,
            onAction: () => { this.cancel(); this.studying = ''; this.detail = ''; this.saved = false; } })
        } else {
          if (this.explanation) {
            Column({ space: 8 }) {
              AppCardLabel({ icon: $r('sys.symbol.speaker_wave_2'), label: '解释' })
              Text(this.explanation).id('explanationResult').fontSize(23).lineHeight(35).fontColor($r('app.color.ink'))
            }.width('100%').padding(20).borderRadius(26).backgroundColor($r('app.color.accent_soft'))
              .alignItems(HorizontalAlign.Start)
          }
          AppActionButton({ icon: $r('sys.symbol.speaker_wave_2'), label: '听原文', tone: ActionTone.Primary,
            onAction: () => { this.cancel(); this.cued.add(this.source); this.say(this.source); } })
          Column() {
            AppQuietActionRow({ icon: $r('sys.symbol.speaker_wave_2'),
              label: this.generating ? '正在解释' : '听解释', available: !this.generating,
              showArrow: true, onAction: () => this.explain() })
            Divider().color($r('app.color.hairline')).margin({ left: 68, right: 16 })
            AppQuietActionRow({ icon: $r('sys.symbol.book'), label: '从原文选词', showArrow: true,
              onAction: () => this.openWords() })
            if (this.question) {
              Divider().color($r('app.color.hairline')).margin({ left: 68, right: 16 })
              AppQuietActionRow({ icon: $r('sys.symbol.checkmark_circle'), label: '认读学过的词',
                showArrow: true, onAction: () => this.practice() })
            }
          }.width('100%').backgroundColor($r('app.color.surface_quiet')).borderRadius(24).clip(true)
          if (this.detail) {
            AppStatusCard({ icon: this.generating ? $r('sys.symbol.clock') : $r('sys.symbol.speaker_wave_2'), message: this.detail,
              tone: this.generating ? StatusTone.Warm :
                this.detail.includes('没能') || this.detail.includes('不可用') ? StatusTone.Error : StatusTone.Info })
          }
          AppActionButton({ icon: $r('sys.symbol.stop_circle'), label: '停止', onAction: () => { this.cancel(); this.detail = '已停止'; } })
          if (this.sample) {
            if (this.sampleIndex === 0) {
              AppActionButton({ icon: $r('sys.symbol.camera'), label: '在示例照片上选字', onAction: () => {
                this.cancel(); this.getUIContext().getRouter().pushUrl({ url: 'pages/Index', params: { demoPhoto: true } })
              } })
            }
            AppActionButton({ icon: $r('sys.symbol.arrow_right'), label: '换份示例', onAction: () => {
              this.cancel(); this.sampleIndex = (this.sampleIndex + 1) % sampleTexts.length;
              this.studying = ''; this.detail = ''; this.explanation = ''; this.saved = false;
              this.source = sampleTexts[this.sampleIndex].text; this.matchQuestion();
              this.say(this.question ?
                '这份示例里有字词本里的词。可以先听原文。需要时也能听解释、从原文选词，或认读其中学过的词。' :
                '已换一份示例文字。点听原文就能听。');
            } })
          }
        }
        }
      }.width('100%').constraintSize({ minHeight: '100%', maxWidth: 440 })
        .padding({ left: 20, right: 20, top: 4, bottom: 28 })
      }.width('100%').layoutWeight(1)
    }.width('100%').height('100%').backgroundColor($r('app.color.canvas'))
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
