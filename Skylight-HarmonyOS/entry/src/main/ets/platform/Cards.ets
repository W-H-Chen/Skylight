import { cardMinutes, Settings } from '../core/air';
import { screenCornerVp } from './Corners';
import { cardRadius } from '../core/presentation';
import { formBindingData, formInfo, formProvider } from '@kit.FormKit';
import { CardData, cardForSize, readCard } from '../core/card';
import { CardNotifier } from '../core/controller';
import { Archive } from '../core/history';

// A next-refresh request is one-shot. Register on settings changes and card callbacks
// only. Registering on every foreground sample would keep postponing the callback.
export async function planCard(id: string, settings: Settings): Promise<boolean> {
  const minutes = cardMinutes(settings);
  if (!minutes) return false;
  try {
    await formProvider.setFormNextRefreshTime(id, minutes);
    return true;
  } catch (_) { return false; }
}

export async function planPublishedCards(settings: Settings): Promise<boolean> {
  if (!cardMinutes(settings)) return false;
  try {
    const forms = await formProvider.getPublishedRunningFormInfos();
    for (const form of forms) {
      if (form.formName === 'AirSnapshot' && await planCard(form.formId, settings)) return true;
    }
  } catch (_) {}
  return false;
}

export async function pushCard(id: string, data: CardData, wide?: boolean, lock: boolean = false): Promise<void> {
  let size = wide;
  if (size === undefined) {
    try {
      const form = await formProvider.getPublishedRunningFormInfoById(id);
      lock = form.formName !== 'AirSnapshot';
      size = form.dimension === formInfo.FormDimension.Dimension_2_4;
    } catch (_) { lock = true; }
  }
  try {
    const payload = cardForSize(data, size);
    if (!lock) payload.corner = cardRadius(screenCornerVp(), 600);
    if (lock) {
      payload.title = '';
      payload.pm10 = '—';
      payload.tvoc = '—';
      payload.humidity = '—';
      payload.temperature = '—';
    }
    await formProvider.updateForm(id, formBindingData.createFormBindingData(payload));
  } catch (_) { throw new Error('Card update failed'); }
}

export async function publishCards(data: CardData): Promise<void> {
  try {
    const forms = await formProvider.getPublishedRunningFormInfos();
    for (const form of forms) {
      if (form.formName !== 'AirSnapshot' && form.formName !== 'AirLock') continue;
      const wide = form.dimension === formInfo.FormDimension.Dimension_2_4;
      await pushCard(form.formId, data, wide, form.formName === 'AirLock').catch(() => {});
    }
  } catch (_) { console.warn('Could not enumerate air cards.'); }
}

export class Cards implements CardNotifier {
  private db: Archive;
  private dirty: boolean = false;
  private sending: boolean = false;

  constructor(db: Archive) { this.db = db; }

  update(): void {
    this.dirty = true;
    if (!this.sending) this.flush().catch(() => {});
  }
  private async flush(): Promise<void> {
    this.sending = true;
    try {
      while (this.dirty) {
        this.dirty = false;
        await publishCards(await readCard(this.db));
      }
    } catch (_) {
      console.warn('Could not refresh air cards.');
    } finally { this.sending = false; }
  }
}
