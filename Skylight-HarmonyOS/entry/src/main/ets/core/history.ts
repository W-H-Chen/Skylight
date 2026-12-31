import { active, AirError, ALL_TIME, BUCKET, copySettings, DAY, loadSample, loadSettings, METRICS, Sample,
  sameDevice, Settings, STEPS, WINDOWS } from './air';

export type Cell = string | number;
export class Statement {
  sql: string;
  params: Cell[];
  constructor(sql: string, params: Cell[] = []) { this.sql = sql; this.params = params; }
}
export interface Database {
  query(statement: Statement): Promise<Cell[][]>;
  batch(statements: Statement[]): Promise<void>;
}
export class Point {
  first: number;
  last: number;
  value: number;
  min: number;
  max: number;
  count: number;
  constructor(first: number, last: number, mean: number, low: number, high: number, count: number) {
    this.first = first; this.last = last; this.value = mean; this.min = low; this.max = high; this.count = count;
  }
}
export class Trend {
  points: Point[] = [];
  start: number = 0;
  end: number = 0;
  min: number = 0;
  max: number = 0;
  avg: number = 0;
  count: number = 0;
  step: number = BUCKET;
  constructor(points: Point[] = [], now: number = Date.now(), windowIndex: number = 0) {
    this.points = points;
    this.start = now - WINDOWS[windowIndex];
    this.end = now;
    this.step = STEPS[windowIndex];
    if (!points.length) return;
    if (windowIndex === ALL_TIME) {
      const first = points[0].first;
      const last = points[points.length - 1].last;
      const margin = last === first ? 1800000 : Math.max(1000, (last - first) * 0.03);
      this.start = first - margin;
      this.end = last + margin;
    }
    this.min = points[0].min;
    this.max = points[0].max;
    let sum = 0;
    for (const p of points) {
      this.min = Math.min(this.min, p.min);
      this.max = Math.max(this.max, p.max);
      this.count += p.count;
      sum += p.value * p.count;
    }
    this.avg = sum / this.count;
  }
}
export function pointAt(trend: Trend, ratio: number): number {
  const time = trend.start + Math.max(0, Math.min(1, ratio)) * (trend.end - trend.start);
  let closest = -1, dist = Infinity;
  trend.points.forEach((point, i) => {
    const delta = Math.abs(time - (point.first + point.last) / 2);
    if (delta < dist) { closest = i; dist = delta; }
  });
  return closest;
}
export function connected(prev: Point, next: Point, step: number = BUCKET): boolean {
  // At each resolution avoid bridging missing buckets. Allow a little network and timer jitter.
  const delta = next.first - prev.last;
  return delta >= 0 && delta <= step + 30000;
}

const schema = [
  new Statement('CREATE TABLE IF NOT EXISTS prefs (id INTEGER PRIMARY KEY, version INTEGER NOT NULL, state TEXT NOT NULL)'),
  new Statement("INSERT OR IGNORE INTO prefs(id,version,state) VALUES(1,0,'')"),
  new Statement('CREATE TABLE IF NOT EXISTS recent (device TEXT PRIMARY KEY, at_ms INTEGER NOT NULL, data TEXT NOT NULL)'),
  new Statement('CREATE TABLE IF NOT EXISTS history (device TEXT NOT NULL, metric INTEGER NOT NULL, slot INTEGER NOT NULL, ' +
    'total REAL NOT NULL, n INTEGER NOT NULL, low REAL NOT NULL, high REAL NOT NULL, first_ms INTEGER NOT NULL, ' +
    'last_ms INTEGER NOT NULL, PRIMARY KEY(device,metric,slot))'),
  new Statement('CREATE INDEX IF NOT EXISTS history_age ON history(slot)'),
  new Statement('CREATE TABLE IF NOT EXISTS halfdays (device TEXT NOT NULL, metric INTEGER NOT NULL, slot INTEGER NOT NULL, ' +
    'total REAL NOT NULL, n INTEGER NOT NULL, low REAL NOT NULL, high REAL NOT NULL, first_ms INTEGER NOT NULL, ' +
    'last_ms INTEGER NOT NULL, PRIMARY KEY(device,metric,slot))')
];
const guard = 'EXISTS(SELECT 1 FROM prefs WHERE id=1 AND version=?)';

export class Archive {
  private db: Database;
  private lastCleanup: number = 0;
  constructor(db: Database) { this.db = db; }

  async open(): Promise<void> { await this.db.batch(schema); }
  async settings(): Promise<Settings> {
    const rows = await this.db.query(new Statement('SELECT state FROM prefs WHERE id=1'));
    return loadSettings(String(rows[0][0]));
  }
  // Only the foreground controller writes preferences. A card may store a reading but cannot
  // change the selected device or resurrect a removed device after a delayed network reply.
  async save(next: Settings, removeKey: string = ''): Promise<Settings> {
    const value = copySettings(next);
    value.revision++;
    const steps: Statement[] = [];
    if (removeKey && !value.profiles.some(p => p.key === removeKey)) {
      // Check the version we read, before advancing it, in the same transaction. The next
      // version might already belong to a winning writer in a different ability.
      steps.push(new Statement('DELETE FROM recent WHERE device=? AND ' + guard, [removeKey, next.revision]));
      steps.push(new Statement('DELETE FROM halfdays WHERE device=? AND ' + guard, [removeKey, next.revision]));
      steps.push(new Statement('DELETE FROM history WHERE device=? AND ' + guard, [removeKey, next.revision]));
    }
    steps.push(new Statement('UPDATE prefs SET state=?, version=? WHERE id=1 AND version=?',
      [JSON.stringify(value), value.revision, next.revision]));
    await this.db.batch(steps);
    const confirmed = await this.settings();
    if (JSON.stringify(confirmed) !== JSON.stringify(value)) throw new AirError('storage');
    return confirmed;
  }
  async latest(key: string): Promise<Sample> {
    if (!key) return new Sample();
    const rows = await this.db.query(new Statement('SELECT data FROM recent WHERE device=?', [key]));
    return rows.length ? loadSample(String(rows[0][0])) : new Sample();
  }
  async record(config: Settings, sample: Sample): Promise<void> {
    const device = active(config);
    if (!config.enabled || !device || !sameDevice(device, sample) || sample.at <= 0) throw new AirError('changed');
    const key = device.key;
    const slot = Math.floor(sample.at / BUCKET) * BUCKET;
    const data = loadSample(JSON.stringify(sample));
    const statements: Statement[] = [];
    // Atomically update all available channels and the snapshot. The same or a late timestamp
    // is ignored even if a widget and the foreground process finish in reverse order.
    const newer = ' AND NOT EXISTS(SELECT 1 FROM recent WHERE device=? AND at_ms>=?)';
    data.values.forEach((v, i) => {
      if (v === null) return;
      statements.push(new Statement(
        'INSERT INTO history(device,metric,slot,total,n,low,high,first_ms,last_ms) ' +
        'SELECT ?,?,?,?,1,?,?,?,? WHERE ' + guard + newer + ' ' +
        'ON CONFLICT(device,metric,slot) DO UPDATE SET total=total+excluded.total,n=n+1,' +
        'low=MIN(low,excluded.low),high=MAX(high,excluded.high),last_ms=excluded.last_ms',
        [key, i, slot, v, v, v, sample.at, sample.at, config.revision, key, sample.at]));
    });
    statements.push(new Statement('INSERT OR REPLACE INTO recent(device,at_ms,data) SELECT ?,?,? WHERE ' +
      guard + newer, [key, sample.at, JSON.stringify(data), config.revision, key, sample.at]));
    const cleanup = sample.at - this.lastCleanup >= DAY;
    if (cleanup) {
      // Transfer only complete half-days. Rollup and deletion share a guarded transaction so a
      // concurrent widget cannot observe missing data or duplicate an already archived bucket.
      const block = DAY / 2;
      const cutoff = Math.floor((slot - 31 * DAY) / block) * block;
      statements.push(new Statement(
        'INSERT INTO halfdays(device,metric,slot,total,n,low,high,first_ms,last_ms) ' +
        'SELECT device,metric,CAST(slot/? AS INTEGER)*?,SUM(total),SUM(n),MIN(low),MAX(high),MIN(first_ms),MAX(last_ms) ' +
        'FROM history WHERE slot < ? AND ' + guard + ' GROUP BY device,metric,3 ' +
        'ON CONFLICT(device,metric,slot) DO UPDATE SET total=total+excluded.total,n=n+excluded.n,' +
        'low=MIN(low,excluded.low),high=MAX(high,excluded.high),first_ms=MIN(first_ms,excluded.first_ms),' +
        'last_ms=MAX(last_ms,excluded.last_ms)', [block, block, cutoff, config.revision]));
      statements.push(new Statement('DELETE FROM history WHERE slot < ? AND ' + guard, [cutoff, config.revision]));
    }
    await this.db.batch(statements);
    if (cleanup) this.lastCleanup = sample.at;
  }
  async trend(key: string, metric: number, windowIndex: number, now: number): Promise<Trend> {
    if (!key || !METRICS[metric] || !STEPS[windowIndex]) return new Trend();
    let step = STEPS[windowIndex];
    const all = windowIndex === ALL_TIME;
    const from = all ? 0 : now - WINDOWS[windowIndex];
    const filter = ' WHERE device=? AND metric=? AND slot>=? AND last_ms<=?';
    let source = 'SELECT * FROM history' + filter;
    const args: Cell[] = [key, metric, from, now];
    if (windowIndex >= 3) {
      source += ' UNION ALL SELECT * FROM halfdays' + filter;
      args.push(key, metric, from, now);
    }
    if (all) {
      const bounds = await this.db.query(new Statement(
        'SELECT COALESCE(MAX(last_ms)-MIN(first_ms),0) FROM (' + source + ')', args));
      const span = Number(bounds[0][0]);
      const resolution = span > 31 * DAY ? DAY / 2 : BUCKET;
      step = Math.max(1, Math.ceil(span / (600 * resolution))) * resolution;
    }
    // Compute the weighted mean in SQLite. The adaptive step bounds the all-time result without
    // truncating recent history. Preserve first/last time and extrema through both aggregation levels.
    const rows = await this.db.query(new Statement(
      'SELECT MIN(first_ms),MAX(last_ms),1.0*SUM(total)/SUM(n),MIN(low),MAX(high),SUM(n) ' +
      'FROM (' + source + ') GROUP BY CAST(slot / ? AS INTEGER) ORDER BY MIN(first_ms)', args.concat([step])));
    const points = rows.map(row => new Point(Number(row[0]), Number(row[1]), Number(row[2]),
      Number(row[3]), Number(row[4]), Number(row[5])));
    const trend = new Trend(points, now, windowIndex);
    trend.step = step;
    return trend;
  }
}
