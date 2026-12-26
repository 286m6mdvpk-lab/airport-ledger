import { apiClient, loadSession } from './api';
import {
  blobToDataUrl,
  enqueueSync,
  getPhoto,
  getTask,
  listCorrections,
  listPhotos,
  listSyncQueue,
  putCorrection,
  putTask,
  removeSyncQueue,
  setMeta,
} from './storage';
import type { Task } from './types';

let syncing = false;

export async function saveTaskOffline(task: Task, enqueue = true): Promise<void> {
  await putTask(task);
  if (enqueue) await enqueueSync(task.id);
  if (task.submitted && navigator.onLine) queueMicrotask(() => void syncNow());
}

export async function syncNow(): Promise<{ synced: number; pulled: number }> {
  if (syncing || !navigator.onLine || !loadSession()) return { synced: 0, pulled: 0 };
  syncing = true;
  let synced = 0;
  let pulled = 0;
  try {
    const queue = await listSyncQueue();
    for (const entry of queue) {
      const task = await getTask(entry.taskId);
      if (!task) {
        await removeSyncQueue(entry.id);
        continue;
      }
      if (!task.submitted) {
        await removeSyncQueue(entry.id);
        continue;
      }
      const photos = await listPhotos(task.id);
      const payloadPhotos = [];
      for (const photo of photos) {
        payloadPhotos.push({
          id: photo.id,
          kind: photo.kind,
          dataUrl: await blobToDataUrl(photo.blob),
        });
      }
      await apiClient.syncTask(task, payloadPhotos);
      await removeSyncQueue(entry.id);
      await setMeta(`uploaded:${task.id}`, Date.now());
      synced += 1;
    }

    const corrections = await listCorrections();
    for (const sample of corrections.filter((item) => !item.uploaded)) {
      const photo = await getPhoto(sample.photoId);
      const photoDataUrl = photo ? await blobToDataUrl(photo.blob) : null;
      await apiClient.uploadCorrection(sample, photoDataUrl);
      await putCorrection({ ...sample, uploaded: true });
      synced += 1;
    }

    const session = loadSession();
    if (session?.user.role === 'admin') {
      const remote = await apiClient.listTasks();
      for (const task of remote) {
        const local = await getTask(task.id);
        if (!local || task.updatedAt > local.updatedAt) {
          await putTask(task);
          pulled += 1;
        }
      }
    }
  } finally {
    syncing = false;
  }
  return { synced, pulled };
}

export function startAutoSync(onStatus?: (status: string) => void): () => void {
  let timer = window.setInterval(async () => {
    if (!navigator.onLine || syncing) return;
    try {
      const result = await syncNow();
      if (result.synced || result.pulled) {
        onStatus?.(`已同步 ${result.synced} 项，更新 ${result.pulled} 单`);
      }
    } catch (error) {
      onStatus?.(`同步等待重试：${error instanceof Error ? error.message : String(error)}`);
    }
  }, 15000);
  const onlineHandler = () => {
    void syncNow().then((result) => {
      if (result.synced || result.pulled) onStatus?.('联网后同步完成');
    });
  };
  window.addEventListener('online', onlineHandler);
  return () => {
    window.clearInterval(timer);
    window.removeEventListener('online', onlineHandler);
  };
}
