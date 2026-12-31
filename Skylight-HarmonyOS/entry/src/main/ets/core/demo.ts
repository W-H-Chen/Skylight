import { Sample, STEPS, WINDOWS } from './air';
import { Point, Trend } from './history';

// Opt-in UI tour only. Never routed through Sources, Archive or the service card.
export function example(now: number, elevated: boolean = false): Sample {
  const sample = new Sample();
  sample.name = 'Skylight · 空气';
  sample.at = now;
  sample.values = elevated ? [12, 18, 1682, 23.6, 52.8, 406] : [12, 18, 682, 23.6, 52.8, 146];
  return sample;
}
export function exampleTrend(metric: number, period: number, now: number, elevated: boolean = false): Trend {
  const step = STEPS[period];
  const count = WINDOWS[period] / step;
  const samples: Point[] = [];
  const value = example(now).values[metric] ?? 0;
  const increase = (example(now, elevated).values[metric] ?? value) - value;
  const amplitude = [6, 8, 246, 1.9, 6.2, 82][metric];
  const phase = metric * 0.89 + period * 0.37;
  let seed = 1337 + metric + period;
  const wave = (v: number): number => Math.sin(v * 12 + phase) * 0.44 +
    Math.sin(v * 25 + phase) * 0.18 + Math.sin(v * 63) * 0.07 +
    0.97 * Math.exp(-Math.pow((v - 0.56) / 0.09, 2));
  for (let i = 0; i < count; i++) {
    const t = now - (count - 1 - i) * step, r = i / (count - 1);
    seed = seed * 16807 % 2147483647;
    const y = value + amplitude * (wave(r) - wave(1) + (seed / 2147483647 - 0.5) * 0.14 * (1 - r)) +
      increase * Math.exp(-Math.pow((now - t) / 14400000, 2));
    samples.push(new Point(t - step + 30000, t, y, y - amplitude * 0.04, y + amplitude * 0.04, step / 30000));
  }
  return new Trend(samples, now, period);
}
