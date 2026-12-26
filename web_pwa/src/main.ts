import './styles.css';
import { registerSW } from 'virtual:pwa-register';
import { apiClient, loadSession, saveSession } from './api';
import {
  buildArrivalSentence,
  buildLedger,
  changedRecognitionFields,
  displayTime,
  formatHHmm,
  isValidFlightNo,
  mergeRecognizedFields,
  normalizeAircraftNo,
  normalizeDate,
  normalizeFlightNo,
  recordArrival,
  recordNotification,
  recordWithdrawal,
} from './ledger';
import { ocrBackendLabel, prepareOcr, recognize, rotateBlob } from './ocr';
import { parseRegions } from './parser';
import {
  deleteTask,
  getMeta,
  getPhoto,
  listCorrections,
  listPhotos,
  listSyncQueue,
  listTasks,
  putCorrection,
  setMeta,
} from './storage';
import { saveTaskOffline, startAutoSync, syncNow } from './sync';
import type { AuthSession, CorrectionSample, LocalPhoto, SignFields, Task, User } from './types';
import { createTask } from './types';

type Page = 'tasks' | 'teaching' | 'admin' | 'settings';

const root = document.querySelector<HTMLDivElement>('#app')!;
const APP_VERSION = '2026.12.26.3';
let session: AuthSession | null = loadSession();
let tasks: Task[] = [];
let currentTaskId = '';
let page: Page = 'tasks';
let online = navigator.onLine;
let syncMessage = online ? '离线数据已就绪' : '当前无网络，数据保存在本机';
let toastMessage = '';
let toastError = false;
let toastTimer = 0;
let dialogHtml = '';
let busyMessage = '';
let adminUsers: User[] = [];
let adminCorrections: Array<CorrectionSample & { photoUrl?: string; operatorName?: string }> = [];
let adminTrainingJobs: Array<{ id: number; batchId: string; status: string; sampleCount: number; batchPath: string; triggerSource: string; createdAt: number; message: string }> = [];
let adminOcrBenchmarks: Array<{ id: number; operatorName: string; deviceLabel: string; durationMs: number; regionCount: number; heapBefore: number | null; heapAfter: number | null; createdAt: number }> = [];
let adminLoaded = false;
const photoUrls = new Map<string, string>();
let syncStop: (() => void) | null = null;
let lastBenchmarkText = '尚未运行设备端 OCR 性能测试';

registerSW({
  immediate: true,
  onNeedRefresh() {
    window.location.reload();
  },
});

function esc(value: unknown): string {
  return String(value ?? '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#039;');
}

function toast(message: string, error = false): void {
  toastMessage = message;
  toastError = error;
  window.clearTimeout(toastTimer);
  toastTimer = window.setTimeout(() => {
    toastMessage = '';
    render();
  }, 3200);
  render();
}

async function ensureLatestWebVersion(): Promise<void> {
  if (!navigator.onLine) return;
  try {
    const response = await fetch('/api/health', { cache: 'no-store' });
    if (!response.ok) return;
    const health = await response.json() as { webVersion?: string };
    if (!health.webVersion || health.webVersion === APP_VERSION) return;
    if ('caches' in window) {
      const keys = await caches.keys();
      await Promise.all(keys.map((key) => caches.delete(key)));
    }
    if ('serviceWorker' in navigator) {
      const registrations = await navigator.serviceWorker.getRegistrations();
      await Promise.all(registrations.map((registration) => registration.unregister()));
    }
    const url = new URL(window.location.href);
    url.searchParams.set('v', health.webVersion);
    window.location.replace(url.toString());
  } catch {
    // Offline or server temporarily unavailable: current cached version keeps working.
  }
}

function currentTask(): Task | undefined {
  return tasks.find((task) => task.id === currentTaskId) ?? tasks[0];
}

async function reloadTasks(): Promise<void> {
  tasks = await listTasks();
  const ownTasks = tasks.filter((task) => task.ownerId == null || task.ownerId === session?.user.id);
  if (!ownTasks.length && session) {
    const created = createTask(session.user.id);
    await saveTaskOffline(created);
    tasks = await listTasks();
  }
  if (!tasks.some((task) => task.id === currentTaskId)) {
    currentTaskId = tasks[0]?.id ?? '';
  }
}

async function updateTask(task: Task, enqueue = true): Promise<void> {
  task.updatedAt = Date.now();
  await saveTaskOffline(task, enqueue);
  await reloadTasks();
  render();
}

function statusBadge(task: Task): string {
  if (task.submitted) return '<span class="badge ok">已提交管理员</span>';
  if (task.status === '已撤岗') return '<span class="badge ok">已撤岗</span>';
  if (task.arriveTime != null) return '<span class="badge">进行中</span>';
  if (task.notifyTime != null) return '<span class="badge warn">已接通知</span>';
  return '<span class="badge warn">待通知</span>';
}

function renderLogin(): void {
  root.innerHTML = `
    <main class="login">
      <section class="card">
        <h1>现场安检台账</h1>
        <p class="muted" style="text-align:center">航空护卫站 · 离线优先网页版</p>
        ${!online ? '<div class="offline-note">当前浏览器显示为离线。首次登录仍会尝试连接本机服务；激活后即使飞行模式也可继续使用。</div>' : ''}
        <form data-form="login">
          <label>账号</label>
          <input id="login-username" autocomplete="username" required placeholder="管理员或普通账号" />
          <div style="height:10px"></div>
          <label>密码</label>
          <input id="login-password" type="password" autocomplete="current-password" required />
          <div style="height:14px"></div>
          <button class="primary full">${busyMessage ? '正在登录…' : '登录'}</button>
        </form>
        ${toastMessage ? `<div class="toast ${toastError ? 'error' : ''}" style="position:static;transform:none;margin:12px 0 0;max-width:none">${esc(toastMessage)}</div>` : ''}
        <p class="muted small" style="margin:14px 0 0">制作人：区域二大队四中队 · 网页版 ${APP_VERSION}</p>
      </section>
    </main>`;
}

function renderShell(content: string): void {
  const adminLabel = session?.user.role === 'admin' ? '管理员' : '普通账号';
  root.innerHTML = `
    <div class="shell">
      <header class="topbar">
        <div class="grow">
          <h1>现场安检台账</h1>
          <div class="small">${esc(session?.user.displayName ?? '')} · ${adminLabel}</div>
        </div>
        <span class="status-pill ${online ? '' : 'offline'}">${online ? '在线' : '离线'}</span>
      </header>
      <main class="content">${content}</main>
      <nav class="bottom-nav">
        <button data-action="nav" data-page="tasks" class="${page === 'tasks' ? 'active' : ''}">任务</button>
        <button data-action="nav" data-page="teaching" class="${page === 'teaching' ? 'active' : ''}">教学</button>
        ${session?.user.role === 'admin' ? `<button data-action="nav" data-page="admin" class="${page === 'admin' ? 'active' : ''}">管理</button>` : ''}
        <button data-action="nav" data-page="settings" class="${page === 'settings' ? 'active' : ''}">设置</button>
      </nav>
      ${busyMessage ? `<div class="toast">${esc(busyMessage)}</div>` : toastMessage ? `<div class="toast ${toastError ? 'error' : ''}">${esc(toastMessage)}</div>` : ''}
      ${dialogHtml}
    </div>`;
  void hydratePhotoImages();
}

async function hydratePhotoImages(): Promise<void> {
  const images = Array.from(document.querySelectorAll<HTMLImageElement>('img[data-photo-id]'));
  for (const image of images) {
    const id = image.dataset.photoId!;
    if (!photoUrls.has(id)) {
      const photo = await getPhoto(id);
      if (!photo) continue;
      photoUrls.set(id, URL.createObjectURL(photo.blob));
    }
    image.src = photoUrls.get(id)!;
  }
}

function renderTasksPage(): string {
  const task = currentTask();
  if (!task) return '<section class="card">正在初始化任务…</section>';
  const fields = task.fields;
  const readonly = session?.user.role === 'admin' && task.ownerId != null && task.ownerId !== session.user.id;
  const ledger = buildLedger(task);
  const ownTasks = tasks.filter((item) => item.ownerId == null || item.ownerId === session?.user.id);
  return `
    ${syncMessage ? `<div class="offline-note">${esc(syncMessage)}</div>` : ''}
    <section class="card">
      <div class="row">
        <div class="grow">
          <h2>${esc(task.gate || '未选机位')} · ${esc(fields.flightNo || '未识别航班')}</h2>
          <div class="muted">${esc(task.taskType)} ${statusBadge(task)}</div>
        </div>
        <button class="ghost" data-action="new-task">新任务</button>
      </div>
      <div class="timeline">
        ${[
          ['通知', task.notifyTime],
          ['到场', task.arriveTime],
          ['开始', task.startCheckTime],
          ['完毕', task.endCheckTime],
          ['撤岗', task.leaveTime],
        ].map(([label, millis]) => `<button data-action="edit-time" data-kind="${String(label)}"><span>${String(label)}</span><b>${formatHHmm(millis as number | null)}</b></button>`).join('')}
      </div>
      <div class="row wrap">
        <button class="secondary grow" data-action="record-time" data-kind="通知" ${task.notifyTime != null || readonly ? 'disabled' : ''}>通知</button>
        <button class="secondary grow" data-action="record-time" data-kind="到场" ${task.notifyTime == null || task.arriveTime != null || readonly ? 'disabled' : ''}>到场</button>
        <button class="primary grow" data-action="record-time" data-kind="撤岗" ${task.startCheckTime == null || task.leaveTime != null || readonly ? 'disabled' : ''}>撤岗</button>
      </div>
      ${task.arriveTime != null && task.notifyTime != null ? `
        <div style="height:12px"></div>
        <div class="arrival-sentence">${esc(buildArrivalSentence(task))}</div>
        <button class="secondary full" style="margin-top:8px" data-action="copy-arrival">复制短句</button>` : ''}
    </section>

    <section class="card">
      <h3>机位选择</h3>
      <div class="gate"><strong>${esc(task.gate || '未选')}</strong></div>
      <div class="grid-buttons">
        <button class="secondary" data-action="gate-step" data-step="-10">-10</button>
        <button class="secondary" data-action="gate-step" data-step="-1">-1</button>
        <button class="secondary" data-action="gate-step" data-step="1">+1</button>
        <button class="secondary" data-action="gate-step" data-step="10">+10</button>
      </div>
      <div class="grid-buttons" style="grid-template-columns:repeat(4,1fr);margin-top:8px">
        ${['', 'A', 'B'].map((suffix) => `<button class="ghost" data-action="gate-suffix" data-suffix="${suffix}">${suffix || '无后缀'}</button>`).join('')}
        <button class="ghost" data-action="gate-manual" ${readonly ? 'disabled' : ''}>手输</button>
      </div>
    </section>

    <section class="card">
      <h3>任务类型</h3>
      <select data-change="task-type" ${readonly ? 'disabled' : ''}>
        ${['溢出行李安检', '登机口行李延伸服务'].map((value) => `<option ${task.taskType === value ? 'selected' : ''}>${value}</option>`).join('')}
      </select>
    </section>

    <section class="card">
      <div class="row">
        <h3 class="grow">签单识别与字段</h3>
        <button class="ghost" data-action="edit-fields" ${readonly ? 'disabled' : ''}>编辑字段</button>
      </div>
      <div class="row wrap" style="margin-bottom:10px">
        <button class="primary grow" data-action="choose-photo" data-source="camera" ${readonly ? 'disabled' : ''}>拍签单识别</button>
        <button class="secondary grow" data-action="choose-photo" data-source="gallery" ${readonly ? 'disabled' : ''}>从相册选择</button>
      </div>
      <div class="muted">${esc(ocrBackendLabel())} · ${task.recognitionStatus === 'recognized' ? '识别完成' : task.recognitionStatus === 'pending' ? esc(task.recognitionError || '识别待重试，可人工填写') : task.recognitionStatus === 'recognizing' ? '正在离线识别…' : '尚未识别'}</div>
      <div style="height:10px"></div>
      <div class="field-grid">
        ${fieldSummary('航空公司', fields.airline)}
        ${fieldSummary('航班日期', fields.flightDate)}
        ${fieldSummary('航班号', fields.flightNo)}
        ${fieldSummary('机号', fields.aircraftNo)}
        ${fieldSummary('开箱件数', fields.baggageCount == null ? '件数待确认' : String(fields.baggageCount))}
        ${fieldSummary('保障人数', fields.staffCount == null ? '' : String(fields.staffCount))}
        ${fieldSummary('检查人', fields.securityStaff.join('、'))}
        ${fieldSummary('承运方', fields.carrierRep)}
        ${fieldSummary('服务方', fields.groundStaff)}
        ${fieldSummary('备注', fields.remark)}
      </div>
      ${task.manualFields.length ? `<p class="small muted">已保留人工修改：${task.manualFields.length} 项</p>` : ''}
    </section>

    <section class="card">
      <h3>照片</h3>
      <div class="photo-row">
        ${task.photoIds.length ? task.photoIds.map((id) => `<div class="photo-item"><img data-photo-id="${id}" alt="签单照片"><button data-action="delete-photo" data-photo-id="${id}">×</button></div>`).join('') : '<span class="muted">暂无照片</span>'}
      </div>
      <div class="row wrap" style="margin-top:10px">
        <button class="secondary grow" data-action="choose-photo" data-source="camera" data-kind="luggage" ${readonly ? 'disabled' : ''}>行李拍照</button>
        <button class="secondary grow" data-action="choose-photo" data-source="camera" data-kind="battery" ${readonly ? 'disabled' : ''}>锂电池拍照</button>
      </div>
    </section>

    <section class="card">
      <h3>台账</h3>
      <button class="primary full" data-action="preview-ledger">生成 / 查看台账</button>
      ${!ledger.valid ? `<p class="small muted">待补充：${esc(ledger.errors.join('、'))}</p>` : ''}
      <div style="height:8px"></div>
      <button class="secondary full" data-action="share-task-group" ${task.photoIds.length === 0 && !ledger.valid ? 'disabled' : ''}>发微信群 · 多图分享</button>
      <div style="height:8px"></div>
      <button class="secondary full" data-action="save-task-photos" ${task.photoIds.length === 0 ? 'disabled' : ''}>保存全部图片到相册/下载</button>
      <div style="height:8px"></div>
      <button class="ghost full" data-action="benchmark-ocr" ${task.photoIds.length === 0 ? 'disabled' : ''}>测试本机离线 OCR 速度</button>
      <div style="height:8px"></div>
      <button class="ghost full" data-action="export-pdf">合并导出今日完整签单 PDF</button>
    </section>

    ${ownTasks.length > 1 ? `
    <section class="card">
      <h3>全部任务</h3>
      ${ownTasks.map((item) => `<button class="task-item ${item.id === task.id ? 'active' : ''}" data-action="select-task" data-id="${item.id}">
        <div class="row"><b class="grow">${esc(item.gate || '未选机位')} · ${esc(item.fields.flightNo || '未识别航班')}</b>${statusBadge(item)}</div>
        <div class="muted small">${esc(item.taskType)}</div>
      </button>`).join('')}
    </section>` : ''}`;
}

function fieldSummary(label: string, value: string): string {
  return `<div><label>${esc(label)}</label><div class="list-button" style="margin:0;min-height:42px">${esc(value || '待确认')}</div></div>`;
}

function renderTeaching(): string {
  const steps = [
    ['新建任务与机位', '选择 500–599 机位，后缀仅无、A、B。'],
    ['通知时间', '点击通知并二次确认，自动取手机时间。'],
    ['到场短句', '点击到场后自动写入剪贴板，也可在卡片再次复制。'],
    ['拍单核对', '照片先保存本地，再离线识别；识别失败不阻塞人工填写。'],
    ['行李与锂电池', '先勾选候选，再写入检查结果；0 件使用未开包检查。'],
    ['撤岗与提交', '撤岗后自动计算检查完毕时间，完整单进入同步队列。'],
    ['管理员接收', '普通账号联网后自动同步，管理员看到完整单和照片。'],
  ];
  return `
    <section class="card"><h2>教学模式</h2><p class="muted">面向护卫岗位，按现场操作顺序说明。</p></section>
    ${steps.map((step, index) => `<section class="card"><div class="row"><span class="badge ok">0${index + 1}</span><h3 style="margin:0">${step[0]}</h3></div><p class="muted" style="margin-bottom:0">${step[1]}</p></section>`).join('')}`;
}

function renderSettings(): string {
  return `
    <section class="card">
      <h2>识别模型</h2>
      <p><b>${esc(ocrBackendLabel())}</b></p>
      <p class="muted">模型、图片和台账优先保存在本机。人工修正会形成待审核训练样本，经管理员审核后才用于下一次训练。</p>
      <div class="arrival-sentence" style="margin-bottom:8px">${esc(lastBenchmarkText)}</div>
      <button class="secondary" data-action="prepare-ocr">检查模型缓存</button>
      <div style="height:8px"></div>
      <button class="primary full" data-action="benchmark-ocr">在当前任务运行离线 OCR 性能测试</button>
    </section>
    <section class="card">
      <h2>账号与同步</h2>
      <p>当前账号：<b>${esc(session?.user.username ?? '')}</b>（${session?.user.role === 'admin' ? '管理员' : '普通账号'}）</p>
      <button class="primary full" data-action="sync-now">立即同步</button>
      <div style="height:8px"></div>
      <button class="danger full" data-action="logout">退出登录</button>
    </section>
    <section class="card">
      <h2>关于</h2>
      <p><b>制作人：区域二大队四中队</b></p>
      <p class="muted">网页版支持 iPhone Safari、安卓 Chrome，可添加到主屏幕。断网时仍可新建任务、拍照、离线 OCR、撤岗和生成台账。</p>
    </section>`;
}

function renderAdmin(): string {
  if (!adminLoaded) {
    queueMicrotask(() => void loadAdmin());
    return '<section class="card">正在加载管理员数据…</section>';
  }
  const completed = tasks.filter((task) => task.submitted || task.leaveTime != null);
  return `
    <section class="card">
      <div class="row"><h2 class="grow">账号管理</h2><button class="primary" data-action="add-user">新增账号</button></div>
      ${adminUsers.map((user) => `<div class="row correction">
        <div class="grow"><b>${esc(user.displayName || user.username)}</b><div class="muted">${esc(user.username)} · ${user.role === 'admin' ? '管理员' : '普通账号'} · ${user.active ? '启用' : '已停用'}</div></div>
        ${user.id === session?.user.id ? `<button class="ghost" data-action="reset-user" data-id="${user.id}">修改我的密码</button>` : `<button class="ghost" data-action="reset-user" data-id="${user.id}">重置密码</button><button class="danger" data-action="toggle-user" data-id="${user.id}" data-active="${user.active}">${user.active ? '停用' : '启用'}</button><button class="danger" data-action="delete-user" data-id="${user.id}">删除</button>`}
      </div>`).join('')}
    </section>
    <section class="card">
      <h2>收到的完整单</h2>
      ${completed.length ? completed.map((task) => `<button class="task-item" data-action="admin-view-task" data-id="${task.id}">
        <div class="row"><b class="grow">${esc(task.gate)} · ${esc(task.fields.flightNo)}</b><span class="badge ok">${formatHHmm(task.leaveTime)} 撤岗</span></div>
        <div class="muted">${esc(task.fields.securityStaff.join('、'))} · 件数 ${task.fields.baggageCount ?? '待确认'}</div>
      </button>`).join('') : '<p class="muted">暂无已提交完整单</p>'}
    </section>
    <section class="card">
      <div class="row"><h2 class="grow">现场修正样本</h2><button class="primary" data-action="create-batch">生成训练批次</button></div>
      ${adminCorrections.length ? adminCorrections.map((sample) => `<div class="correction">
        <div class="row"><b class="grow">${esc(sample.operatorName || '现场人员')} · ${sample.changedFields.length} 个字段</b><span class="badge ${sample.status === 'approved' ? 'ok' : sample.status === 'rejected' ? 'warn' : ''}">${sample.status === 'pending' ? '待审核' : sample.status === 'approved' ? '已通过' : '已拒绝'}</span></div>
        <div class="muted small">修改字段：${esc(sample.changedFields.join('、'))}</div>
        ${sample.status === 'pending' ? `<div class="row" style="margin-top:8px"><button class="primary grow" data-action="review-correction" data-id="${sample.id}" data-status="approved">通过</button><button class="danger grow" data-action="review-correction" data-id="${sample.id}" data-status="rejected">拒绝</button></div>` : ''}
      </div>`).join('') : '<p class="muted">暂无待审核修正</p>'}
    </section>
    <section class="card">
      <h2>自动训练调度</h2>
      <p class="muted">管理员审核通过达到 20 条后自动排队；独立测试达标前不会启用新模型。</p>
      ${adminTrainingJobs.length ? adminTrainingJobs.map((job) => `<div class="correction">
        <div class="row"><b class="grow">${esc(job.batchId)}</b><span class="badge ${job.status === 'done' ? 'ok' : job.status === 'failed' ? 'warn' : ''}">${esc(job.status)}</span></div>
        <div class="muted small">${job.sampleCount} 条 · ${esc(job.triggerSource)} · ${esc(job.message)}</div>
      </div>`).join('') : '<p class="muted">暂无训练任务</p>'}
    </section>
    <section class="card">
      <h2>设备离线 OCR 实测</h2>
      ${adminOcrBenchmarks.length ? adminOcrBenchmarks.map((item) => `<div class="correction">
        <div class="row"><b class="grow">${esc(item.deviceLabel)} · ${esc(item.operatorName)}</b><span class="badge">${item.durationMs} ms</span></div>
        <div class="muted small">识别文本区域 ${item.regionCount} 个${item.heapBefore != null && item.heapAfter != null ? ` · JS 堆 ${(item.heapBefore / 1048576).toFixed(1)} → ${(item.heapAfter / 1048576).toFixed(1)} MB` : ' · 此浏览器不提供内存读数'}</div>
      </div>`).join('') : '<p class="muted">尚无真机测试记录</p>'}
    </section>`;
}

function render(): void {
  if (!session) {
    renderLogin();
    return;
  }
  let content = '';
  if (page === 'tasks') content = renderTasksPage();
  else if (page === 'teaching') content = renderTeaching();
  else if (page === 'settings') content = renderSettings();
  else if (page === 'admin') content = renderAdmin();
  renderShell(content);
}

async function loadAdmin(): Promise<void> {
  try {
    await syncNow();
    [adminUsers, adminCorrections, adminTrainingJobs, adminOcrBenchmarks] = await Promise.all([
      apiClient.listUsers(),
      apiClient.listCorrections(),
      apiClient.listTrainingJobs(),
      apiClient.listOcrBenchmarks(),
    ]);
    adminLoaded = true;
    await reloadTasks();
  } catch (error) {
    toast(error instanceof Error ? error.message : String(error), true);
  }
  render();
}

async function compressImage(file: File, kind: 'sign' | 'luggage' | 'battery'): Promise<File> {
  const bitmap = await createImageBitmap(file);
  const maxSide = kind === 'sign' ? 2000 : 1600;
  const scale = Math.min(1, maxSide / Math.max(bitmap.width, bitmap.height));
  const canvas = document.createElement('canvas');
  canvas.width = Math.round(bitmap.width * scale);
  canvas.height = Math.round(bitmap.height * scale);
  canvas.getContext('2d')?.drawImage(bitmap, 0, 0, canvas.width, canvas.height);
  const quality = kind === 'sign' ? 0.85 : 0.78;
  const blob = await new Promise<Blob>((resolve, reject) => canvas.toBlob((result) => result ? resolve(result) : reject(new Error('照片压缩失败')), 'image/jpeg', quality));
  return new File([blob], file.name.replace(/\.\w+$/, '.jpg'), { type: 'image/jpeg' });
}

function downloadBlob(blob: Blob, filename: string): void {
  const url = URL.createObjectURL(blob);
  const anchor = document.createElement('a');
  anchor.href = url;
  anchor.download = filename;
  document.body.appendChild(anchor);
  anchor.click();
  anchor.remove();
  window.setTimeout(() => URL.revokeObjectURL(url), 30000);
}

async function orderedTaskPhotos(task: Task): Promise<LocalPhoto[]> {
  const photos = await listPhotos(task.id);
  return [
    ...photos.filter((photo) => photo.kind === 'sign'),
    ...photos.filter((photo) => photo.kind === 'luggage'),
    ...photos.filter((photo) => photo.kind === 'battery'),
  ];
}

async function saveTaskPhotos(task: Task): Promise<void> {
  const photos = await orderedTaskPhotos(task);
  if (!photos.length) throw new Error('当前任务没有照片');
  for (const [index, photo] of photos.entries()) {
    downloadBlob(photo.blob, `${escapeFileName(task.gate || '未选机位')}_${task.fields.flightNo || '签单'}_${index + 1}.jpg`);
    await new Promise((resolve) => window.setTimeout(resolve, 180));
  }
}

function escapeFileName(value: string): string {
  return value.replace(/[\\/:*?"<>|]/g, '_');
}

async function shareTaskToWechat(task: Task): Promise<string> {
  const ledger = buildLedger(task).text;
  await navigator.clipboard.writeText(ledger);
  const photos = await orderedTaskPhotos(task);
  if (!photos.length) return '台账已复制；当前任务没有图片可分享';
  const files = photos.map((photo, index) => new File(
    [photo.blob],
    `${escapeFileName(task.gate || '未选机位')}_${index + 1}.jpg`,
    { type: 'image/jpeg' },
  ));
  const payload = { text: ledger, files };
  if (navigator.share && (!navigator.canShare || navigator.canShare(payload))) {
    try {
      await navigator.share(payload);
      return '已调起系统多图分享，台账文字已复制';
    } catch (error) {
      if (error instanceof DOMException && error.name === 'AbortError') return '已取消分享，台账文字仍已复制';
    }
  }
  await saveTaskPhotos(task);
  return '当前浏览器不支持多图分享，已复制台账并逐张保存图片';
}

async function exportMergedPdf(): Promise<number> {
  const { PDFDocument } = await import('pdf-lib');
  const today = new Date();
  const completed = tasks.filter((task) => {
    if (task.leaveTime == null) return false;
    const date = new Date(task.notifyTime ?? task.createdAt);
    return date.getFullYear() === today.getFullYear()
      && date.getMonth() === today.getMonth()
      && date.getDate() === today.getDate();
  });
  const pdf = await PDFDocument.create();
  let pages = 0;
  for (const task of completed) {
    const signPhotos = (await listPhotos(task.id)).filter((photo) => photo.kind === 'sign');
    const photo = signPhotos.at(-1);
    if (!photo) continue;
    const bytes = new Uint8Array(await photo.blob.arrayBuffer());
    let image;
    try {
      image = await pdf.embedJpg(bytes);
    } catch {
      image = await pdf.embedPng(bytes);
    }
    const maxWidth = 595.28;
    const maxHeight = 841.89;
    const scale = Math.min(maxWidth / image.width, maxHeight / image.height);
    const page = pdf.addPage([image.width * scale, image.height * scale]);
    page.drawImage(image, {
      x: 0,
      y: 0,
      width: image.width * scale,
      height: image.height * scale,
    });
    pages += 1;
  }
  if (!pages) throw new Error('今天没有带签单照片的已撤岗任务');
  const output = await pdf.save();
  const pdfBuffer = output.buffer.slice(
    output.byteOffset,
    output.byteOffset + output.byteLength,
  ) as ArrayBuffer;
  const stamp = `${today.getFullYear()}${String(today.getMonth() + 1).padStart(2, '0')}${String(today.getDate()).padStart(2, '0')}`;
  downloadBlob(new Blob([pdfBuffer], { type: 'application/pdf' }), `现场安检签单合并_${stamp}.pdf`);
  return pages;
}

function detectDeviceLabel(): string {
  const ua = navigator.userAgent;
  if (/iPad/i.test(ua) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1)) return 'iPad';
  if (/iPhone/i.test(ua)) return 'iPhone';
  if (/Android/i.test(ua)) {
    const model = ua.match(/Android[^;]*;\s*([^;)]+)/)?.[1]?.trim();
    return model ? `Android · ${model}` : 'Android';
  }
  if (/Windows/i.test(ua)) return 'Windows 浏览器';
  if (/Macintosh/i.test(ua)) return 'Mac 浏览器';
  return '未知设备';
}

async function runOcrBenchmark(task: Task): Promise<void> {
  const signPhotos = (await listPhotos(task.id)).filter((photo) => photo.kind === 'sign');
  const photo = signPhotos.at(-1);
  if (!photo) throw new Error('请先拍一张签单照片，再运行离线 OCR 测试');
  const memory = (performance as Performance & { memory?: { usedJSHeapSize: number } }).memory;
  const heapBefore = memory ? Math.round(memory.usedJSHeapSize) : null;
  const started = performance.now();
  await prepareOcr();
  const regions = await recognize(photo.blob, 960, 8000);
  const durationMs = Math.round(performance.now() - started);
  const heapAfter = memory ? Math.round(memory.usedJSHeapSize) : null;
  const text = `${detectDeviceLabel()} · ${durationMs} ms · 文本区域 ${regions.length} 个${heapBefore != null && heapAfter != null ? ` · JS 堆 ${(heapBefore / 1048576).toFixed(1)} → ${(heapAfter / 1048576).toFixed(1)} MB` : ' · 此浏览器不提供内存读数'}`;
  lastBenchmarkText = text;
  await setMeta('last_ocr_benchmark', text);
  try {
    await apiClient.uploadOcrBenchmark({
      deviceLabel: detectDeviceLabel(),
      userAgent: navigator.userAgent,
      durationMs,
      regionCount: regions.length,
      heapBefore,
      heapAfter,
    });
  } catch {
    // The performance result remains available offline and can be retried later.
  }
  toast(`离线 OCR 实测完成：${durationMs} ms`);
}

function choosePhoto(task: Task, source: 'camera' | 'gallery', kind: 'sign' | 'luggage' | 'battery'): void {
  const input = document.createElement('input');
  input.type = 'file';
  input.accept = 'image/*';
  if (source === 'camera') input.capture = 'environment';
  input.onchange = async () => {
    const original = input.files?.[0];
    if (!original) return;
    busyMessage = '照片保存中…';
    render();
    try {
      const file = await compressImage(original, kind);
      const { savePhotoFile } = await import('./storage');
      const photo = await savePhotoFile(file, task.id, kind);
      task.photoIds = [...task.photoIds, photo.id];
      await updateTask(task);
      if (kind === 'sign') await runOfflineOcr(task, photo);
    } catch (error) {
      toast(error instanceof Error ? error.message : String(error), true);
    } finally {
      busyMessage = '';
      render();
    }
  };
  input.click();
}

async function runOfflineOcr(task: Task, photo: LocalPhoto): Promise<void> {
  busyMessage = '正在离线识别，最长等待 8 秒…';
  task.recognitionStatus = 'recognizing';
  task.recognitionError = '';
  await saveTaskOffline(task);
  render();
  const started = performance.now();
  try {
    let best = parseRegions([]);
    let source: Blob = photo.blob;
    for (const degrees of [0, 180, 90, 270]) {
      if (performance.now() - started >= 8000) break;
      if (degrees !== 0) source = await rotateBlob(photo.blob, degrees);
      const remaining = Math.max(500, 8000 - (performance.now() - started));
      const regions = await Promise.race([
        recognize(source, 960, remaining),
        new Promise<never>((_, reject) => setTimeout(() => reject(new Error('识别超时')) , remaining)),
      ]);
      const parsed = parseRegions(regions);
      if (parsed.matchedCount > best.matchedCount) best = parsed;
      if (parsed.matchedCount >= 5) break;
    }
    if (!best.usable) throw new Error('未识别出足够关键字段，可人工填写后重试');
    const original = { ...best.fields };
    await setMeta(`ocr_original:${task.id}`, original);
    const preserveManual = task.manualFields.length > 0
      ? window.confirm('检测到人工修改。选择“确定”保留人工修改；选择“取消”用本次识别覆盖人工修改。')
      : false;
    task.fields = mergeRecognizedFields(task.fields, best.fields, task.manualFields, preserveManual);
    task.recognitionStatus = 'recognized';
    task.recognitionError = '';
    task.updatedAt = Date.now();
    await saveTaskOffline(task);
    toast('签单离线识别完成');
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    task.recognitionStatus = 'pending';
    task.recognitionError = message.includes('超时') ? '离线识别超过 8 秒，照片已保存在本机，可人工填写' : message;
    await saveTaskOffline(task);
    toast(task.recognitionError, true);
  } finally {
    busyMessage = '';
    await reloadTasks();
    render();
  }
}

function openDialog(content: string): void {
  dialogHtml = `<div class="dialog-wrap" data-action="close-dialog"><section class="dialog" onclick="event.stopPropagation()">${content}</section></div>`;
  render();
}

function closeDialog(): void {
  dialogHtml = '';
  render();
}

function editFieldDialog(task: Task): void {
  const f = task.fields;
  openDialog(`
    <h2>编辑签单字段</h2>
    <div class="field-grid">
      ${inputField('airline', '航空公司', f.airline)}
      ${inputField('flightDate', '航班日期', f.flightDate)}
      ${inputField('flightNo', '航班号', f.flightNo)}
      ${inputField('aircraftNo', '机号', f.aircraftNo)}
      ${inputField('gate', '登机口', f.gate)}
      ${inputField('baggageCount', '开箱件数（可留空）', f.baggageCount == null ? '' : String(f.baggageCount), 'number')}
      ${inputField('staffCount', '保障人数（可留空）', f.staffCount == null ? '' : String(f.staffCount), 'number')}
      ${inputField('securityStaff', '检查人（顿号分隔）', f.securityStaff.join('、'))}
      ${inputField('groundStaff', '服务方（地服代理）', f.groundStaff)}
      ${inputField('carrierRep', '承运方代表', f.carrierRep)}
      ${inputField('remark', '备注', f.remark, 'text', true)}
    </div>
    <div class="row" style="margin-top:14px"><button class="ghost grow" data-action="close-dialog">取消</button><button class="primary grow" data-action="save-fields">保存并记录</button></div>`);
}

function inputField(id: string, label: string, value: string, type = 'text', wide = false): string {
  return `<div class="${wide ? 'wide' : ''}"><label>${label}</label><input id="field-${id}" type="${type}" value="${esc(value)}" ${type === 'number' ? 'min="0"' : ''}></div>`;
}

function readFieldDialog(): SignFields {
  const value = (id: string) => document.querySelector<HTMLInputElement>(`#field-${id}`)?.value.trim() ?? '';
  const count = (id: string): number | null => {
    const raw = value(id);
    if (raw === '') return null;
    if (raw === '零') return 0;
    const parsed = Number(raw);
    return Number.isFinite(parsed) && parsed >= 0 ? Math.floor(parsed) : null;
  };
  const flightNo = normalizeFlightNo(value('flightNo'));
  return {
    airline: value('airline'),
    flightDate: normalizeDate(value('flightDate')),
    flightNo,
    aircraftNo: normalizeAircraftNo(value('aircraftNo')),
    gate: value('gate'),
    baggageCount: count('baggageCount'),
    staffCount: count('staffCount'),
    securityStaff: value('securityStaff').split(/[、，,;；\s]+/).filter(Boolean),
    groundStaff: value('groundStaff'),
    carrierRep: value('carrierRep'),
    remark: value('remark'),
  };
}

async function saveFieldDialog(task: Task): Promise<void> {
  const before = { ...task.fields };
  const corrected = readFieldDialog();
  const changed = changedRecognitionFields(before, corrected);
  task.fields = corrected;
  task.boxNote = corrected.baggageCount === 0 ? '' : task.boxNote;
  task.checkResult = corrected.baggageCount === 0 ? '未开包检查' : task.checkResult;
  task.startCheckTime = corrected.baggageCount === 0 ? null : task.startCheckTime;
  task.manualFields = Array.from(new Set([...task.manualFields, ...changed]));
  task.recognitionStatus = 'recognized';
  if (changed.length) {
    const original = await getMeta<SignFields>(`ocr_original:${task.id}`) ?? before;
    const signPhotos = (await listPhotos(task.id)).filter((photo) => photo.kind === 'sign');
    const sample: CorrectionSample = {
      id: `corr_${Date.now()}_${Math.random().toString(36).slice(2, 7)}`,
      taskId: task.id,
      photoId: signPhotos.at(-1)?.id ?? '',
      original,
      corrected,
      changedFields: changed,
      operatorId: session?.user.id ?? null,
      createdAt: Date.now(),
      status: 'pending',
      uploaded: false,
    };
    await putCorrection(sample);
  }
  await updateTask(task);
  closeDialog();
  toast(changed.length ? '字段已保存，并加入模型纠错样本队列' : '字段已保存');
}

function editTimeDialog(task: Task, kind: string): void {
  const base = kind === '通知'
    ? task.notifyTime ?? Date.now()
    : kind === '到场'
      ? task.arriveTime ?? task.notifyTime ?? Date.now()
      : kind === '开始'
        ? task.startCheckTime ?? task.arriveTime ?? Date.now()
        : kind === '完毕'
          ? task.endCheckTime ?? task.leaveTime ?? Date.now()
          : task.leaveTime ?? task.notifyTime ?? Date.now();
  const date = new Date(base);
  const value = `${String(date.getHours()).padStart(2, '0')}:${String(date.getMinutes()).padStart(2, '0')}`;
  openDialog(`<h2>修改${kind}时间</h2><label>选择时间</label><input id="time-edit-value" type="time" value="${value}"><div class="row" style="margin-top:14px"><button class="ghost grow" data-action="close-dialog">取消</button><button class="primary grow" data-action="save-time" data-kind="${kind}">保存</button></div>`);
}

function applyTime(task: Task, kind: string, hhmm: string): Task {
  const [hour, minute] = hhmm.split(':').map(Number);
  const reference = task.notifyTime ?? task.createdAt;
  const date = new Date(reference);
  date.setHours(hour, minute, 0, 0);
  let value = date.getTime();
  if (kind === '通知') return recordNotification({ ...task, notifyTime: null }, new Date(value));
  if (kind === '到场') return recordArrival(task, new Date(value));
  if (kind === '开始') {
    if (task.arriveTime == null) throw new Error('请先记录到场时间');
    if (value < task.arriveTime) value += 86400000;
    return { ...task, startCheckTime: value, startCheckManual: true, updatedAt: Date.now() };
  }
  if (kind === '完毕') {
    return { ...task, endCheckTime: value, checkCompleteManual: true, updatedAt: Date.now() };
  }
  const updated = recordWithdrawal(task, new Date(value));
  return { ...updated, checkCompleteManual: task.checkCompleteManual };
}

async function recordCurrentTime(task: Task, kind: string): Promise<void> {
  const prompt = `当前机位：${task.gate || task.fields.gate || '未选'}\n航班号：${task.fields.flightNo || '未识别'}\n将取手机当前时间，确定记录${kind}吗？`;
  if (!window.confirm(prompt)) return;
  try {
    if (kind === '通知') task = recordNotification(task);
    else if (kind === '到场') task = recordArrival(task);
    else task = { ...recordWithdrawal(task), submitted: true };
    await updateTask(task);
    if (kind === '到场') {
      await navigator.clipboard.writeText(buildArrivalSentence(task));
      toast('已自动复制到场短句');
    } else if (kind === '撤岗') {
      toast('已撤岗，完整单已进入管理员同步队列');
    } else {
      toast('通知时间已记录');
    }
  } catch (error) {
    toast(error instanceof Error ? error.message : String(error), true);
  }
}

function previewLedgerDialog(task: Task): void {
  const ledger = buildLedger(task);
  openDialog(`<h2>台账预览</h2><div class="arrival-sentence">${esc(ledger.text)}</div>
    ${!ledger.valid ? `<p class="muted">${esc(ledger.errors.join('、'))}</p>` : ''}
    <div class="row" style="margin-top:14px"><button class="ghost grow" data-action="close-dialog">关闭</button><button class="primary grow" data-action="copy-ledger">复制台账</button></div>`);
}

function showUserDialog(): void {
  openDialog(`<h2>新增账号</h2>
    ${inputField('user-username', '登录账号', '')}
    <div style="height:8px"></div>${inputField('user-display-name', '姓名', '')}
    <div style="height:8px"></div>${inputField('user-password', '初始密码（至少 6 位）', '')}
    <div class="row" style="margin-top:14px"><button class="ghost grow" data-action="close-dialog">取消</button><button class="primary grow" data-action="save-user">创建普通账号</button></div>`);
}

async function handleClick(target: HTMLElement): Promise<void> {
  const action = target.dataset.action;
  if (!action) return;
  if (action === 'close-dialog') {
    closeDialog();
    return;
  }
  if (action === 'nav') {
    page = target.dataset.page as Page;
    if (page === 'admin') adminLoaded = false;
    render();
    return;
  }
  if (action === 'new-task') {
    const task = createTask(session?.user.id ?? null);
    await saveTaskOffline(task);
    await reloadTasks();
    currentTaskId = task.id;
    page = 'tasks';
    render();
    return;
  }
  if (action === 'select-task') {
    currentTaskId = target.dataset.id ?? '';
    render();
    return;
  }
  const task = currentTask();
  if (!task) return;
  if (action === 'record-time') {
    await recordCurrentTime(task, target.dataset.kind ?? '');
  } else if (action === 'edit-time') {
    editTimeDialog(task, target.dataset.kind ?? '通知');
  } else if (action === 'copy-arrival') {
    await navigator.clipboard.writeText(buildArrivalSentence(task));
    toast('已复制到场短句');
  } else if (action === 'gate-step') {
    const current = Number(task.gate.match(/\d+/)?.[0] ?? 500);
    const suffix = task.gate.match(/[AB]/)?.[0] ?? '';
    const next = Math.max(500, Math.min(599, current + Number(target.dataset.step)));
    task.gate = `${next}${suffix}`;
    task.fields.gate = task.gate;
    task.manualFields = Array.from(new Set([...task.manualFields, 'gate']));
    await updateTask(task);
    if (task.arriveTime != null) {
      await navigator.clipboard.writeText(buildArrivalSentence(task));
      toast('机位已更新，到场短句已重新复制');
    }
  } else if (action === 'gate-suffix') {
    const number = task.gate.match(/\d+/)?.[0] ?? '500';
    task.gate = `${number}${target.dataset.suffix ?? ''}`;
    task.fields.gate = task.gate;
    task.manualFields = Array.from(new Set([...task.manualFields, 'gate']));
    await updateTask(task);
  } else if (action === 'gate-manual') {
    const value = window.prompt('输入机位（500–599，后缀仅无、A、B）', task.gate);
    if (value && /^5\d{2}[AB]?$/.test(value.trim().toUpperCase())) {
      task.gate = value.trim().toUpperCase();
      task.fields.gate = task.gate;
      task.manualFields = Array.from(new Set([...task.manualFields, 'gate']));
      await updateTask(task);
    } else if (value != null) toast('机位格式不正确', true);
  } else if (action === 'edit-fields') {
    editFieldDialog(task);
  } else if (action === 'save-fields') {
    await saveFieldDialog(task);
  } else if (action === 'save-time') {
    try {
      const input = document.querySelector<HTMLInputElement>('#time-edit-value');
      const updated = applyTime(task, target.dataset.kind ?? '通知', input?.value ?? '');
      await updateTask(updated);
      closeDialog();
      toast('时间已更新');
    } catch (error) {
      toast(error instanceof Error ? error.message : String(error), true);
    }
  } else if (action === 'choose-photo') {
    choosePhoto(task, (target.dataset.source as 'camera' | 'gallery') ?? 'camera', (target.dataset.kind as 'sign' | 'luggage' | 'battery') ?? 'sign');
  } else if (action === 'delete-photo') {
    const photoId = target.dataset.photoId!;
    if (window.confirm('仅从当前任务移除这张照片？原始本地备份仍保留到清理任务时。')) {
      task.photoIds = task.photoIds.filter((id) => id !== photoId);
      await updateTask(task);
    }
  } else if (action === 'preview-ledger') {
    previewLedgerDialog(task);
  } else if (action === 'copy-ledger') {
    await navigator.clipboard.writeText(buildLedger(task).text);
    toast('台账已复制');
  } else if (action === 'share-task-group') {
    try {
      toast(await shareTaskToWechat(task));
    } catch (error) {
      toast(error instanceof Error ? error.message : String(error), true);
    }
  } else if (action === 'save-task-photos') {
    try {
      await saveTaskPhotos(task);
      toast('已开始逐张保存图片，可在系统下载/相册中选择保存位置');
    } catch (error) {
      toast(error instanceof Error ? error.message : String(error), true);
    }
  } else if (action === 'export-pdf') {
    busyMessage = '正在合并今日签单 PDF…';
    render();
    try {
      const pages = await exportMergedPdf();
      toast(`合并 PDF 已生成，共 ${pages} 页`);
    } catch (error) {
      toast(error instanceof Error ? error.message : String(error), true);
    } finally {
      busyMessage = '';
      render();
    }
  } else if (action === 'benchmark-ocr') {
    busyMessage = '正在运行本机离线 OCR 性能测试…';
    render();
    try {
      await runOcrBenchmark(task);
    } catch (error) {
      toast(error instanceof Error ? error.message : String(error), true);
    } finally {
      busyMessage = '';
      render();
    }
  } else if (action === 'prepare-ocr') {
    busyMessage = '正在检查离线模型…';
    render();
    try {
      await prepareOcr();
      toast('离线 OCR 模型已缓存就绪');
    } catch (error) {
      toast(error instanceof Error ? error.message : String(error), true);
    } finally {
      busyMessage = '';
      render();
    }
  } else if (action === 'sync-now') {
    busyMessage = '正在同步…';
    render();
    try {
      const result = await syncNow();
      syncMessage = `同步完成：提交 ${result.synced} 项，更新 ${result.pulled} 单`;
      toast(syncMessage);
    } catch (error) {
      toast(error instanceof Error ? error.message : String(error), true);
    } finally {
      busyMessage = '';
      await reloadTasks();
      render();
    }
  } else if (action === 'logout') {
    await apiClient.logout();
    session = null;
    render();
  } else if (action === 'add-user') {
    showUserDialog();
  } else if (action === 'save-user') {
    try {
      const username = document.querySelector<HTMLInputElement>('#field-user-username')?.value.trim() ?? '';
      const displayName = document.querySelector<HTMLInputElement>('#field-user-display-name')?.value.trim() ?? '';
      const password = document.querySelector<HTMLInputElement>('#field-user-password')?.value ?? '';
      await apiClient.createUser({ username, password, displayName });
      closeDialog();
      adminLoaded = false;
      toast('账号已创建');
    } catch (error) {
      toast(error instanceof Error ? error.message : String(error), true);
    }
  } else if (action === 'reset-user') {
    const password = window.prompt('输入新密码（至少 6 位）');
    if (password) {
      try {
        await apiClient.updateUser(Number(target.dataset.id), { password });
        toast('密码已重置');
      } catch (error) {
        toast(error instanceof Error ? error.message : String(error), true);
      }
    }
  } else if (action === 'toggle-user') {
    try {
      await apiClient.updateUser(Number(target.dataset.id), { active: target.dataset.active !== 'true' });
      adminLoaded = false;
      render();
    } catch (error) {
      toast(error instanceof Error ? error.message : String(error), true);
    }
  } else if (action === 'delete-user') {
    if (window.confirm('确定删除这个普通账号？账号停用后不可登录，历史完整单仍保留。')) {
      try {
        await apiClient.deleteUser(Number(target.dataset.id));
        adminLoaded = false;
        render();
      } catch (error) {
        toast(error instanceof Error ? error.message : String(error), true);
      }
    }
  } else if (action === 'admin-view-task') {
    currentTaskId = target.dataset.id ?? '';
    page = 'tasks';
    render();
  } else if (action === 'review-correction') {
    try {
      await apiClient.reviewCorrection(target.dataset.id!, target.dataset.status as 'approved' | 'rejected');
      adminLoaded = false;
      render();
    } catch (error) {
      toast(error instanceof Error ? error.message : String(error), true);
    }
  } else if (action === 'create-batch') {
    try {
      const result = await apiClient.createTrainingBatch();
      toast(`已生成训练批次：${result.sampleCount} 条`);
    } catch (error) {
      toast(error instanceof Error ? error.message : String(error), true);
    }
  }
}

document.addEventListener('click', (event) => {
  const target = (event.target as HTMLElement).closest<HTMLElement>('[data-action]');
  if (target) void handleClick(target);
});

document.addEventListener('change', (event) => {
  const target = event.target as HTMLSelectElement;
  if (target.dataset.change === 'task-type') {
    const task = currentTask();
    if (!task) return;
    task.taskType = target.value;
    void updateTask(task).then(async () => {
      if (task.arriveTime != null) {
        await navigator.clipboard.writeText(buildArrivalSentence(task));
        toast('任务类型已更新，到场短句已重新复制');
      }
    });
  }
});

document.addEventListener('submit', (event) => {
  const form = event.target as HTMLFormElement;
  if (form.dataset.form !== 'login') return;
  event.preventDefault();
  void (async () => {
    busyMessage = '正在登录…';
    render();
    try {
      session = await apiClient.login(
        document.querySelector<HTMLInputElement>('#login-username')?.value.trim() ?? '',
        document.querySelector<HTMLInputElement>('#login-password')?.value ?? '',
      );
      await reloadTasks();
      syncStop?.();
      syncStop = startAutoSync((message) => {
        syncMessage = message;
        render();
      });
      void syncNow().then(reloadTasks).then(render).catch(() => undefined);
      page = 'tasks';
    } catch (error) {
      toast(error instanceof Error ? error.message : String(error), true);
    } finally {
      busyMessage = '';
      render();
    }
  })();
});

window.addEventListener('online', () => {
  online = true;
  syncMessage = '网络已恢复，正在同步离线数据';
  render();
});
window.addEventListener('offline', () => {
  online = false;
  syncMessage = '当前无网络，继续离线记录；联网后自动同步';
  render();
});

void (async () => {
  await ensureLatestWebVersion();
  const savedBenchmark = await getMeta<string>('last_ocr_benchmark');
  if (savedBenchmark) lastBenchmarkText = savedBenchmark;
  if (session) {
    try {
      await reloadTasks();
    } catch {
      syncMessage = '本机数据加载失败，请刷新页面';
    }
    syncStop = startAutoSync((message) => {
      syncMessage = message;
      render();
    });
  }
  render();
})();
