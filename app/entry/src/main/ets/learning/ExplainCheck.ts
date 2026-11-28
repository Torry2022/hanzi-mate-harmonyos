// Return only the final user-facing answer. Never show an incomplete thinking stream.
export function finalText(raw: string): string {
  const end = raw.lastIndexOf('</think>');
  let s = (end >= 0 ? raw.slice(end + 8) : raw).trim();
  if (s.includes('<think>')) return '';
  s = s.replace(/^(改写|解释|回答)[：:]\s*/, '').trim();
  // The UI and voice engine consume plain text, not Markdown. Keep inner
  // quotation marks (e.g. the name on a sign); remove only whole-answer wrappers.
  while (s.length >= 2) {
    if (s.startsWith('“') && s.endsWith('”')) s = s.slice(1,-1).trim();
    else if (s.length >= 4 && s.startsWith('**') && s.endsWith('**')) s = s.slice(2,-2).trim();
    else break;
  }
  return s;
}
// For a notice that explicitly says "出示 X，不用带 Y", locate the two
// documents in the answer's clauses. An unordered list loses the instruction.
function keepsDocumentInstructions(source: string, out: string): boolean {
  const show = source.match(/出示([\u3400-\u9fff]{1,7}[证卡票券])(?=[，,。；;！？\s]|$)/);
  const omit = source.match(/(?:不用|无需|不必|不需要)(?:携带|带上|带)([\u3400-\u9fff]{1,7}[证卡票券])(?=[，,。；;！？\s]|$)/);
  if (!show || !omit || show[1] === omit[1]) return true;
  const clauses = out.split(/[，,。；;！？!?\n]/);
  const presented = clauses.filter(s => s.includes(show[1]));
  const optional = clauses.filter(s => s.includes(omit[1]));
  const exempt = /不用|不必|无需|不需要|用不着|可以不/;
  return presented.length === 1 && optional.length === 1 && presented[0] !== optional[0] &&
    !/不|无需|无须|免于|可以|自愿|可选/.test(presented[0].replace(show[1],'').replace(/就可以/g,'')) &&
    /给.{0,8}看|让.{0,8}看|亮出|亮一下/.test(presented[0]) &&
    exempt.test(optional[0]) && /带|拿|携/.test(optional[0]) && !/不是|并非|不能不|不可不|不得不/.test(optional[0]);
}
// Conservative rejection checks; passing is not proof that every statement is correct.
export function usableExplanation(source: string, out: string): boolean {
  if (!out || out.length > 240 || /<think>|<\||模型|作为助手|改写示例|这次可以参考|改写后的一两句/.test(out)) return false;
  const clean = (s: string): string => s.replace(/[，。“”「」！？：、；\s请]/g, '').replace(/我们|开始|了/g, '');
  if (clean(source) === clean(out)) return false;
  if (!keepsDocumentInstructions(source,out)) return false;
  if (!/为了|旨在|目的是|以便/.test(source) && /为了|旨在|目的是|以便/.test(out)) return false;
  const facts = /[东南西北]门|小区门口|门卫室|服务台|身份证|钥匙|雨伞|车辆|[一二三四五六七八九十两0-9]+[串把份张条辆]|[0-9]+/g;
  const a: string[] = source.match(facts) ?? [];
  const b: string[] = out.match(facts) ?? [];
  if (a.some(s => !b.includes(s)) || b.some(s => !a.includes(s))) return false;
  const originalGate = source.match(/[东南西北]门/g) ?? [];
  const newGate = out.match(/[东南西北]门/g) ?? [];
  if (originalGate.join() !== newGate.join()) return false;
  // A notice can assign different times to two activities. Comparing a set of
  // numbers alone accepts swapped times, or a change from 8点 to 8日.
  const times = /[0-9一二三四五六七八九十两]+[年月日号点时分]|[0-9]{1,2}[:：][0-9]{2}|(?:周|星期)[一二三四五六日天]/g;
  const timeKey = (s: string): string => (s.match(times) ?? []).join('|').replace(/星期/g, '周').replace(/周天/g, '周日').replace(/号/g, '日').replace(/时/g, '点').replace(/：/g, ':');
  if (timeKey(source) !== timeKey(out)) return false;
  // Keeping the same clock reading is not enough: "9点前" and "9点起"
  // tell the listener to arrive on opposite sides of it. Compare each time in order.
  const windows = (s: string): string[] => (s.match(/(?:不晚于|不早于|截至|截止到?|从)?(?:周[一二三四五六日天]|星期[一二三四五六日天])?(?:[0-9一二三四五六七八九十两]+点(?:半|[0-9一二三四五六七八九十两]+分)?|[0-9]{1,2}[:：][0-9]{2})(?:之[前后]|以[前后]|开始|为止|[前后起])?/g) ?? [])
    .map(v => /前$/.test(v) ? 'before' : /后$/.test(v) ? 'after' :
      /为止$|^(?:不晚于|截至|截止)/.test(v) ? 'until' : /起$|开始$|^(?:不早于|从)/.test(v) ? 'from' : 'at');
  // Consider bare clock readings too, so a new cutoff cannot silently replace
  // an ordinary appointment time. Do not strip a real restriction just to pass.
  if (windows(source).join('|') !== windows(out).join('|')) return false;
  // E.g. changing “9点起” to “9点开始” alone leaves the difficult notice untouched.
  const withoutClockEdit = (s: string): string => clean(s.replace(/(点|分)(?:起|开始)/g, '$1').replace(/星期/g, '周')).replace(/可以/g,'');
  if (/[点分](?:起|开始)/.test(source) && withoutClockEdit(source) === withoutClockEdit(out)) return false;
  if (source.includes('行人') && !/行人|走路的人|步行的人/.test(out)) return false;
  if (!source.includes('行人') && out.includes('行人')) return false;
  if (!/交给|交到|送到|转交/.test(source) && /交给|交到|送到|转交/.test(out)) return false;
  // A change from 请 to 应 is not an explanation of 绕行. Keep the explicit
  // dictionary fallback if the model leaves the difficult word unexplained.
  if (source.includes('认领') && out.includes('认领') && !/领回|领走|拿回|取回/.test(out)) return false;
  if (source.includes('绕行') && out.includes('绕行') && !/换.{0,2}条路|走别的路|改走|绕开/.test(out)) return false;
  if (source.includes('冷藏') && out.includes('冷藏') && !/冰箱/.test(out)) return false;
  if (/(仅限|不得|禁止|不能|开封后|截止|逾期|除外)/.test(source) &&
    !(source.match(/仅限|不得|禁止|不能|开封后|截止|逾期|除外/g) ?? []).every(s => out.includes(s))) return false;
  return true;
}
