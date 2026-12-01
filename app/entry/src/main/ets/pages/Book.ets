import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { Word, correctEntry, lessons, makeWord, needsNewEntry } from '../learning/Words';
import { readBook, writeBook } from '../learning/WordStore';
import { Voice } from '../reading/Voice';
import { matches, SpokenLookup } from '../learning/SpokenLookup';
import { ActionTone, AppActionButton, AppHeader, AppQuietActionRow, AppStatusCard,
  StatusTone } from '../ui/AppComponents';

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
  @State managing: boolean = false;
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
  private groupSummary(): string {
    return '第 ' + String(this.group + 1) + ' 组，共 ' + String(Math.ceil(this.entries().length / 4)) + ' 组';
  }
  private say(s: string): void { this.message = s; this.voice.say(s, () => {}); }
  private readGroup(): void {
    if (!this.page().length) return;
    const position = this.entries().length > 4 ? this.groupSummary() + '。' : '';
    if (!this.browsing && this.hits.every(w => w.note === this.hits[0].note)) {
      const clue = this.hits[0].note;
      this.say(position + (clue ? '有几条都对得上，备注都是' + clue + '。只凭这条备注不能确定是哪一个。' :
        '有几条都对得上，本里没留能区分的备注。只凭读音不能确定是哪一个。'));
      return;
    }
    const parts = this.page().map((w, i) => String(i + 1) + '，' + (this.browsing ? this.describe(w) : (w.note || '没有备注')));
    this.say(position + (this.browsing ? '' : '有几条都对得上。听到要找的那条，点对应的数字。') + parts.join('。') + '。');
  }
  private describe(w: Word): string { return w.text + (w.note ? '，' + w.note : ''); }
  private openWord(w: Word): void {
    this.focused = w; this.managing = false; this.deleting = false; this.say(this.describe(w));
  }
  private leaveDetail(): void {
    this.focused = undefined; this.managing = false; this.deleting = false; this.voice.stop(); this.message = '';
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
    this.editing = false; this.checking = false; this.managing = false;
    this.original = undefined; this.draft = ''; this.note = ''; this.message = '';
  }
  private cancelDraft(): void {
    const original = this.original; this.resetDraft();
    if (original) this.openWord(original);
  }
  onBackPress(): boolean {
    if (this.busy) return true;
    if (this.deleting) { this.deleting = false; this.say('保留这条。'); return true; }
    if (this.managing) { this.managing = false; this.message = ''; return true; }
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
  private back(): void {
    if (!this.onBackPress()) this.getUIContext().getRouter().back();
  }
  private home(): void {
    this.stopLookup();
    this.getUIContext().getRouter().back({ url: 'pages/Home' });
  }
  build() {
    Column() {
      AppHeader({ title: this.focused ? '字词详情' : this.checking ? '核对写法' :
        this.editing ? (this.original ? '修改字词' : '添加字词或姓名') : '字词本', showHome: true,
        onBack: () => this.back(), onHome: () => this.home() })
        .padding({ left: 20, right: 20, top: 20, bottom: 12 })
      Scroll() {
      Column({ space: 16 }) {
        if (this.focused) {
          Column({ space: 8 }) {
            Text(this.focused.text).fontSize(36).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
            if (this.focused.note) { Text(this.focused.note).fontSize(21).fontColor($r('app.color.body')) }
          }.width('100%').padding(20).borderRadius(26).backgroundColor($r('app.color.accent_soft'))
            .alignItems(HorizontalAlign.Start)
          AppActionButton({ icon: $r('sys.symbol.speaker_wave_2'), label: '再听一次', tone: ActionTone.Primary,
            onAction: () => { if (this.focused) this.say(this.describe(this.focused)); } })
          if (!this.deleting && lessons.some(l => l.text === this.focused?.text)) {
            AppActionButton({ icon: $r('sys.symbol.speaker_wave_2'), label: '听词义和例句', onAction: () => {
              const l = lessons.find(w => w.text === this.focused?.text);
              if (l) this.say(l.text + '。' + l.meaning + '比如：' + l.example)
            } })
          }
          if (this.deleting) {
            AppStatusCard({ icon: $r('sys.symbol.exclamationmark_circle'), message: this.message, tone: StatusTone.Error })
            AppActionButton({ icon: $r('sys.symbol.trash'), label: '确认删除', tone: ActionTone.Danger,
              available: !this.busy, onAction: () => this.change(true) })
            AppActionButton({ icon: $r('sys.symbol.chevron_left'), label: '保留', available: !this.busy,
              onAction: () => { this.deleting = false; this.say('保留这条。'); } })
          } else if (this.managing) {
            AppActionButton({ icon: $r('sys.symbol.square_and_pencil'), label: '修改写法或备注', onAction: () => this.correct() })
            AppActionButton({ icon: $r('sys.symbol.trash'), label: '删除这条', onAction: () => {
              if (this.focused) {
                this.deleting = true;
                this.say('要删除' + this.describe(this.focused) + '吗？' +
                  (this.focused.learnedFromText ? '这条的练习记录也会删除。' : '删除后不能恢复。'));
              }
            } })
            AppActionButton({ icon: $r('sys.symbol.chevron_left'), label: '返回听读', onAction: () => {
              this.managing = false; this.message = '';
            } })
          } else {
            AppActionButton({ icon: $r('sys.symbol.square_and_pencil'), label: '管理这条', onAction: () => {
              this.voice.stop(); this.managing = true; this.message = '';
            } })
          }
        } else if (this.checking) {
          Column({ space: 8 }) {
            Text(this.draft.trim()).fontSize(36).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
            if (this.note.trim()) { Text(this.note.trim()).fontSize(21).fontColor($r('app.color.body')) }
          }.width('100%').padding(20).borderRadius(26).backgroundColor($r('app.color.surface_card'))
            .shadow({ radius: 6, color: '#0D0E342F', offsetX: 0, offsetY: 2 }).alignItems(HorizontalAlign.Start)
          AppStatusCard({ icon: $r('sys.symbol.exclamationmark_circle'),
            message: '请看清每个字再保存。同音的姓名，听起来可能完全一样。', tone: StatusTone.Warm })
          if (this.original && needsNewEntry(this.original, this.draft)) {
            AppStatusCard({ icon: $r('sys.symbol.book'),
              message: '原来的写法已经练过。新写法会另存一条，原来的字词和练习记录保留。', tone: StatusTone.Info })
            AppActionButton({ icon: $r('sys.symbol.book'), label: '另存为新条', tone: ActionTone.Primary,
              available: !this.busy, onAction: () => this.change(false) })
          } else {
            AppActionButton({ icon: $r('sys.symbol.checkmark_circle'), label: '确认保存', tone: ActionTone.Primary,
              available: !this.busy, onAction: () => this.change(false) })
          }
          AppActionButton({ icon: $r('sys.symbol.chevron_left'), label: '返回修改', available: !this.busy,
            onAction: () => { this.checking = false; this.message = ''; } })
        } else if (this.editing) {
          Text('写下要保存的字词或姓名').width('100%').fontSize(18).fontColor($r('app.color.body'))
          TextInput({ placeholder: '字、词或姓名', text: this.draft }).id('bookWord').maxLength(32)
            .constraintSize({ minHeight: 60 }).fontSize(22).fontColor($r('app.color.ink')).placeholderColor($r('app.color.muted'))
            .backgroundColor($r('app.color.surface_card')).borderRadius(20)
            .border({ width: 1, color: $r('app.color.control_border') }).padding({ left: 16, right: 16 })
            .accessibilityText('字、词或姓名')
            .onChange(v => this.draft = v)
          Text('备注可以帮助区分同音姓名，也可以不填').width('100%').fontSize(18).fontColor($r('app.color.body'))
          TextInput({ placeholder: '例如：楼上邻居', text: this.note }).id('bookNote').maxLength(48)
            .constraintSize({ minHeight: 60 }).fontSize(22).fontColor($r('app.color.ink')).placeholderColor($r('app.color.muted'))
            .backgroundColor($r('app.color.surface_card')).borderRadius(20)
            .border({ width: 1, color: $r('app.color.control_border') }).padding({ left: 16, right: 16 })
            .accessibilityText('备注，可不填')
            .onChange(v => this.note = v)
          AppActionButton({ icon: $r('sys.symbol.checkmark_circle'), label: '核对写法', tone: ActionTone.Primary,
            available: !!this.draft.trim(), onAction: () => { this.checking = true; this.message = ''; } })
          AppActionButton({ icon: $r('sys.symbol.xmark'), label: '取消', onAction: () => this.cancelDraft() })
        } else {
          AppActionButton({ icon: $r('sys.symbol.mic'), label: this.listening ? '取消收音' : '语音查找',
            tone: ActionTone.Primary, available: this.rows.length > 0, onAction: () => {
              if (this.listening) { this.stopLookup(); this.message = ''; } else this.search();
            } })
          Column() {
            AppQuietActionRow({ icon: $r('sys.symbol.book'), label: '浏览字词', available: this.rows.length > 0,
              showArrow: true, onAction: () => this.startBrowse() })
            Divider().color($r('app.color.hairline')).margin({ left: 68, right: 16 })
            AppQuietActionRow({ icon: $r('sys.symbol.square_and_pencil'), label: '添加字词或姓名', showArrow: true,
              onAction: () => { this.stopLookup(); this.editing = true; this.message = ''; } })
          }.width('100%').backgroundColor($r('app.color.surface_quiet')).borderRadius(24).clip(true)
          if (!this.rows.length) {
            AppStatusCard({ icon: $r('sys.symbol.book'),
              message: '本里还没有字词。读完一段文字后可以留下想认的词，也可以请家人在这里添加姓名。', tone: StatusTone.Info })
          }
          if (this.page().length && this.entries().length > 4) {
            AppStatusCard({ icon: $r('sys.symbol.list_bullet'), message: this.groupSummary(), tone: StatusTone.Info })
          }
          ForEach(this.page(), (w: Word, i: number) => {
            Button({ type: ButtonType.Normal }) {
              Row({ space: 14 }) {
                Text(String(i + 1)).fontSize(26).fontWeight(FontWeight.Bold).fontColor($r('app.color.primary'))
                Column({ space: 4 }) {
                  Text(w.text).fontSize(25).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
                  if (w.note) { Text(w.note).fontSize(18).fontColor($r('app.color.body')) }
                }.layoutWeight(1).alignItems(HorizontalAlign.Start)
                SymbolGlyph($r('sys.symbol.speaker_wave_2')).fontSize(24).fontColor([$r('app.color.primary')])
              }.width('100%').padding(16)
            }.width('100%').borderRadius(22).backgroundColor($r('app.color.primary_soft'))
            .accessibilityText('听：' + this.describe(w)).onClick(() => this.openWord(w))
          }, (w: Word, i: number) => String(w.added) + ':' + String(i))
          if (this.page().length) {
            AppActionButton({ icon: $r('sys.symbol.speaker_wave_2'), label: '听这一组', onAction: () => this.readGroup() })
          }
          if (this.entries().length > 4) {
            Grid() {
              GridItem() { AppActionButton({ icon: $r('sys.symbol.chevron_left'), label: '上一组', available: this.group > 0,
                onAction: () => { this.group--; this.readGroup(); } }) }
              GridItem() { AppActionButton({ icon: $r('sys.symbol.chevron_right'), label: '下一组',
                available: (this.group + 1) * 4 < this.entries().length,
                onAction: () => { this.group++; this.readGroup(); } }) }
            }.columnsTemplate('1fr 1fr').columnsGap(10).width('100%')
          }
        }
        if (this.message && !this.deleting) {
          AppStatusCard({ icon: this.listening ? $r('sys.symbol.mic') : $r('sys.symbol.speaker_wave_2'), message: this.message,
            tone: this.message.includes('没有') || this.message.includes('没找到') || this.message.includes('打不开') ?
              StatusTone.Error : this.message.includes('已保存') || this.message.includes('已删除') ? StatusTone.Success : StatusTone.Info })
        }
        if (this.message || this.listening) {
          AppActionButton({ icon: $r('sys.symbol.stop_circle'), label: '停止朗读', onAction: () => {
            if (this.listening) { this.stopLookup(); this.message = ''; } else this.voice.stop();
          } })
        }
      }.width('100%').constraintSize({ minHeight: '100%', maxWidth: 440 })
        .padding({ left: 20, right: 20, top: 4, bottom: 28 })
      }.width('100%').layoutWeight(1)
    }.width('100%').height('100%').backgroundColor($r('app.color.canvas'))
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }
}
