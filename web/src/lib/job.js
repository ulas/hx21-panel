// Arka plan işi (paket kur/kaldır, firmware yazma) izleme
import { reactive } from 'vue';
import { hx } from './api';

export function useJob() {
  const job = reactive({ id: null, title: '', running: false, rc: null, log: '', open: false });
  let timer = null;
  async function poll() {
    try {
      const r = await hx('job_status', { id: job.id });
      job.log = r.log; job.running = r.running; job.rc = r.rc;
      if (r.running) timer = setTimeout(poll, 1500);
      else job.onDone?.(r);
    } catch (e) { job.log += `\n[bağlantı kesildi: ${e.message}]`; job.running = false; }
  }
  async function start(kind, args, title, onDone) {
    clearTimeout(timer);
    const r = await hx('job_start', { kind, ...args });
    Object.assign(job, { id: r.id, title, running: true, rc: null, log: '', open: true, onDone });
    timer = setTimeout(poll, 800);
  }
  return { job, start, stop: () => clearTimeout(timer) };
}
