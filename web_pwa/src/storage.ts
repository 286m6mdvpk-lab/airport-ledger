import type { CorrectionSample, LocalPhoto, Task } from './types';

const DB_NAME = 'airport_ledger_pwa';
const DB_VERSION = 1;

let dbPromise: Promise<IDBDatabase> | null = null;

function openDb(): Promise<IDBDatabase> {
  if (dbPromise) return dbPromise;
  dbPromise = new Promise((resolve, reject) => {
    const request = indexedDB.open(DB_NAME, DB_VERSION);
    request.onupgradeneeded = () => {
      const db = request.result;
      if (!db.objectStoreNames.contains('tasks')) {
        const store = db.createObjectStore('tasks', { keyPath: 'id' });
        store.createIndex('updatedAt', 'updatedAt');
      }
      if (!db.objectStoreNames.contains('photos')) {
        const store = db.createObjectStore('photos', { keyPath: 'id' });
        store.createIndex('taskId', 'taskId');
      }
      if (!db.objectStoreNames.contains('corrections')) {
        db.createObjectStore('corrections', { keyPath: 'id' });
      }
      if (!db.objectStoreNames.contains('sync_queue')) {
        db.createObjectStore('sync_queue', { keyPath: 'id' });
      }
      if (!db.objectStoreNames.contains('meta')) {
        db.createObjectStore('meta', { keyPath: 'key' });
      }
    };
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
  return dbPromise;
}

function requestResult<T>(request: IDBRequest<T>): Promise<T> {
  return new Promise((resolve, reject) => {
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
}

function transactionDone(tx: IDBTransaction): Promise<void> {
  return new Promise((resolve, reject) => {
    tx.oncomplete = () => resolve();
    tx.onerror = () => reject(tx.error);
    tx.onabort = () => reject(tx.error ?? new Error('本地数据库操作已中止'));
  });
}

export async function putTask(task: Task): Promise<void> {
  const db = await openDb();
  const tx = db.transaction('tasks', 'readwrite');
  tx.objectStore('tasks').put(task);
  await transactionDone(tx);
}

export async function getTask(id: string): Promise<Task | undefined> {
  const db = await openDb();
  return requestResult(db.transaction('tasks').objectStore('tasks').get(id));
}

export async function listTasks(): Promise<Task[]> {
  const db = await openDb();
  const rows = await requestResult<Task[]>(
    db.transaction('tasks').objectStore('tasks').getAll(),
  );
  return rows.sort((a, b) => {
    if (a.status !== '已撤岗' && b.status === '已撤岗') return -1;
    if (a.status === '已撤岗' && b.status !== '已撤岗') return 1;
    return b.updatedAt - a.updatedAt;
  });
}

export async function deleteTask(id: string): Promise<void> {
  const db = await openDb();
  const photos = await listPhotos(id);
  const tx = db.transaction(['tasks', 'photos', 'sync_queue'], 'readwrite');
  tx.objectStore('tasks').delete(id);
  for (const photo of photos) tx.objectStore('photos').delete(photo.id);
  tx.objectStore('sync_queue').delete(`task:${id}`);
  await transactionDone(tx);
}

export async function putPhoto(photo: LocalPhoto): Promise<void> {
  const db = await openDb();
  const tx = db.transaction('photos', 'readwrite');
  tx.objectStore('photos').put(photo);
  await transactionDone(tx);
}

export async function listPhotos(taskId: string): Promise<LocalPhoto[]> {
  const db = await openDb();
  const index = db.transaction('photos').objectStore('photos').index('taskId');
  const rows = await requestResult<LocalPhoto[]>(index.getAll(taskId));
  return rows.sort((a, b) => a.createdAt - b.createdAt);
}

export async function getPhoto(id: string): Promise<LocalPhoto | undefined> {
  const db = await openDb();
  return requestResult(db.transaction('photos').objectStore('photos').get(id));
}

export async function putCorrection(sample: CorrectionSample): Promise<void> {
  const db = await openDb();
  const tx = db.transaction('corrections', 'readwrite');
  tx.objectStore('corrections').put(sample);
  await transactionDone(tx);
}

export async function listCorrections(): Promise<CorrectionSample[]> {
  const db = await openDb();
  const rows = await requestResult<CorrectionSample[]>(
    db.transaction('corrections').objectStore('corrections').getAll(),
  );
  return rows.sort((a, b) => b.createdAt - a.createdAt);
}

export async function setMeta(key: string, value: unknown): Promise<void> {
  const db = await openDb();
  const tx = db.transaction('meta', 'readwrite');
  tx.objectStore('meta').put({ key, value });
  await transactionDone(tx);
}

export async function getMeta<T>(key: string): Promise<T | undefined> {
  const db = await openDb();
  const row = await requestResult<{ key: string; value: T } | undefined>(
    db.transaction('meta').objectStore('meta').get(key),
  );
  return row?.value;
}

export async function enqueueSync(taskId: string): Promise<void> {
  const db = await openDb();
  const tx = db.transaction('sync_queue', 'readwrite');
  tx.objectStore('sync_queue').put({ id: `task:${taskId}`, taskId, queuedAt: Date.now() });
  await transactionDone(tx);
}

export async function listSyncQueue(): Promise<Array<{ id: string; taskId: string }>> {
  const db = await openDb();
  return requestResult(db.transaction('sync_queue').objectStore('sync_queue').getAll());
}

export async function removeSyncQueue(id: string): Promise<void> {
  const db = await openDb();
  const tx = db.transaction('sync_queue', 'readwrite');
  tx.objectStore('sync_queue').delete(id);
  await transactionDone(tx);
}

export async function savePhotoFile(file: File, taskId: string, kind: LocalPhoto['kind']): Promise<LocalPhoto> {
  const photo: LocalPhoto = {
    id: `photo_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`,
    taskId,
    kind,
    blob: file,
    createdAt: Date.now(),
  };
  await putPhoto(photo);
  return photo;
}

export function blobToDataUrl(blob: Blob): Promise<string> {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(String(reader.result));
    reader.onerror = () => reject(reader.error);
    reader.readAsDataURL(blob);
  });
}

export async function dataUrlToBlob(dataUrl: string): Promise<Blob> {
  return fetch(dataUrl).then((response) => response.blob());
}
