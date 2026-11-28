import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { Word } from './Words';

export function readBook(ctx: common.UIAbilityContext): Word[] {
  const db = preferences.getPreferencesSync(ctx, { name: 'wordbook' });
  return JSON.parse(String(db.getSync('entries', '[]'))) as Word[];
}

export async function writeBook(ctx: common.UIAbilityContext, rows: Word[]): Promise<void> {
  const db = preferences.getPreferencesSync(ctx, { name: 'wordbook' });
  db.putSync('entries', JSON.stringify(rows));
  await db.flush();
}
