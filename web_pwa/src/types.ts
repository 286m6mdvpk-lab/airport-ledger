export type Role = 'admin' | 'staff';

export interface User {
  id: number;
  username: string;
  displayName: string;
  role: Role;
  active: boolean;
}

export interface SignFields {
  airline: string;
  flightDate: string;
  flightNo: string;
  aircraftNo: string;
  gate: string;
  baggageCount: number | null;
  staffCount: number | null;
  securityStaff: string[];
  groundStaff: string;
  carrierRep: string;
  remark: string;
}

export interface Task {
  id: string;
  ownerId: number | null;
  status: string;
  gate: string;
  taskType: string;
  notifyTime: number | null;
  arriveTime: number | null;
  startCheckTime: number | null;
  endCheckTime: number | null;
  leaveTime: number | null;
  startCheckManual: boolean;
  checkCompleteManual: boolean;
  fields: SignFields;
  boxNote: string;
  checkResult: string;
  batteryItems: Array<{ name: string; quantity: number; unit: string }>;
  manualFields: string[];
  recognitionStatus: 'idle' | 'pending' | 'recognizing' | 'recognized';
  recognitionError: string;
  photoIds: string[];
  sentToGroup: boolean;
  submitted: boolean;
  createdAt: number;
  updatedAt: number;
}

export interface LocalPhoto {
  id: string;
  taskId: string;
  kind: 'sign' | 'luggage' | 'battery';
  blob: Blob;
  createdAt: number;
}

export interface CorrectionSample {
  id: string;
  taskId: string;
  photoId: string;
  original: SignFields;
  corrected: SignFields;
  changedFields: string[];
  operatorId: number | null;
  createdAt: number;
  status: 'pending' | 'approved' | 'rejected';
  uploaded: boolean;
}

export interface OcrRegion {
  text: string;
  confidence: number;
  points: Array<[number, number]>;
}

export interface AuthSession {
  token: string;
  user: User;
}

export const EMPTY_FIELDS: SignFields = {
  airline: '',
  flightDate: '',
  flightNo: '',
  aircraftNo: '',
  gate: '',
  baggageCount: null,
  staffCount: null,
  securityStaff: [],
  groundStaff: '',
  carrierRep: '',
  remark: '',
};

export function createTask(ownerId: number | null): Task {
  const now = Date.now();
  return {
    id: `task_${now}_${Math.random().toString(36).slice(2, 8)}`,
    ownerId,
    status: '待通知',
    gate: '',
    taskType: '溢出行李安检',
    notifyTime: null,
    arriveTime: null,
    startCheckTime: null,
    endCheckTime: null,
    leaveTime: null,
    startCheckManual: false,
    checkCompleteManual: false,
    fields: { ...EMPTY_FIELDS },
    boxNote: '',
    checkResult: '未检查出锂电池设备（含锂电池设备）',
    batteryItems: [],
    manualFields: [],
    recognitionStatus: 'idle',
    recognitionError: '',
    photoIds: [],
    sentToGroup: false,
    submitted: false,
    createdAt: now,
    updatedAt: now,
  };
}
