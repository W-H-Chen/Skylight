import { Want } from '@kit.AbilityKit';
import { FormExtensionAbility, formInfo, formBindingData } from '@kit.FormKit';
import { CardData, readCard, scheduledCard } from '../core/card';
import { Cancellation, Sources } from '../core/network';
import { archiveFor } from '../platform/Database';
import { Network } from '../platform/Network';
import { planCard, pushCard } from '../platform/Cards';

export default class AirFormAbility extends FormExtensionAbility {
  private activeRefresh: Promise<CardData> | undefined = undefined;

  onAddForm(want: Want): formBindingData.FormBindingData {
    const id = String(want.parameters?.[formInfo.FormParam.IDENTITY_KEY] ?? '');
    const wide = Number(want.parameters?.[formInfo.FormParam.DIMENSION_KEY]) === formInfo.FormDimension.Dimension_2_4;
    const lock = String(want.parameters?.[formInfo.FormParam.NAME_KEY] ?? '') !== 'AirSnapshot';
    if (id) this.update(id, false, wide, lock).catch(() => {});
    return formBindingData.createFormBindingData({ 'wide': wide });
  }

  onUpdateForm(formId: string): void {
    this.update(formId, true).catch(() => {});
  }

  private async refresh(): Promise<CardData> {
    const token = new Cancellation();
    const timer = setTimeout(() => { token.cancel(); }, 6500);
    try {
      const db = await archiveFor(this.context);
      try {
        return await scheduledCard(db, new Sources(new Network()), token, Date.now());
      } catch (_) {
        return await readCard(db, true);
      }
    } finally { clearTimeout(timer); }
  }

  private async update(id: string, scheduled: boolean, wide?: boolean, lock: boolean = false): Promise<void> {
    const db = await archiveFor(this.context);
    if (!lock) await planCard(id, await db.settings());
    let data: CardData;
    if (scheduled) {
      if (this.activeRefresh === undefined) this.activeRefresh = this.refresh();
      const request = this.activeRefresh;
      try { data = await request; }
      finally { if (this.activeRefresh === request) this.activeRefresh = undefined; }
    } else {
      data = await readCard(db);
    }
    await pushCard(id, data, wide, lock);
  }
}
