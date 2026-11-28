export interface LineBox {
  text: string
  x: number
  y: number
  w: number
  h: number
}

export interface ViewBox {
  x: number
  y: number
  scale: number
}

// ImageFit.Contain centres the decoded PixelMap in the available vp rectangle.
export function fit(iw: number, ih: number, vw: number, vh: number): ViewBox {
  const scale = iw > 0 && ih > 0 ? Math.min(vw / iw, vh / ih) : 0;
  return { x: (vw - iw * scale) / 2, y: (vh - ih * scale) / 2, scale: scale };
}

export function hit(lines: LineBox[], view: ViewBox, x: number, y: number): number {
  if (view.scale <= 0) return -1;
  const px = (x - view.x) / view.scale;
  const py = (y - view.y) / view.scale;
  let match = -1;
  for (let i = 0; i < lines.length; i++) {
    const l = lines[i];
    if (px < l.x || px > l.x + l.w || py < l.y || py > l.y + l.h) continue;
    if (match >= 0) return -1; // Shared pixels do not tell us which line was meant.
    match = i;
  }
  return match;
}

function aligned(a: LineBox, b: LineBox): boolean {
  const shared = Math.min(a.x + a.w, b.x + b.w) - Math.max(a.x, b.x);
  return shared >= Math.min(a.w, b.w) / 2;
}

// A conservative single-column rule, not paragraph detection. Ambiguous rows
// (including a partly overlapping side column) must be reselected, not merged.
export function span(lines: LineBox[], first: number, last: number): number[] {
  if (!lines[first] || !lines[last]) return [];
  if (first === last) return [first];
  const a = lines[first], b = lines[last];
  if (!aligned(a, b)) return [];
  const midA = a.y + a.h / 2, midB = b.y + b.h / 2;
  const left = Math.min(a.x, b.x), right = Math.max(a.x + a.w, b.x + b.w);
  const ids: number[] = [];
  for (let i = 0; i < lines.length; i++) {
    const l = lines[i], mid = l.y + l.h / 2;
    if (mid < Math.min(midA, midB) || mid > Math.max(midA, midB) ||
      l.x >= right || l.x + l.w <= left) continue;
    if (!aligned(l, a) && !aligned(l, b)) return [];
    ids.push(i);
  }
  ids.sort((i: number, j: number) => lines[i].y - lines[j].y);
  for (let k = 1; k < ids.length; k++) {
    const prev = lines[ids[k - 1]], next = lines[ids[k]];
    if (next.y + next.h / 2 <= prev.y + prev.h) return [];
  }
  return ids;
}
