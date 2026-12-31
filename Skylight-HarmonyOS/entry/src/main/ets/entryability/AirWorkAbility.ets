import { WorkSchedulerExtensionAbility, workScheduler } from '@kit.BackgroundTasksKit';
import { scheduledCard } from '../core/card';
import { Cancellation, Sources } from '../core/network';
import { archiveFor } from '../platform/Database';
import { Network } from '../platform/Network';
import { AIR_WORK } from '../platform/Sampling';
import { publishCards } from '../platform/Cards';

export default class AirWorkAbility extends WorkSchedulerExtensionAbility {
  private running: Cancellation | undefined = undefined;

  onWorkStart(work: workScheduler.WorkInfo): void {
    if (work.workId !== AIR_WORK || this.running) return;
    const token = new Cancellation();
    this.running = token;
    this.sample(token).catch(() => {});
  }

  private async sample(token: Cancellation): Promise<void> {
    const timer = setTimeout(() => token.cancel(), 15000);
    try {
      const db = await archiveFor(this.context);
      const data = await scheduledCard(db, new Sources(new Network()), token, Date.now(), true);
      token.check();
      await publishCards(data);
    } finally {
      clearTimeout(timer);
      if (this.running === token) this.running = undefined;
    }
  }

  onWorkStop(work: workScheduler.WorkInfo): void {
    if (work.workId === AIR_WORK) this.running?.cancel();
  }
}
