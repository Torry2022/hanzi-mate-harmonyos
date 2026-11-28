import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { image } from '@kit.ImageKit';
import { fit, hit, span, LineBox, ViewBox } from '../reading/Selection';
import { decodePhoto, readLines } from '../reading/PhotoText';
import { Voice } from '../reading/Voice';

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
  private revision: number = 0;
  private voice: Voice = new Voice();
  private visible: boolean = true;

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
    old?.release();
    this.lines = [];
    this.chosen = [];
    this.busy = false;
    this.pickingRange = false;
    this.start = -1;
    this.hint = '';
  }
  onPageHide(): void { this.visible = false; this.voice.stop(); }
  onPageShow(): void { this.visible = true; }
  aboutToDisappear(): void { this.reset(); this.voice.close(); }
  onBackPress(): boolean {
    if (!this.photo && !this.busy) return false;
    this.reset();
    return true;
  }

  private async choose(): Promise<void> {
    this.voice.stop();
    const turn = ++this.revision;
    this.busy = true;
    this.hint = '';
    let map: image.PixelMap | undefined = undefined;
    try {
      const pick = await new photoAccessHelper.PhotoViewPicker().select({
        MIMEType: photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE, maxSelectNumber: 1
      });
      if (turn !== this.revision || !pick.photoUris.length) return;
      this.hint = '正在识别照片里的文字';
      map = await decodePhoto(pick.photoUris[0]);
      if (turn !== this.revision) return;
      const info = await map.getImageInfo();
      const found = await readLines(map);
      if (turn !== this.revision) return;
      const previous = this.photo;
      this.photo = map;
      map = undefined;
      previous?.release();
      this.iw = info.size.width;
      this.ih = info.size.height;
      this.lines = found;
      this.chosen = [];
      this.start = -1;
      this.pickingRange = false;
      this.narrate(found.length ? '点照片里想听的那行字。想听一段，点下面的“读几行”。' :
        '这张照片里没认出字，可以换张照片。');
    } catch {
      if (turn === this.revision) this.narrate('这次没能读到照片，可以重新选图。');
    } finally {
      map?.release();
      if (turn === this.revision) this.busy = false;
    }
  }
  private play(): void {
    if (!this.chosen.length) return;
    const text = this.chosen.map((i: number) => this.lines[i].text).join('');
    this.hint = text;
    this.voice.say(text, ok => {
      this.hint = ok ? text : '朗读暂不可用，可以重试。';
    });
  }
  private tap(x: number, y: number): void {
    if (this.busy) return;
    const i = hit(this.lines, this.view(), x, y);
    if (i < 0) { this.narrate('这里没有认出的文字，请点带边框的字。'); return; }
    if (!this.pickingRange) { this.chosen = [i]; this.play(); return; }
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
    Column({ space: 12 }) {
      if (!this.photo) {
        Text('识伴').fontSize(30)
        Button('从图库读文字').enabled(!this.busy).onClick(() => this.choose())
      } else {
        Row({ space: 12 }) {
          Button('返回首页').onClick(() => this.reset())
          Button('换张照片').enabled(!this.busy).onClick(() => this.choose())
        }
        Stack({ alignContent: Alignment.TopStart }) {
          Image(this.photo).width('100%').height('100%').objectFit(ImageFit.Contain)
          ForEach(this.lines, (l: LineBox, i: number) => {
            Rect().width(l.w * this.view().scale).height(l.h * this.view().scale)
              .fill(this.chosen.includes(i) ? '#5545B997' : '#00000000')
              .stroke(this.chosen.includes(i) ? '#005942' : '#8C626262')
              .strokeWidth(this.chosen.includes(i) ? 3 : 1)
              .position({ x: this.view().x + l.x * this.view().scale, y: this.view().y + l.y * this.view().scale })
              .hitTestBehavior(HitTestMode.None)
          }, (l: LineBox, i: number) => String(this.revision) + ':' + i)
        }.width('100%').layoutWeight(1).clip(true)
        .onAreaChange((_, area) => { this.widthVp = Number(area.width); this.heightVp = Number(area.height); })
        .gesture(TapGesture().onAction(e => {
          if (e.fingerList.length) this.tap(e.fingerList[0].localX, e.fingerList[0].localY);
        }))
        Row({ space: 8 }) {
          Button(this.pickingRange ? '取消选段' : '读几行').enabled(!this.busy && this.lines.length > 0)
            .onClick(() => this.range())
          Button('重听').enabled(!this.busy && !this.pickingRange && this.chosen.length > 0).onClick(() => this.play())
          Button('停止').onClick(() => { this.voice.stop(); this.hint = '已停止'; })
        }
      }
      Text(this.hint).fontSize(18).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
    }.width('100%').height('100%').padding(16).justifyContent(FlexAlign.Center)
  }
}
