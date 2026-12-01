import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { camera, cameraPicker } from '@kit.CameraKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { image } from '@kit.ImageKit';
import { fit, hit, span, LineBox, ViewBox } from '../reading/Selection';
import { decodePhoto, readLines } from '../reading/PhotoText';
import { Voice } from '../reading/Voice';
import { noticeQuestion } from '../learning/NoticePractice';
import { readBook } from '../learning/WordStore';
import { lessons } from '../learning/Words';
import { ActionTone, AppActionButton, AppCardLabel, AppHeader, AppQuietActionRow, AppStatusCard,
  StatusTone } from '../ui/AppComponents';
interface ReaderParams { demoPhoto?: boolean }

@Entry
@Component
struct Index {
  @State photo: image.PixelMap | undefined = undefined;
  @State lines: LineBox[] = [];
  @State chosen: number[] = [];
  @State widthVp: number = 0;
  @State heightVp: number = 0;
  @State iw: number = 1;
  @State ih: number = 1;
  @State hint: string = '';
  @State busy: boolean = false;
  @State pickingRange: boolean = false;
  @State start: number = -1;
  @State canPractice: boolean = false;
  @State choosingPractice: boolean = false;
  @State silentSelection: boolean = false;
  private samplePhoto: boolean = false;
  private cuedWords: Set<string> = new Set();
  private revision: number = 0;
  private voice: Voice = new Voice();
  private visible: boolean = true;
  private supportsOCR: boolean = canIUse('SystemCapability.AI.OCR.TextRecognition');
  private entryGuide(): string {
    return this.supportsOCR ? '上面拍照，中间选手机里已有的照片，也可以先试读一份示例文字。' :
      '这台设备不能识别照片里的字。可以试读示例文字，或者回首页。';
  }
  aboutToAppear(): void {
    const p = this.getUIContext().getRouter().getParams() as ReaderParams;
    if (p?.demoPhoto) this.choose(false, true);
    else this.narrate(this.entryGuide());
  }

  private view(): ViewBox { return fit(this.iw, this.ih, this.widthVp, this.heightVp); }
  private narrate(s: string): void {
    this.hint = s;
    if (this.visible) this.voice.say(s, ok => { if (!ok) this.hint = '语音暂不可用。' + s; });
  }
  private reset(): void {
    this.revision++;
    this.voice.stop();
    const old = this.photo;
    this.photo = undefined;
    if (old) old.release().catch(() => {});
    this.lines = [];
    this.chosen = [];
    this.busy = false;
    this.pickingRange = false;
    this.start = -1;
    this.canPractice = false; this.choosingPractice = false; this.silentSelection = false; this.cuedWords.clear();
    this.hint = '';
  }
  onPageHide(): void { this.visible = false; this.voice.stop(); }
  onPageShow(): void { this.visible = true; }
  aboutToDisappear(): void { this.reset(); this.voice.close(); }
  onBackPress(): boolean {
    if (!this.photo && !this.busy) return false;
    this.reset();
    this.narrate(this.entryGuide());
    return true;
  }

  private async choose(takePhoto: boolean = false, demoPhoto: boolean = false): Promise<void> {
    this.voice.stop();
    const turn = ++this.revision;
    this.busy = true;
    this.hint = '';
    let map: image.PixelMap | undefined = undefined;
    let step: string = 'select';
    try {
      let uri: string = '';
      if (demoPhoto) {
        step = 'sample-decode';
        const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
        const bytes = await ctx.resourceManager.getMediaContent($r('app.media.lost_notice').id);
        const src = image.createImageSource(bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength));
        try { map = await src.createPixelMap({ desiredPixelFormat: image.PixelMapFormat.RGBA_8888 }); }
        finally { await src.release(); }
      } else if (takePhoto) {
        const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
        const result = await cameraPicker.pick(ctx, [cameraPicker.PickerMediaType.PHOTO],
          { cameraPosition: camera.CameraPosition.CAMERA_POSITION_BACK });
        if (result.resultCode === 0) uri = result.resultUri;
      } else {
        const pick = await new photoAccessHelper.PhotoViewPicker().select({
          MIMEType: photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE, maxSelectNumber: 1
        });
        if (pick.photoUris.length) uri = pick.photoUris[0];
      }
      if (turn !== this.revision || (!uri && !map)) return;
      this.hint = '正在识别照片里的文字';
      step = 'decode';
      if (!map) map = await decodePhoto(uri);
      if (turn !== this.revision) return;
      const info = await map.getImageInfo();
      let found: LineBox[] = [];
      let failedOCR: boolean = false;
      try { found = await readLines(map); }
      catch (e) {
        failedOCR = true;
        hilog.warn(0x0000, 'HanziReader', 'OCR failed: syscap=%{public}s, error=%{public}s, code=%{public}s',
          String(canIUse('SystemCapability.AI.OCR.TextRecognition')), (e as Error).name, String((e as BusinessError).code));
      }
      if (turn !== this.revision) return;
      const previous = this.photo;
      this.photo = map;
      map = undefined;
      if (previous) previous.release().catch(() => {});
      this.iw = info.size.width;
      this.ih = info.size.height;
      this.lines = found;
      this.chosen = [];
      this.start = -1;
      this.pickingRange = false;
      this.samplePhoto = demoPhoto;
      this.choosingPractice = false; this.silentSelection = false; this.cuedWords.clear();
      try {
        this.canPractice = found.length > 0 && !!noticeQuestion(found.map(l => l.text).join('\n'),
          readBook(this.getUIContext().getHostContext() as common.UIAbilityContext), demoPhoto ? 'sample' : 'photo', false);
      } catch { this.canPractice = false; }
      this.narrate(found.length ? '点照片里想听的那行字。想听一段，点下面的“读几行”。' +
        (this.canPractice ? '想看看自己是否认得学过的词，也可以点“认读学过的词”。' : '') :
        (!this.supportsOCR ? '这是示例照片。这台设备不能识别照片里的字。' :
        failedOCR ? '这次没能识别照片里的字。可以返回重选。' : '这张照片里没认出字，可以换张照片。'));
    } catch (e) {
      hilog.warn(0x0000, 'HanziReader', 'Photo stage=%{public}s code=%{public}d', step, (e as BusinessError).code);
      if (turn === this.revision) this.narrate('这次没能读到照片，可以重新选图。');
    } finally {
      if (map) { try { await map.release(); } catch {} }
      if (turn === this.revision) this.busy = false;
    }
  }
  private play(): void {
    if (!this.chosen.length) return;
    const text = this.chosen.map((i: number) => this.lines[i].text).join('');
    this.silentSelection = false;
    lessons.forEach(w => { if (text.includes(w.text)) this.cuedWords.add(w.text); });
    this.hint = text;
    this.voice.say(text, ok => {
      this.hint = ok ? text : '朗读暂不可用，可以重试。';
    });
  }
  private tap(x: number, y: number): void {
    if (this.busy) return;
    const i = hit(this.lines, this.view(), x, y);
    if (i < 0) {
      this.narrate(!this.supportsOCR ? '这台设备不能识别照片里的字。' :
        this.lines.length ? '这里选不准。请点在一行字的边框里面。' : '这张照片还没有可朗读的文字。可以换张照片。');
      return;
    }
    if (!this.pickingRange) {
      this.chosen = [i];
      if (this.choosingPractice) {
        this.choosingPractice = false; this.silentSelection = true;
        const source = this.lines[i].text;
        try {
          const rows = readBook(this.getUIContext().getHostContext() as common.UIAbilityContext);
          const q = noticeQuestion(source, rows, this.samplePhoto ? 'sample' : 'photo', false);
          if (q) {
            const target = rows.find(w => w.added === q.wordId)!.text;
            q.priorCue = this.cuedWords.has(target);
            this.cuedWords.add(target);
            this.getUIContext().getRouter().pushUrl({ url: 'pages/Review', params: q }); return;
          }
        } catch { /* Reading the original remains available. */ }
        this.narrate('这行没有能练的词。点听原文就能听。');
      } else this.play();
      return;
    }
    if (this.start < 0) {
      this.start = i;
      this.chosen = [i];
      this.narrate('再点想听的最后一行。');
      return;
    }
    const ids = span(this.lines, this.start, i);
    this.start = -1;
    if (!ids.length) {
      this.chosen = [];
      this.narrate('这几行不容易分清。请重新点同一栏的第一行。');
      return;
    }
    this.chosen = ids;
    this.pickingRange = false;
    this.play();
  }
  private range(): void {
    if (this.pickingRange) {
      this.pickingRange = false; this.start = -1; this.chosen = [];
      this.narrate('已取消。点一行就能听。');
    } else {
      this.start = this.chosen.length === 1 ? this.chosen[0] : -1;
      this.pickingRange = true;
      if (this.start < 0) this.chosen = [];
      this.narrate(this.start < 0 ? '点想听的第一行。' : '从刚才那行开始。再点最后一行。');
    }
  }

  build() {
    if (!this.photo) {
      Column() {
        AppHeader({ title: '读生活文字', showHome: true,
          onBack: () => this.getUIContext().getRouter().back(),
          onHome: () => this.getUIContext().getRouter().back({ url: 'pages/Home' }) })
          .padding({ left: 20, right: 20, top: 20, bottom: 12 })
        Scroll() {
          Column({ space: 18 }) {
          if (this.supportsOCR) {
            AppActionButton({ icon: $r('sys.symbol.camera'), label: '拍照读文字', tone: ActionTone.Primary,
              available: !this.busy, onAction: () => this.choose(true) })
          }
          if (!this.supportsOCR) {
            AppActionButton({ icon: $r('sys.symbol.doc_text'), label: '试读示例文字',
              tone: ActionTone.Primary, available: !this.busy,
              onAction: () => this.getUIContext().getRouter().pushUrl({ url: 'pages/Lesson' }) })
          }
          Column() {
            if (this.supportsOCR) {
              AppQuietActionRow({ icon: $r('sys.symbol.camera'), label: '从图库读文字', available: !this.busy,
                showArrow: true, onAction: () => this.choose() })
              Divider().color($r('app.color.hairline')).margin({ left: 68, right: 16 })
              AppQuietActionRow({ icon: $r('sys.symbol.doc_text'), label: '试读示例文字', available: !this.busy,
                showArrow: true, onAction: () => this.getUIContext().getRouter().pushUrl({ url: 'pages/Lesson' }) })
              Divider().color($r('app.color.hairline')).margin({ left: 68, right: 16 })
            }
            AppQuietActionRow({ icon: $r('sys.symbol.speaker_wave_2'), label: '听操作说明', showArrow: true,
              onAction: () => this.narrate(this.entryGuide()) })
          }.width('100%').backgroundColor($r('app.color.surface_quiet')).borderRadius(24).clip(true)
          if (this.hint) {
            AppStatusCard({ icon: this.busy ? $r('sys.symbol.clock') : $r('sys.symbol.speaker_wave_2'), message: this.hint,
              tone: this.busy ? StatusTone.Warm :
                this.hint.includes('不能') || this.hint.includes('没能') ? StatusTone.Error : StatusTone.Info })
          }
          }.width('100%').constraintSize({ minHeight: '100%', maxWidth: 440 })
            .padding({ left: 20, right: 20, top: 4, bottom: 28 })
        }.width('100%').layoutWeight(1)
      }.width('100%').height('100%').backgroundColor($r('app.color.canvas'))
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    } else {
      Column() {
        AppHeader({ title: '选择想听的文字', showHome: true,
          onBack: () => { this.reset(); this.narrate(this.entryGuide()); },
          onHome: () => { this.reset(); this.getUIContext().getRouter().back({ url: 'pages/Home' }); } })
          .padding({ left: 20, right: 20, top: 20, bottom: 12 })
        Scroll() {
        Column({ space: 12 }) {
        if (this.supportsOCR) {
          AppActionButton({ icon: $r('sys.symbol.camera'), label: '换张照片', available: !this.busy,
            onAction: () => this.choose() })
        }
        Stack({ alignContent: Alignment.TopStart }) {
          Image(this.photo).width('100%').height('100%').objectFit(ImageFit.Contain)
          ForEach(this.lines, (l: LineBox, i: number) => {
            Rect().width(l.w * this.view().scale).height(l.h * this.view().scale)
              .fill(this.chosen.includes(i) ? $r('app.color.selection_fill') : Color.Transparent)
              .stroke(this.chosen.includes(i) ? $r('app.color.primary') : $r('app.color.ocr_border'))
              .strokeWidth(this.chosen.includes(i) ? 3 : 1)
              .position({ x: this.view().x + l.x * this.view().scale, y: this.view().y + l.y * this.view().scale })
              .hitTestBehavior(HitTestMode.None)
          }, (l: LineBox, i: number) => String(this.revision) + ':' + i)
        }.id('noticePhoto').width('100%').height(340).clip(true).borderRadius(16)
        .backgroundColor($r('app.color.surface_card')).border({ width: 1, color: $r('app.color.hairline') })
        .onAreaChange((_, area) => { this.widthVp = Number(area.width); this.heightVp = Number(area.height); })
        .gesture(TapGesture().onAction(e => {
          if (e.fingerList.length) this.tap(e.fingerList[0].localX, e.fingerList[0].localY);
        }))
        Grid() {
          GridItem() { AppActionButton({ icon: $r('sys.symbol.list_bullet'), label: this.pickingRange ? '取消选段' : '读几行',
            available: !this.busy && !this.choosingPractice && this.lines.length > 0, onAction: () => this.range() }) }
          GridItem() { AppActionButton({ icon: $r('sys.symbol.speaker_wave_2'), label: this.silentSelection ? '听原文' : '重听',
            available: !this.busy && !this.pickingRange && !this.choosingPractice && this.chosen.length > 0,
            onAction: () => this.play() }) }
        }.columnsTemplate('1fr 1fr').columnsGap(10).width('100%')
        AppActionButton({ icon: $r('sys.symbol.stop_circle'), label: '停止',
          onAction: () => { this.voice.stop(); this.hint = '已停止'; } })
        if (this.canPractice && !this.busy && !this.pickingRange) {
          AppActionButton({ icon: $r('sys.symbol.checkmark_circle'),
            label: this.choosingPractice ? '取消认读' : '认读学过的词',
            onAction: () => {
            this.choosingPractice = !this.choosingPractice;
            this.narrate(this.choosingPractice ?
              '点一行，看看其中有没有自己认得的词。这次先不朗读。' : '点想听的那一行。');
          } })
        }
        if (!this.busy && !this.pickingRange && !this.choosingPractice && this.chosen.length > 0) {
          Column({ space: 8 }) {
            AppCardLabel({ icon: $r('sys.symbol.doc_text'), label: '选中的原文' })
            Text(this.chosen.map((i: number) => this.lines[i].text).join('')).id('selectedOriginal')
              .fontSize(20).fontColor($r('app.color.ink')).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.width('100%').padding(14).borderRadius(16).backgroundColor($r('app.color.surface_card'))
            .border({ width: 1, color: $r('app.color.hairline') })
          AppActionButton({ icon: $r('sys.symbol.arrow_right'), label: '听解释或学词', tone: ActionTone.Primary,
            onAction: () => {
            this.voice.stop();
            const source = this.chosen.map((i: number) => this.lines[i].text).join('');
            const priorCues = Array.from(this.cuedWords);
            lessons.forEach(w => { if (source.includes(w.text)) this.cuedWords.add(w.text); });
            this.getUIContext().getRouter().pushUrl({ url: 'pages/Lesson', params: {
              source: source, samplePhoto: this.samplePhoto, priorCues: priorCues
            } })
          } })
        }
        if (this.hint) {
          AppStatusCard({ icon: this.busy ? $r('sys.symbol.clock') : $r('sys.symbol.speaker_wave_2'), message: this.hint,
            tone: this.busy ? StatusTone.Warm : this.hint.includes('没认出') ? StatusTone.Warm :
              this.hint.includes('不能') || this.hint.includes('没能') ? StatusTone.Error : StatusTone.Info })
        }
        }.width('100%').constraintSize({ minHeight: '100%', maxWidth: 440 })
          .padding({ left: 20, right: 20, top: 4, bottom: 28 })
        }.width('100%').layoutWeight(1)
      }.width('100%').height('100%').backgroundColor($r('app.color.canvas'))
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    }
  }
}
