import { common } from '@kit.AbilityKit';
import { taskpool, util } from '@kit.ArkTS';
import { fileIo as fs } from '@kit.CoreFileKit';
import nativeModel from 'libreader_model.so';
import { meaningsInNotice } from './Words';
import { finalText, usableExplanation } from './ExplainCheck';
import { hilog } from '@kit.PerformanceAnalysisKit';

interface Asset { name: string; chunks: number; size: number; hash: string }
@Concurrent
function infer(path: string, source: string, glossary: string): string { return nativeModel.explain(path, source, glossary); }

let working: boolean = false;
async function unpack(ctx: common.Context): Promise<string> {
  const res = ctx.resourceManager;
  const assets: Asset[] = JSON.parse(util.TextDecoder.create('utf-8').decodeToString(
    await res.getRawFileContent('local-model/manifest.json'))) as Asset[];
  const folder = ctx.filesDir + '/model-' + assets.map(a => a.hash.slice(0,8)).join('');
  if (!fs.accessSync(folder)) fs.mkdirSync(folder);
  for (const a of assets) {
    const path = folder + '/' + a.name;
    if (fs.accessSync(path) && fs.statSync(path).size === a.size) continue;
    const out = fs.openSync(path + '.part', fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try {
      for (let i = 0; i < a.chunks; i++) {
        const bytes = await res.getRawFileContent('local-model/' + a.name + '.' + i);
        const written = await fs.write(out.fd, bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength));
        if (written !== bytes.byteLength) throw new Error('short model write');
      }
    } finally { fs.closeSync(out); }
    if (fs.statSync(path + '.part').size !== a.size) throw new Error('incomplete model asset');
    fs.renameSync(path + '.part', path);
  }
  return folder + '/config.json';
}

async function generateNotice(path: string, text: string): Promise<string> {
  const glossary = meaningsInNotice(text).map(w => w.text + '：' + w.meaning).join('');
  try { return finalText(await taskpool.execute(infer, path, text, glossary) as string); }
  catch (e) {
    const reason = (e as Error).message.includes('Generation incomplete') ? 'incomplete' : 'not available';
    hilog.warn(0x0000, 'HanziReader', 'Local generation: %{public}s', reason);
    throw new Error('local generation ' + reason);
  }
}

export async function explainLocal(ctx: common.Context, text: string): Promise<string> {
  if (working) throw new Error('previous request busy');
  if (!nativeModel.available() || !text.trim() || text.length > 600) throw new Error('not ready');
  working = true;
  try {
    const path = await unpack(ctx);
    const result = await generateNotice(path, text);
    if (!usableExplanation(text, result)) {
      hilog.info(0x0000, 'HanziReader', 'Local explanation rejected, answer length=%{public}d', result.length);
      throw new Error('unsupported or echoed explanation');
    }
    return result;
  } finally { working = false; }
}
