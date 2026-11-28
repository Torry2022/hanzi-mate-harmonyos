import { abilityDelegatorRegistry } from '@kit.TestKit';
import { image } from '@kit.ImageKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { decodePhoto } from '../../../main/ets/reading/PhotoText';
import { fit, hit, LineBox } from '../../../main/ets/reading/Selection';

// Encode four asymmetric landmarks into an actual JPEG, independent of the
// production transform. Read only this test's generated file, never the gallery.
async function cornersJpeg(w: number, h: number): Promise<ArrayBuffer> {
  const colors = new Uint32Array(w * h);
  for (let y = 0; y < h; y++) {
    colors.fill(y < h/2 ? 0xff0000ff : 0xffff0000, y*w, y*w + w/2);
    colors.fill(y < h/2 ? 0xff00ff00 : 0xffffffff, y*w + w/2, (y+1)*w);
  }
  const map = await image.createPixelMap(colors.buffer,
    { size: { width: w, height: h }, srcPixelFormat: image.PixelMapFormat.RGBA_8888 });
  try {
    const packer = image.createImagePacker();
    try { return await packer.packing(map, { format: 'image/jpeg', quality: 95 }); }
    finally { await packer.release(); }
  } finally { await map.release(); }
}

function quadrant(bytes: Uint8Array, pos: number): string {
  const r = bytes[pos], g = bytes[pos+1], b = bytes[pos+2];
  if (Math.min(r, g, b) > 190) return 'W';
  if (r > 190 && Math.max(g,b) < 60) return 'R';
  if (g > 190 && Math.max(r,b) < 60) return 'G';
  if (b > 190 && Math.max(r,g) < 60) return 'B';
  return '?';
}
async function sample(path: string, jpeg: ArrayBuffer, tag: number): Promise<string> {
  const f = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
  try {
    if (fs.writeSync(f.fd, jpeg) !== jpeg.byteLength) throw new Error('fixture write');
    if (tag) {
      const source = image.createImageSource(f.fd);
      try { await source.modifyImageProperty(image.PropertyKey.ORIENTATION, String(tag)); }
      finally { await source.release(); }
    }
  } finally { fs.closeSync(f); }
  const map = await decodePhoto(path);
  try {
    const size = (await map.getImageInfo()).size;
    const data = new Uint8Array(size.width * size.height * 4);
    await map.readPixelsToBuffer(data.buffer);
    let order = '';
    const boxes: LineBox[] = []; // Calibration regions, not OCR results.
    for (const fy of [0.25,0.75]) {
      for (const fx of [0.25,0.75]) {
        const label = quadrant(data, 4 * (Math.floor(fy*size.height) * size.width + Math.floor(fx*size.width)));
        order += label;
        boxes.push({ text: label, x: (fx-0.25)*size.width, y: (fy-0.25)*size.height, w: size.width/2, h: size.height/2 });
      }
    }
    const view = fit(size.width, size.height, 320, 480);
    const points: number[][] = tag < 5 ? [[80,192],[240,288],[80,80]] : [[88,120],[232,360],[8,120]];
    const taps = points.map(p => boxes[hit(boxes, view, p[0], p[1])]?.text ?? '-').join('');
    return size.width + 'x' + size.height + ' ' + order + ' taps=' + taps;
  } finally { await map.release(); }
}
export async function checkOrientation(): Promise<void> {
  const d = abilityDelegatorRegistry.getAbilityDelegator();
  const dir = fs.mkdtempSync(d.getAppContext().cacheDir + '/orientation-XXXXXX');
  const path = dir + '/corners.jpg';
  let pass = 0;
  try {
    const small = await cornersJpeg(160,96);
    const order = ['RGBW','RGBW','GRWB','WBGR','BWRG','RBGW','BRWG','WGBR','GWRB'];
    for (let tag = 0; tag <= 8; tag++) {
      const got = await sample(path, small, tag);
      const expected = (tag < 5 ? '160x96 ' : '96x160 ') + order[tag] + ' taps=' + order[tag][0] + order[tag][3] + '-';
      if (got === expected) pass++;
      await d.print('EXIF ' + tag + ' expected=' + expected + ' got=' + got + '\n');
    }
    const large = await sample(path, await cornersJpeg(3072,1536), 6);
    if (large === '1280x2560 BRWG taps=BG-') pass++;
    await d.print('EXIF scaled expected=1280x2560 BRWG taps=BG- got=' + large + '\n');
  } finally {
    if (fs.accessSync(path)) fs.unlinkSync(path);
    fs.rmdirSync(dir);
  }
  await d.finishTest('PHOTO_ORIENTATION ' + pass + '/10', pass === 10 ? 0 : 1);
}
