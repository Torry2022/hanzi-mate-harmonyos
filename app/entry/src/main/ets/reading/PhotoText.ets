import { image } from '@kit.ImageKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { textRecognition } from '@kit.CoreVisionKit';
import { LineBox } from './Selection';

// JPEG pixels can be stored sideways or mirrored. The decoder returns the
// stored raster; orient it once, before either OCR or the photo view sees it.
async function jpegOrientation(src: image.ImageSource): Promise<number> {
  try {
    const value = (await src.getImageProperty(image.PropertyKey.ORIENTATION)).trim().toLowerCase();
    if (/^[1-8]$/.test(value)) return Number(value);
    const tags = ['top-left','top-right','bottom-right','bottom-left','left-top','right-top','right-bottom','left-bottom'];
    return Math.max(1, tags.indexOf(value) + 1);
  } catch { return 1; } // An ordinary JPEG need not have any Exif metadata.
}

export async function decodePhoto(uri: string): Promise<image.PixelMap> {
  const file = await fs.open(uri, fs.OpenMode.READ_ONLY);
  try {
    const src = image.createImageSource(file.fd);
    try {
      const info = await src.getImageInfo();
      const ratio = Math.min(1, 2560 / Math.max(info.size.width, info.size.height));
      const orientation = info.mimeType === 'image/jpeg' ? await jpegOrientation(src) : 1;
      const map = await src.createPixelMap({
        editable: orientation !== 1,
        desiredPixelFormat: image.PixelMapFormat.RGBA_8888,
        desiredSize: { width: Math.max(1, Math.round(info.size.width * ratio)),
          height: Math.max(1, Math.round(info.size.height * ratio)) }
      });
      try {
        if (orientation === 2 || orientation === 5 || orientation === 7) await map.flip(true, false);
        if (orientation === 4) await map.flip(false, true);
        if (orientation === 3) await map.rotate(180);
        if (orientation === 6 || orientation === 7) await map.rotate(90);
        if (orientation === 5 || orientation === 8) await map.rotate(270);
        return map;
      } catch (e) { await map.release(); throw e as Error; }
    } finally { await src.release(); }
  } finally { await fs.close(file); }
}

async function recognize(map: image.PixelMap): Promise<LineBox[]> {
  const result = await textRecognition.recognizeText({ pixelMap: map });
  const lines: LineBox[] = [];
  for (const block of result.blocks) {
    for (const line of block.lines) {
      if (!line.value.trim() || line.cornerPoints.length < 2) continue;
      const xs = line.cornerPoints.map(p => p.x), ys = line.cornerPoints.map(p => p.y);
      const x = Math.min(...xs), y = Math.min(...ys);
      const w = Math.max(...xs) - x, h = Math.max(...ys) - y;
      if (w > 0 && h > 0) lines.push({ text: line.value, x: x, y: y, w: w, h: h });
    }
  }
  return lines;
}

// A second reader page can open while an abandoned photo is still being processed.
// Keep init, recognition and release together; never share a previous photo's result.
let recognizing: boolean = false;
export async function readLines(map: image.PixelMap): Promise<LineBox[]> {
  if (!canIUse('SystemCapability.AI.OCR.TextRecognition')) throw new Error('OCR service unavailable');
  if (recognizing) throw new Error('OCR service busy');
  recognizing = true;
  try {
    if (!await textRecognition.init()) throw new Error('OCR initialization failed');
    try { return await recognize(map); }
    finally { await textRecognition.release(); }
  } finally { recognizing = false; }
}
