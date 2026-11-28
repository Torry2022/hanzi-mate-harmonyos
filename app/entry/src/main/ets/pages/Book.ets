import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { Word, correctEntry, lessons, makeWord, needsNewEntry } from '../learning/Words';
import { readBook, writeBook } from '../learning/WordStore';
import { Voice } from '../reading/Voice';
import { matches, SpokenLookup } from '../learning/SpokenLookup';

@Entry
@Component
struct Book {
  @State rows: Word[] = [];
  @State editing: boolean = false;
  @State checking: boolean = false;
  @State draft: string = '';
  @State note: string = '';
  @State message: string = '';
  @State deleting: boolean = false;
  @State busy: boolean = false;
  @State listening: boolean = false;
  @State browsing: boolean = false;
  @State hits: Word[] = [];
  @State group: number = 0;
  @State focused: Word | undefined = undefined;
  @State original: Word | undefined = undefined;
  private voice: Voice = new Voice();
  private lookup: SpokenLookup = new SpokenLookup();
  private ctx(): common.UIAbilityContext { return this.getUIContext().getHostContext() as common.UIAbilityContext; }
  aboutToAppear(): void {
    try { this.rows = readBook(this.ctx()); } catch { this.message = '字词本暂时打不开，请返回重试。'; return; }
    try {
      const db = preferences.getPreferencesSync(this.ctx(), { name: 'guidance' });
      const key = this.rows.length ? 'book-heard' : 'empty-book-heard';
      if (db.getSync(key, false) !== true) {
        const guide = this.rows.length ? '要找哪个字词或姓名，点上面的话筒。想听本里有哪些，点下面的书。' :
          '本里还没有字词。读完一段文字可以留下想认的词，也可以请家人在这里添加姓名。';
        this.voice.say(guide, ok => {
          if (ok) { db.putSync(key, true); db.flush().catch(() => {}); }
        });
      }
    } catch { /* A missing guidance preference must not prevent browsing the book. */ }
  }
  onPageHide(): void { this.stopLookup(); }
  aboutToDisappear(): void { this.lookup.close(); this.voice.close(); }
  private stopLookup(): void { this.voice.stop(); this.lookup.close(); this.listening = false; }
  private entries(): Word[] { return this.browsing ? this.rows : this.hits; }
  private page(): Word[] { return this.entries().slice(this.group * 4, this.group * 4 + 4); }
  private say(s: string): void { this.message = s; this.voice.say(s, () => {}); }
  private readGroup(): void {
    if (!this.page().length) return;
    if (!this.browsing && this.hits.every(w => w.note === this.hits[0].note)) {
      const clue = this.hits[0].note;
      this.say(clue ? '有几条都对得上，备注都是' + clue + '。只凭这条备注不能确定是哪一个。' :
        '有几条都对得上，本里没留能区分的备注。只凭读音不能确定是哪一个。');
      return;
    }
    const parts = this.page().map((w, i) => String(i + 1) + '，' + (this.browsing ? this.describe(w) : (w.note || '没有备注')));
    this.say((this.browsing ? '' : '有几条都对得上。听到要找的那条，点对应的数字。') + parts.join('。') + '。');
  }
  private describe(w: Word): string { return w.text + (w.note ? '，' + w.note : ''); }
  private openWord(w: Word): void { this.focused = w; this.deleting = false; this.say(this.describe(w)); }
  private leaveDetail(): void {
    this.focused = undefined; this.deleting = false; this.voice.stop(); this.message = '';
    if (this.browsing || this.hits.length > 1) this.readGroup(); else this.hits = [];
  }
  private startBrowse(): void {
    this.stopLookup(); this.browsing = true; this.group = 0; this.hits = []; this.message = ''; this.readGroup();
  }
  private search(): void {
    this.stopLookup(); this.focused = undefined; this.group = 0; this.hits = []; this.browsing = false;
    this.listening = true; this.message = '正在准备语音查找。';
    this.lookup.start(this.ctx(), this.rows, (heard: string) => {
      this.listening = false;
      try { this.hits = matches(this.rows, heard); }
      catch { this.say('这次没能分清读音，可以浏览字词。'); return; }
      if (!this.hits.length) {
        const retry = this.rows.some(w => !!w.note) ? '可以再说一次，或说存过的备注。' : '可以再说一次，或点浏览字词。';
        this.say((heard ? '我听到的是' + heard + '，本里没找到。' : '没听清。') + retry);
        return;
      }
      if (this.hits.length === 1) { this.openWord(this.hits[0]); return; }
      this.readGroup();
    }, (reason: string) => { this.listening = false; this.say(reason); },
    (ready: () => void) => { this.message = '请说想找的字词或姓名。'; this.voice.say('请说。', () => ready()); },
    () => { this.message = '正在听。'; });
  }
  private correct(): void {
    if (!this.focused) return;
    this.voice.stop(); this.original = this.focused; this.draft = this.focused.text; this.note = this.focused.note;
    this.focused = undefined; this.editing = true; this.message = '';
  }
  private resetDraft(): void {
    this.editing = false; this.checking = false; this.original = undefined; this.draft = ''; this.note = ''; this.message = '';
  }
  private cancelDraft(): void {
    const original = this.original; this.resetDraft();
    if (original) this.openWord(original);
  }
  onBackPress(): boolean {
    if (this.busy) return true;
    if (this.deleting) { this.deleting = false; this.say('保留这条。'); return true; }
    if (this.focused) { this.leaveDetail(); return true; }
    if (this.checking) { this.checking = false; this.message = ''; return true; }
    if (this.editing) { this.cancelDraft(); return true; }
    if (this.browsing || this.hits.length) {
      this.browsing = false; this.hits = []; this.group = 0; this.message = ''; this.voice.stop(); return true;
    }
    return false;
  }
  private async change(remove: boolean): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    try {
      const rows = readBook(this.ctx());
      let w = makeWord(this.draft, this.note, Date.now());
      const original = this.original;
      const separate = !!original && needsNewEntry(original, this.draft);
      if (remove) {
        const id = this.focused?.added;
        const i = rows.findIndex(r => r.added === id);
        if (i < 0) return;
        rows.splice(i, 1);
      } else if (original) {
        const updated = correctEntry(rows, original.added, this.draft, this.note, separate, Date.now());
        if (!updated) { this.say('没有改动，请检查是否已有相同的字词和备注。'); return; }
        w = updated;
      } else {
        if (!w.text) return;
        if (rows.some(r => r.text === w.text && r.note === w.note)) { this.say('这条已经在本里了。'); return; }
        rows.push(w);
      }
      await writeBook(this.ctx(), rows);
      this.rows = rows; this.resetDraft();
      if (remove) {
        const id = this.focused?.added;
        this.hits = this.hits.filter(w => w.added !== id); this.focused = undefined; this.deleting = false;
        this.group = Math.min(this.group, Math.max(0, Math.ceil(this.entries().length / 4) - 1));
      }
      if (original) {
        // A changed note may no longer match the earlier spoken query.
        this.browsing = true; this.hits = []; this.group = Math.floor(rows.findIndex(r => r.added === w.added) / 4);
        this.focused = w;
      }
      this.say(remove ? '已删除。' : separate ? '已另存为新条，原来那条还在。' : '已保存：' + w.text);
    } catch { this.say('没有保存更改，请重试。'); } finally { this.busy = false; }
  }
  build() {
    Scroll() {
      Column({ space: 12 }) {
        Text('我的字词本').fontSize(28)
        if (this.focused) {
          Text(this.focused.text).fontSize(36)
          if (this.focused.note) { Text(this.focused.note).fontSize(24) }
          Button('再听一次').onClick(() => { if (this.focused) this.say(this.describe(this.focused)); })
          if (!this.deleting && lessons.some(l => l.text === this.focused?.text)) {
            Button('听词义和例句').onClick(() => {
              const l = lessons.find(w => w.text === this.focused?.text);
              if (l) this.say(l.text + '。' + l.meaning + '比如：' + l.example)
            })
          }
          Button('返回字词本').enabled(!this.busy).onClick(() => this.leaveDetail())
          if (this.deleting) {
            Button('确认删除').enabled(!this.busy).onClick(() => this.change(true))
            Button('保留').enabled(!this.busy).onClick(() => { this.deleting = false; this.say('保留这条。'); })
          } else {
            Button('修改写法或备注').onClick(() => this.correct())
            Button('删除这条').onClick(() => {
              if (this.focused) { this.deleting = true; this.say('要删除' + this.describe(this.focused) + '吗？这条的练习记录也会删除。'); }
            })
          }
        } else if (this.checking) {
          Text('核对写法').fontSize(24)
          Text(this.draft.trim()).fontSize(36)
          if (this.note.trim()) { Text(this.note.trim()).fontSize(22) }
          Text('请看清每个字再保存。同音的姓名，听起来可能完全一样。')
          if (this.original && needsNewEntry(this.original, this.draft)) {
            Text('原来的写法已经练过。新写法另存一条，原来的字词和练习记录保留。')
            Button('另存为新条').enabled(!this.busy).onClick(() => this.change(false))
          } else { Button('确认保存').enabled(!this.busy).onClick(() => this.change(false)) }
          Button('返回修改').enabled(!this.busy).onClick(() => { this.checking = false; this.message = ''; })
        } else if (this.editing) {
          TextInput({ placeholder: '字、词或姓名', text: this.draft }).id('bookWord').maxLength(32).onChange(v => this.draft = v)
          TextInput({ placeholder: '备注（可不填）', text: this.note }).id('bookNote').maxLength(48).onChange(v => this.note = v)
          Button('核对写法').enabled(!!this.draft.trim()).onClick(() => { this.checking = true; this.message = ''; })
          Button('取消').onClick(() => this.cancelDraft())
        } else {
          Button({ type: ButtonType.Normal }) {
            Row({ space: 12 }) {
              SymbolGlyph($r('sys.symbol.mic')).fontSize(27).fontColor([Color.White])
              Text(this.listening ? '取消收音' : '语音查找').fontSize(22).fontColor(Color.White)
            }.padding(10)
          }.width('100%').borderRadius(12).backgroundColor('#285752').enabled(this.rows.length > 0).onClick(() => {
            if (this.listening) { this.stopLookup(); this.message = ''; } else this.search();
          })
          Button({ type: ButtonType.Normal }) {
            Row({ space: 12 }) {
              SymbolGlyph($r('sys.symbol.book')).fontSize(27).fontColor([Color.White])
              Text('浏览字词').fontSize(22).fontColor(Color.White)
            }.padding(10)
          }.width('100%').borderRadius(12).backgroundColor('#285752').onClick(() => this.startBrowse())
          Button('添加字词或姓名').onClick(() => { this.stopLookup(); this.editing = true; this.message = ''; })
          if (!this.rows.length) { Text('本里还没有字词。可以在读完一段文字后保存，也可以在这里添加。') }
          ForEach(this.page(), (w: Word, i: number) => {
            Button({ type: ButtonType.Normal }) {
              Row({ space: 12 }) {
                Text(String(i + 1)).fontSize(24)
                Column() {
                  Text(w.text).fontSize(25)
                  if (w.note) { Text(w.note).fontSize(18) }
                }.alignItems(HorizontalAlign.Start)
              }.padding(8)
            }.width('100%').borderRadius(12).backgroundColor('#DBEBE8')
            .accessibilityText('听：' + this.describe(w)).onClick(() => this.openWord(w))
          }, (w: Word, i: number) => String(w.added) + ':' + String(i))
          if (this.page().length) { Button('听这一组').onClick(() => this.readGroup()) }
          if (this.entries().length > 4) {
            Row({ space: 12 }) {
              Button('上一组').enabled(this.group > 0).onClick(() => { this.group--; this.readGroup(); })
              Button('下一组').enabled((this.group + 1) * 4 < this.entries().length).onClick(() => { this.group++; this.readGroup(); })
            }
          }
        }
        Text(this.message)
        Button('停止朗读').onClick(() => { if (this.listening) { this.stopLookup(); this.message = ''; } else this.voice.stop(); })
        Button('回首页').enabled(!this.busy).onClick(() => this.getUIContext().getRouter().back())
      }.width('100%').constraintSize({ maxWidth: 440 }).padding(16)
    }.width('100%').height('100%')
  }
}
