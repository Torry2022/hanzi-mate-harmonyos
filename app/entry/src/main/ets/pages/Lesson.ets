import { common } from '@kit.AbilityKit';
import { lessons, LessonItem, saveLearnedWord, meaningsInNotice, selectedMeaning } from '../learning/Words';
import { readBook, writeBook } from '../learning/WordStore';
import { Voice } from '../reading/Voice';
import { cancelExplanation, explainLocal } from '../learning/LocalExplain';
import nativeReader from 'libreader_model.so';
import { canExtend, sourceWords, SourceWord } from '../learning/SourceWords';
import { noticeQuestion, NoticeQuestion } from '../learning/NoticePractice';

interface SourceParams { source?: string; samplePhoto?: boolean; priorCues?: string[] }
const sampleNotices: string[] = ['在小区门口捡到一串钥匙，请失主到门卫室认领。', '东门施工，行人请从西门绕行。',
  '失物架上有一副眼镜，请到值班室认领。'];
@Entry
@Component
struct Lesson {
  @State source: string = sampleNotices[0];
  @State sample: boolean = true;
  @State sampleIndex: number = 0;
  @State question: NoticeQuestion | undefined = undefined;
  private origin: string = 'sample';
  private cued: Set<string> = new Set();
  private priorCues: string[] = [];
  @State detail: string = '';
  @State studying: string = '';
  @State saving: boolean = false;
  @State generating: boolean = false;
  @State choosing: boolean = false;
  @State candidates: SourceWord[] = [];
  @State group: number = 0;
  @State first: number = -1;
  @State last: number = -1;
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
    this.generating = true; this.say('正在解释。想先听原文，可以点“听原文”。');
    const timer = setTimeout(() => {
      if (id === this.request) { this.cancel(); this.say('这次等待时间较长，可以先听原文。'); }
    }, 90000);
    try {
      const s = await explainLocal(this.getUIContext().getHostContext() as common.UIAbilityContext, this.source);
      if (id === this.request) this.say('这段话的意思是：' + s);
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
  private items(): LessonItem[] { return lessons.filter((w: LessonItem) => this.source.includes(w.text)); }
  private openWords(): void {
    this.cancel();
    this.candidates = sourceWords(this.source, nativeReader.wordSpans(this.source));
    if (!this.candidates.length) { this.say('这段里没有可单独保存的汉字。'); return; }
    this.choosing = true; this.group = 0; this.first = -1; this.last = -1; this.studying = '';
    this.say('点一个词听读音。有词义的，还可以点“听这个词的意思”。想留下就点“加入字词本”。');
  }
  private preview(first: number, last: number): void {
    this.cued.add(this.source);
    this.first = first; this.last = last;
    this.studying = this.source.slice(this.candidates[first].start, this.candidates[last].end);
    this.say(this.studying);
  }
  private leaveWords(): void {
    this.cancel(); this.choosing = false; this.studying = ''; this.detail = '';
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
        this.say('这个词已经在字词本里了。'); return;
      }
      await writeBook(ctx, rows);
      this.matchQuestion();
      this.say((result === 'enrolled' ? '已加入复习：' : '已保存：') + this.studying);
    } catch { this.say('没有保存成功，请重试。'); }
    finally { this.saving = false; }
  }
  @Builder wordPicker() {
    Text('从原文选词').fontSize(26)
    Text(this.source).fontSize(20).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.candidates.slice(this.group * 8, this.group * 8 + 8), (w: SourceWord, local: number) => {
        Button(w.text).id('word-at-' + String(w.start)).margin(3)
          .backgroundColor(this.group * 8 + local >= this.first && this.group * 8 + local <= this.last ? '#285752' : '#505D65')
          .enabled(!this.saving).onClick(() => this.preview(this.group * 8 + local, this.group * 8 + local))
      }, (w: SourceWord) => String(w.start))
    }
    if (this.candidates.length > 8) {
      Row({ space: 8 }) {
        Button('上一组').enabled(this.group > 0 && !this.saving).onClick(() => { this.group--; this.studying = ''; this.first = -1; this.last = -1; this.say('上一组。'); })
        Button('下一组').enabled((this.group + 1) * 8 < this.candidates.length && !this.saving).onClick(() => { this.group++; this.studying = ''; this.first = -1; this.last = -1; this.say('下一组。'); })
      }
    }
    if (this.studying) {
      Text(this.studying).fontSize(32)
      Button('再听一次').onClick(() => this.say(this.studying))
      if (selectedMeaning(this.studying)) {
        Button('听这个词的意思').onClick(() => this.say(this.studying + '，' + selectedMeaning(this.studying)))
      }
      if (canExtend(this.candidates, this.first, this.last)) {
        Button('连着下一个词读').enabled(!this.saving).onClick(() => {
          this.preview(this.first, this.last + 1); this.group = Math.floor(this.last / 8)
        })
      }
      Button('加入字词本').enabled(!this.saving).onClick(() => this.save())
    }
    Text(this.detail).fontSize(18)
    Button('停止朗读').onClick(() => this.voice.stop())
    Button('返回原文').enabled(!this.saving).onClick(() => this.leaveWords())
  }
  build() {
    Scroll() {
      Column({ space: 14 }) {
        if (this.choosing) { this.wordPicker() } else {
        Text(this.sample ? ['试读 · 失物招领','试读 · 道路施工','试读 · 值班室告示'][this.sampleIndex] : '选中的原文').fontSize(24)
        Text(this.source).fontSize(28)
        Button('听原文').onClick(() => { this.cancel(); this.cued.add(this.source); this.say(this.source); })
        if (this.question) { Button('自己认一个词').onClick(() => this.practice()) }
        Button('听解释').enabled(!this.generating).onClick(() => this.explain())
        Button('从原文选词').onClick(() => this.openWords())
        ForEach(this.items(), (w: LessonItem) => {
          Button('学词：' + w.text).onClick(() => {
            this.cancel(); this.cued.add(this.source); this.studying = w.text; this.say(w.text + '。' + w.meaning + '比如：' + w.example)
          })
        }, (w: LessonItem) => w.text)
        if (this.studying) {
          Text(this.studying).fontSize(36)
          Button('加入字词本').enabled(!this.saving).onClick(() => this.save())
        }
        Text(this.detail).fontSize(18)
        Button('停止').onClick(() => { this.cancel(); this.detail = '已停止'; })
        if (this.sample) {
          if (this.sampleIndex === 0) {
            Button('在告示照片上选字').onClick(() => {
              this.cancel(); this.getUIContext().getRouter().pushUrl({ url: 'pages/Index', params: { demoPhoto: true } })
            })
          }
          Button('换份示例').onClick(() => {
            this.cancel(); this.sampleIndex = (this.sampleIndex + 1) % sampleNotices.length;
            this.studying = ''; this.detail = ''; this.source = sampleNotices[this.sampleIndex]; this.matchQuestion();
            this.say(this.question ? '这份告示里有字词本里的词。可以听原文，也可以先自己认一个词。' : '已换一份告示。点听原文就能听。');
          })
        }
        Button('返回原处').onClick(() => this.getUIContext().getRouter().back())
        Button('回首页').onClick(() => this.getUIContext().getRouter().back({ url: 'pages/Home' }))
        }
      }.width('100%').constraintSize({ maxWidth: 440 }).padding(18)
    }.width('100%').height('100%')
  }
}
