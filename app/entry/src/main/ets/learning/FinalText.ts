// Keep the model's final answer as written; thinking output is not an answer.
export function finalText(raw: string): string {
  const end = raw.lastIndexOf('</think>');
  const answer = (end >= 0 ? raw.slice(end + 8) : raw).trim();
  return answer.includes('<think>') ? '' : answer;
}
