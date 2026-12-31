import { active, cardMinutes, displayValue, hasData, Sample, stamp } from './air';
import { Archive } from './history';
import { Cancellation, Sources } from './network';

// Explicit white list. No host, MQTT account, password, raw reply or setup draft leaves the app.
export class CardData {
  wide?: boolean;
  corner: number = 28;
  title: string = '';
  sampled: string = '';
  paused: boolean = false;
  offline: boolean = false;
  pm25: string = '—';
  pm10: string = '—';
  co2: string = '—';
  temperature: string = '—';
  humidity: string = '—';
  tvoc: string = '—';
}
export function cardForSize(data: CardData, wide: boolean | undefined): CardData {
  // Multiple forms can share a single reading, but their layouts must stay independent.
  const copy = Object.assign(new CardData(), data);
  if (wide !== undefined) copy.wide = wide;
  return copy;
}
export function cardData(name: string, sample: Sample, enabled: boolean, failed: boolean): CardData {
  const data = new CardData();
  data.title = name;
  data.paused = !enabled;
  data.offline = failed;
  if (sample.at && hasData(sample)) {
    data.sampled = stamp(sample.at);
    data.pm25 = displayValue(0, sample.values[0]);
    data.pm10 = displayValue(1, sample.values[1]);
    data.co2 = displayValue(2, sample.values[2]);
    data.temperature = displayValue(3, sample.values[3]);
    data.humidity = displayValue(4, sample.values[4]);
    data.tvoc = displayValue(5, sample.values[5]);
  }
  return data;
}
export async function readCard(db: Archive, failed: boolean = false): Promise<CardData> {
  const settings = await db.settings();
  const p = active(settings);
  if (!p) return new CardData();
  const sample = await db.latest(p.key);
  return cardData(p.name, sample, settings.enabled, failed);
}
// Called only on a scheduled Form Kit refresh. Never uses a password or attempts cloud discovery.
export async function scheduledCard(db: Archive, sources: Sources, token: Cancellation, now: number, worker: boolean = false): Promise<CardData> {
  const cfg = await db.settings();
  const p = active(cfg);
  const quick = cardMinutes(cfg);
  if (!cfg.enabled || (worker ? !cfg.backgroundMinutes : !quick && !cfg.widgetPoll) || !p?.endpoint || p.route === 'cloud') return readCard(db);
  const previous = await db.latest(p.key);
  const minAge = quick ? quick * 60000 - 5000 :
    (worker ? Math.max(120000, cfg.backgroundMinutes * 60000 - 60000) : 120000);
  if (previous.at && now >= previous.at && now - previous.at < minAge) return readCard(db);
  let failed = false;
  try {
    token.check();
    const sample = await sources.read(p, undefined, token);
    token.check();
    await db.record(cfg, sample);
  } catch (_) { failed = true; }
  token.check();
  const after = await db.settings();
  return readCard(db, failed && after.revision === cfg.revision);
}
