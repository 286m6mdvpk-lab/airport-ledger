import type { SignFields, Task } from './types';

export const RECOGNITION_FIELDS: Array<keyof SignFields> = [
  'airline',
  'flightDate',
  'flightNo',
  'aircraftNo',
  'gate',
  'baggageCount',
  'staffCount',
  'securityStaff',
  'groundStaff',
  'carrierRep',
  'remark',
];

export function formatHHmm(millis: number | null): string {
  if (millis == null) return '--';
  const date = new Date(millis);
  return `${String(date.getHours()).padStart(2, '0')}${String(date.getMinutes()).padStart(2, '0')}`;
}

export function displayTime(millis: number | null): string {
  if (millis == null) return '--';
  const date = new Date(millis);
  return `${String(date.getHours()).padStart(2, '0')}:${String(date.getMinutes()).padStart(2, '0')}`;
}

export function normalizeFlightNo(value: string): string {
  return value.replace(/\s+/g, '').toUpperCase();
}

export function isValidFlightNo(value: string): boolean {
  return /^[A-Z0-9]{2}\d{3,4}$/.test(normalizeFlightNo(value));
}

export function normalizeAircraftNo(value: string): string {
  let normalized = value.trim().toUpperCase().replace(/[—−]/g, '-').replace(/\s+/g, '');
  if (!normalized) return '';
  if (normalized.startsWith('8-')) normalized = `B-${normalized.slice(2)}`;
  if (normalized.startsWith('B') && !normalized.startsWith('B-')) {
    normalized = `B-${normalized.slice(1)}`;
  }
  return normalized;
}

export function normalizeDate(value: string): string {
  const match = value.match(/(\d{4})\D+(\d{1,2})\D+(\d{1,2})/);
  if (!match) return value.trim();
  return `${match[1]}.${String(Number(match[2])).padStart(2, '0')}.${String(Number(match[3])).padStart(2, '0')}`;
}

export function isNoServiceAirline(fields: SignFields): boolean {
  const airline = fields.airline.replace(/\s+/g, '');
  const prefix = fields.flightNo.slice(0, 2);
  return ['深圳航空', '深航', '南方航空', '南航'].includes(airline) || ['ZH', 'CZ'].includes(prefix);
}

export function includeServiceLine(task: Task, policy: 'automatic' | 'include' | 'exclude' = 'automatic'): boolean {
  if (policy === 'include') return true;
  if (policy === 'exclude') return false;
  return !isNoServiceAirline(task.fields) && task.fields.groundStaff.trim().length > 0;
}

export function buildArrivalSentence(task: Task): string {
  const notify = new Date(task.notifyTime ?? task.createdAt);
  const arrive = new Date(task.arriveTime ?? task.createdAt);
  return `${notify.getFullYear()}年${notify.getMonth() + 1}月${notify.getDate()}日${formatHHmm(task.notifyTime)}时接调度通知，前往${task.gate || task.fields.gate}登机口进行${task.taskType}，${formatHHmm(task.arriveTime)}时到达现场。`;
}

function validation(task: Task): string[] {
  const errors: string[] = [];
  if (task.notifyTime == null) errors.push('缺少通知时间');
  if (task.arriveTime == null) errors.push('缺少到岗时间');
  if (task.leaveTime == null) errors.push('缺少撤岗时间');
  if (task.arriveTime != null && task.notifyTime != null && task.arriveTime < task.notifyTime) {
    errors.push('到岗时间不能早于通知时间');
  }
  const noLuggage = task.fields.baggageCount === 0;
  if (!noLuggage) {
    if (task.startCheckTime == null) errors.push('缺少开始检查时间');
    if (task.endCheckTime == null) errors.push('缺少检查完毕时间');
  }
  return errors;
}

export function buildLedger(task: Task): { text: string; valid: boolean; errors: string[] } {
  const errors = validation(task);
  const notify = new Date(task.notifyTime ?? task.createdAt);
  const fields = task.fields;
  const noLuggage = fields.baggageCount === 0;
  const head = `${notify.getFullYear()}年${notify.getMonth() + 1}月${notify.getDate()}日${formatHHmm(task.notifyTime)}时接调度通知，前往${task.gate || fields.gate}登机口进行${task.taskType}，${formatHHmm(task.arriveTime)}时到达现场。`;
  let body: string;
  if (noLuggage) {
    body = `${head}未开包检查，${formatHHmm(task.leaveTime)}时撤岗。`;
  } else {
    const count = fields.baggageCount == null ? '' : String(fields.baggageCount);
    body = `${head}${formatHHmm(task.startCheckTime)}时开始检查，共检查开箱${count}件${task.boxNote}，${task.checkResult}，${formatHHmm(task.endCheckTime)}时开箱检查完毕，${formatHHmm(task.leaveTime)}时撤岗。`;
  }
  const lines = [
    body,
    '',
    `检查人：${fields.securityStaff.join('、')}`,
    `航班号：${fields.flightNo}`,
    `机号：${fields.aircraftNo}`,
    `承运方：${fields.carrierRep}`,
  ];
  if (includeServiceLine(task)) lines.push(`服务方：${fields.groundStaff}`);
  return { text: lines.join('\n'), valid: errors.length === 0, errors };
}

export function recordNotification(task: Task, when = new Date()): Task {
  const updated = task.notifyTime ?? when.getTime();
  return {
    ...task,
    notifyTime: updated,
    status: task.leaveTime != null ? '已撤岗' : task.arriveTime != null ? '已到岗' : '已接通知',
    updatedAt: Date.now(),
  };
}

export function recordArrival(task: Task, when = new Date()): Task {
  if (task.notifyTime == null) throw new Error('请先记录通知时间');
  let arrive = when.getTime();
  if (arrive < task.notifyTime) arrive += 24 * 60 * 60 * 1000;
  const startCheck = task.startCheckManual && task.startCheckTime != null
    ? Math.max(task.startCheckTime, arrive)
    : arrive + 120000;
  return {
    ...task,
    arriveTime: arrive,
    startCheckTime: startCheck,
    status: '已到岗',
    updatedAt: Date.now(),
  };
}

export function recordWithdrawal(task: Task, when = new Date()): Task {
  if (task.startCheckTime == null) throw new Error('请先记录到岗时间');
  let leave = when.getTime();
  if (task.notifyTime != null && leave < task.notifyTime) leave += 24 * 60 * 60 * 1000;
  const defaultEnd = leave - 120000;
  if (defaultEnd < task.startCheckTime) throw new Error('撤岗前提前量不能早于开始检查时间');
  const endCheck = task.checkCompleteManual && task.endCheckTime != null
    ? task.endCheckTime
    : defaultEnd;
  return {
    ...task,
    leaveTime: leave,
    endCheckTime: task.fields.baggageCount === 0 ? null : endCheck,
    status: '已撤岗',
    updatedAt: Date.now(),
  };
}

export function changedRecognitionFields(original: SignFields, corrected: SignFields): string[] {
  const changed: string[] = [];
  for (const key of RECOGNITION_FIELDS) {
    if (JSON.stringify(original[key]) !== JSON.stringify(corrected[key])) changed.push(key);
  }
  return changed;
}

export function mergeRecognizedFields(
  current: SignFields,
  recognized: SignFields,
  manualFields: string[],
  preserveManual: boolean,
): SignFields {
  const next = { ...current };
  for (const key of RECOGNITION_FIELDS) {
    if (preserveManual && manualFields.includes(key)) continue;
    (next as Record<string, unknown>)[key] = recognized[key];
  }
  return next;
}
