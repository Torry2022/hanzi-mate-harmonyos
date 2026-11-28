import { image } from '@kit.ImageKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { textRecognition } from '@kit.CoreVisionKit';
import { LineBox } from './Selection';

export async function decodePhoto(uri: string): Promise<image.PixelMap> {
  const file = await fs.open(uri, fs.OpenMode.READ_ONLY);
  try {
    const src = image.createImageSource(file.fd);
    try {
      const info = await src.getImageInfo();
      const ratio = Math.min(1, 2560 / Math.max(info.size.width, info.size.height));
      return await src.createPixelMap({
        desiredPixelFormat: image.PixelMapFormat.RGBA_8888,
        desiredSize: { width: Math.max(1, Math.round(info.size.width * ratio)),
          height: Math.max(1, Math.round(info.size.height * ratio)) }
      });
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
