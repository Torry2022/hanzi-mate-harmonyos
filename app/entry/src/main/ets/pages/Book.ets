import { common } from '@kit.AbilityKit';
import { Word, makeWord } from '../learning/Words';
import { readBook, writeBook } from '../learning/WordStore';
import { Voice } from '../reading/Voice';
import { matches, SpokenLookup } from '../learning/SpokenLookup';

@Entry
@Component
struct Book {
  @State rows: Word[] = [];
  @State editing: boolean = false;
  @State draft: string = '';
  @State note: string = '';
  @State message: string = '';
  @State removeAt: number = -1;
  @State busy: boolean = false;
  @State listening: boolean = false;
  @State browsing: boolean = false;
  @State hits: Word[] = [];
  private voice: Voice = new Voice();
  private lookup: SpokenLookup = new SpokenLookup();
  private ctx(): common.UIAbilityContext { return this.getUIContext().getHostContext() as common.UIAbilityContext; }
  aboutToAppear(): void {
    try { this.rows = readBook(this.ctx()); } catch { this.message = '字词本暂时打不开，请返回重试。'; }
  }
  onPageHide(): void { this.voice.stop(); this.lookup.close(); this.listening = false; }
  aboutToDisappear(): void { this.lookup.close(); this.voice.close(); }
  private search(): void {
    this.voice.stop(); this.hits = []; this.listening = true; this.browsing = false; this.message = '请说想找的字词或姓名。';
    this.lookup.start(this.ctx(), this.rows, (heard: string) => {
      this.listening = false;
      try { this.hits = matches(this.rows, heard); }
      catch { this.say('这次没能分清读音，可以浏览字词。'); return; }
      if (!this.hits.length) { this.say(heard ? '我听到的是' + heard + '，本里没找到。' : '没听清，可以重说。'); return; }
      if (this.hits.length === 1) { this.say(this.hits[0].text + '。' + this.hits[0].note); return; }
      this.say(this.hits.every(w => !!w.note) ? '有几条读音一样。' + this.hits.map((w,i) => '第' + (i+1) + '条，' + w.note).join('。')
        : '有几条读音一样，只凭声音我分不清。')
    }, (reason: string) => { this.listening = false; this.say(reason); });
  }
  private say(s: string): void { this.message = s; this.voice.say(s, () => {}); }
  private async change(remove: boolean): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    try {
      const rows = readBook(this.ctx());
      const w = makeWord(this.draft, this.note, Date.now());
      if (remove) {
        const i = rows.findIndex(r => r.added === this.removeAt);
        if (i < 0) return;
        rows.splice(i, 1);
      } else {
        if (!w.text) { this.say('请先填入要保存的字词或姓名。'); return; }
        if (rows.some(r => r.text === w.text && r.note === w.note)) { this.say('这条已经在本里了。'); return; }
        rows.push(w);
      }
      await writeBook(this.ctx(), rows);
      this.rows = rows; this.editing = false; this.removeAt = -1; this.draft = ''; this.note = '';
      this.say(remove ? '已删除。' : '已保存：' + w.text);
    } catch { this.say('没有保存更改，请重试。'); } finally { this.busy = false; }
  }
  build() {
    Scroll() {
      Column({ space: 12 }) {
        Text('我的字词本').fontSize(28)
        if (this.editing) {
          TextInput({ placeholder: '字、词或姓名', text: this.draft }).maxLength(32).onChange(v => this.draft = v)
          TextInput({ placeholder: '备注（可不填）', text: this.note }).maxLength(48).onChange(v => this.note = v)
          Text('请核对汉字，读音相同不一定是同一个字。')
          Button('确认保存').enabled(!this.busy).onClick(() => this.change(false))
          Button('取消').onClick(() => { this.editing = false; this.draft = ''; this.note = ''; })
        } else {
          Button(this.listening ? '取消收音' : '语音查找').enabled(this.rows.length > 0).onClick(() => {
            if (this.listening) { this.lookup.close(); this.listening = false; this.message = ''; } else this.search();
          })
          Button('浏览字词').onClick(() => { this.lookup.close(); this.listening = false; this.browsing = true; this.hits = []; })
          Button('添加字词或姓名').onClick(() => { this.lookup.close(); this.listening = false; this.editing = true; this.removeAt = -1; })
          if (!this.rows.length) { Text('本里还没有字词。可以在读完一段文字后保存，也可以在这里添加。') }
          ForEach(this.browsing ? this.rows : this.hits, (w: Word) => {
            Row({ space: 8 }) {
              Button('听：' + w.text).layoutWeight(1).onClick(() => this.say(w.text + (w.note ? '，' + w.note : '')))
              Button('删除').onClick(() => { this.removeAt = w.added; this.say('要从本里删除' + w.text + '吗？'); })
            }
            if (this.removeAt === w.added) {
              Row({ space: 8 }) {
                Button('确认删除').enabled(!this.busy).onClick(() => this.change(true))
                Button('保留').onClick(() => this.removeAt = -1)
              }
            }
          }, (w: Word) => String(w.added))
        }
        Text(this.message)
        Button('停止朗读').onClick(() => this.voice.stop())
        Button('回首页').onClick(() => this.getUIContext().getRouter().back())
      }.width('100%').constraintSize({ maxWidth: 440 }).padding(16)
    }.width('100%').height('100%')
  }
}
