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

export async function readLines(map: image.PixelMap): Promise<LineBox[]> {
  if (!canIUse('SystemCapability.AI.OCR.TextRecognition')) throw new Error('OCR service unavailable');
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
