import { workScheduler } from '@kit.BackgroundTasksKit';
import { active, Settings } from '../core/air';

export const AIR_WORK = 7101;
export class Sampling {
  private generation: number = 0;
  async reconcile(settings: Settings): Promise<boolean> {
    const generation = ++this.generation;
    const p = active(settings);
    const interval = settings.enabled && p?.endpoint && p.route !== 'cloud' ? settings.backgroundMinutes : 0;
    // Short cycles use FormKit. Keep a Wi-Fi job as fallback, and split long cycles
    // into daily opportunities; scheduledCard checks the persisted reading's age.
    const cycle = interval ? Math.max(20, Math.min(1440, interval)) * 60000 : 0;
    try {
      const jobs = await workScheduler.obtainAllWorks();
      if (generation !== this.generation) return true;
      const previous = jobs.find(job => job.workId === AIR_WORK);
      if (previous) {
        if (interval > 0 && previous.repeatCycleTime === cycle) return true;
        workScheduler.stopWork(previous, true);
      }
      if (interval > 0) {
        const work: workScheduler.WorkInfo = {
          workId: AIR_WORK, bundleName: 'com.skylight.daikinair', abilityName: 'AirWorkAbility',
          networkType: workScheduler.NetworkType.NETWORK_TYPE_WIFI,
          isRepeat: true, repeatCycleTime: cycle, isPersisted: true
        };
        workScheduler.startWork(work);
      }
      return true;
    } catch (_) { return false; }
  }
}
