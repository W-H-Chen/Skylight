import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { Archive, Cell, Database, Statement } from '../core/history';

class LocalDb implements Database {
  private store: relationalStore.RdbStore;
  constructor(store: relationalStore.RdbStore) { this.store = store; }

  async query(statement: Statement): Promise<Cell[][]> {
    try {
      const result = await this.store.querySql(statement.sql, statement.params);
      const rows: Cell[][] = [];
      try {
        while (result.goToNextRow()) {
          const row: Cell[] = [];
          for (let i = 0; i < result.columnCount; i++) {
            const value = result.getValue(i);
            if (typeof value === 'string' || typeof value === 'number') row.push(value);
            else throw new Error('Invalid database value');
          }
          rows.push(row);
        }
      } finally { result.close(); }
      return rows;
    } catch (_) { throw new Error('Air database query failed'); }
  }

  async batch(statements: Statement[]): Promise<void> {
    try {
      const tx = await this.store.createTransaction();
      try {
        for (const command of statements) {
          await tx.execute(command.sql, command.params);
        }
        await tx.commit();
      } catch (_) {
        await tx.rollback().catch(() => {});
        throw new Error('Air transaction failed');
      }
    } catch (_) { throw new Error('Air database operation failed'); }
  }
}

let shared: Promise<Archive> | undefined = undefined;
async function open(context: common.Context): Promise<Archive> {
  const config: relationalStore.StoreConfig = {
    name: 'skylight_air.db',
    securityLevel: relationalStore.SecurityLevel.S2,
    encrypt: true
  };
  try {
    const store = await relationalStore.getRdbStore(context, config);
    const archive = new Archive(new LocalDb(store));
    await archive.open();
    return archive;
  } catch (_) { throw new Error('Air database unavailable'); }
}

// Serialize initial DDL when Ability and FormExtension are started in the same process.
export async function archiveFor(context: common.Context): Promise<Archive> {
  if (shared === undefined) shared = open(context);
  try { return await shared; }
  catch (e) {
    shared = undefined;
    throw new Error("Air database operation failed");
  }
}
