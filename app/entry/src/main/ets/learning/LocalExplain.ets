import { common } from '@kit.AbilityKit';
import { taskpool, util } from '@kit.ArkTS';
import { fileIo as fs } from '@kit.CoreFileKit';
import nativeModel from 'libreader_model.so';
import { meaningsInNotice } from './Words';
import { finalText } from './FinalText';
import { hilog } from '@kit.PerformanceAnalysisKit';

interface Asset { name: string; chunks: number; size: number; hash: string }
@Concurrent
function infer(path: string, system: string, user: string, ticket: number): string {
  return nativeModel.explain(path, system, user, ticket);
}

let running: Promise<string> | undefined = undefined;
let activeTicket: number = -1;
export function cancelExplanation(): void { nativeModel.ticket(true); }
function checkTicket(ticket: number): void {
  if (ticket !== nativeModel.ticket(false)) throw new Error('explanation cancelled');
}
async function unpack(ctx: common.Context, ticket: number): Promise<string> {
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
        checkTicket(ticket);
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

async function generateNotice(path: string, text: string, ticket: number = nativeModel.ticket(false)): Promise<string> {
  const terms = meaningsInNotice(text);
  const glossary = terms.map(w => '“' + w.text + '”是“' + w.meaning + '”').join('；');
  const system = '你在帮助一位不识字或识字不多、能听懂日常普通话的中老年人听懂他选中的文字。选中一个词时，讲这个词是什么意思；选中一句或一段时，讲清整段在说什么。保留原文的对象、地点、时间、条件、例外、每个数字和单位，不要把原文的一种动作换成另一种动作，原文没说的不要猜。用一两句连贯的日常话解释，不要把几个词义分别念出来。回答简短，适合直接朗读。只给解释，不加标题、序号、Markdown 符号或任务说明。';
  const user = '原文：『' + text + '』' +
    (glossary ? '\n已核对的日常说法：' + glossary + '。把这些说法自然放进整段解释，不要照着词义逐条念。' : '') +
    '\n原文里的地点、时间、方向、对象、动作以及每个数字和单位都要说清，不能省略，也不能增加催促、评价或建议。' +
    '只回答要读给用户听的解释，不要先复述原文，不要用“这段话的意思是”开头。';
  try { return finalText(await taskpool.execute(infer, path, system, user, ticket) as string); }
  catch (e) {
    checkTicket(ticket);
    const message = (e as Error).message;
    const reason = message.includes('Generation timed out') ? 'timed out' :
      message.includes('Generation reached token limit') ? 'reached token limit' :
      message.includes('Generation incomplete') ? 'incomplete' : 'not available';
    hilog.warn(0x0000, 'HanziReader', 'Local generation: %{public}s', reason);
    throw new Error('local generation ' + reason);
  }
}

async function run(ctx: common.Context, text: string, ticket: number): Promise<string> {
  const path = await unpack(ctx, ticket);
  checkTicket(ticket);
  const result = await generateNotice(path, text, ticket);
  checkTicket(ticket);
  if (!result) throw new Error('no final answer');
  return result;
}
export async function explainLocal(ctx: common.Context, text: string): Promise<string> {
  if (!nativeModel.available() || !text.trim() || text.length > 600) throw new Error('not ready');
  const ticket = nativeModel.ticket(false);
  if (running) {
    if (activeTicket === ticket) throw new Error('previous request busy');
    try { await running; } catch { /* Allow a replacement once the cancelled worker has released its model. */ }
    checkTicket(ticket);
    if (activeTicket === ticket) throw new Error('previous request busy');
  }
  activeTicket = ticket;
  running = run(ctx,text,ticket);
  try { return await running; } finally { running = undefined; activeTicket = -1; }
}
