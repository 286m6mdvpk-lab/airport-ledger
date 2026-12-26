import type { AuthSession, CorrectionSample, SignFields, Task, User } from './types';

const SESSION_KEY = 'airport_ledger_session';

export function loadSession(): AuthSession | null {
  try {
    const raw = localStorage.getItem(SESSION_KEY);
    return raw ? JSON.parse(raw) as AuthSession : null;
  } catch {
    return null;
  }
}

export function saveSession(session: AuthSession | null): void {
  try {
    if (session) localStorage.setItem(SESSION_KEY, JSON.stringify(session));
    else localStorage.removeItem(SESSION_KEY);
  } catch {
    // A browser in strict private mode may reject localStorage. Keep the
    // in-memory session so the current login can still enter the app.
  }
}

async function api<T>(path: string, options: RequestInit = {}): Promise<T> {
  const session = loadSession();
  const headers = new Headers(options.headers);
  headers.set('Accept', 'application/json');
  if (options.body && !(options.body instanceof FormData)) {
    headers.set('Content-Type', 'application/json');
  }
  if (session?.token) headers.set('Authorization', `Bearer ${session.token}`);
  const response = await fetch(`/api${path}`, { ...options, headers });
  if (!response.ok) {
    let message = `请求失败（${response.status}）`;
    try {
      const body = await response.json() as { error?: string };
      if (body.error) message = body.error;
    } catch {
      // Keep the HTTP fallback message.
    }
    throw new Error(message);
  }
  if (response.status === 204) return undefined as T;
  return response.json() as Promise<T>;
}

export const apiClient = {
  async login(username: string, password: string): Promise<AuthSession> {
    const session = await api<AuthSession>('/login', {
      method: 'POST',
      body: JSON.stringify({ username, password }),
    });
    saveSession(session);
    return session;
  },

  health(): Promise<{ ok: boolean; version: string }> {
    return api('/health');
  },

  async logout(): Promise<void> {
    try {
      await api('/logout', { method: 'POST' });
    } finally {
      saveSession(null);
    }
  },

  listUsers(): Promise<User[]> {
    return api('/admin/users');
  },

  createUser(input: { username: string; password: string; displayName: string }): Promise<User> {
    return api('/admin/users', { method: 'POST', body: JSON.stringify(input) });
  },

  updateUser(id: number, input: { displayName?: string; active?: boolean; password?: string }): Promise<User> {
    return api(`/admin/users/${id}`, { method: 'PATCH', body: JSON.stringify(input) });
  },

  deleteUser(id: number): Promise<void> {
    return api(`/admin/users/${id}`, { method: 'DELETE' });
  },

  listTasks(): Promise<Task[]> {
    return api('/tasks');
  },

  syncTask(task: Task, photos: Array<{ id: string; kind: string; dataUrl: string }>): Promise<{ id: string; receivedAt: number }> {
    return api(`/tasks/${encodeURIComponent(task.id)}`, {
      method: 'PUT',
      body: JSON.stringify({ task, photos }),
    });
  },

  uploadCorrection(sample: CorrectionSample, photoDataUrl: string | null): Promise<{ id: string }> {
    return api('/corrections', {
      method: 'POST',
      body: JSON.stringify({ ...sample, photoDataUrl }),
    });
  },

  listCorrections(): Promise<Array<CorrectionSample & { photoUrl?: string; operatorName?: string }>> {
    return api('/admin/corrections');
  },

  reviewCorrection(id: string, status: 'approved' | 'rejected'): Promise<void> {
    return api(`/admin/corrections/${encodeURIComponent(id)}`, {
      method: 'PATCH',
      body: JSON.stringify({ status }),
    });
  },

  createTrainingBatch(): Promise<{ batchId: string; sampleCount: number; path: string }> {
    return api('/admin/training-batches', { method: 'POST', body: '{}' });
  },

  listTrainingJobs(): Promise<Array<{ id: number; batchId: string; status: string; sampleCount: number; batchPath: string; triggerSource: string; createdAt: number; message: string }>> {
    return api('/admin/training-jobs');
  },

  uploadOcrBenchmark(input: { deviceLabel: string; userAgent: string; durationMs: number; regionCount: number; heapBefore: number | null; heapAfter: number | null }): Promise<{ saved: boolean }> {
    return api('/ocr-benchmarks', { method: 'POST', body: JSON.stringify(input) });
  },

  listOcrBenchmarks(): Promise<Array<{ id: number; operatorName: string; deviceLabel: string; durationMs: number; regionCount: number; heapBefore: number | null; heapAfter: number | null; createdAt: number }>> {
    return api('/admin/ocr-benchmarks');
  },
};
