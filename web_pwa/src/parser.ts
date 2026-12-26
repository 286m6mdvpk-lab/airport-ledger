import {
  normalizeAircraftNo,
  normalizeDate,
  normalizeFlightNo,
} from './ledger';
import type { OcrRegion, SignFields } from './types';
import { EMPTY_FIELDS } from './types';

const AIRLINES: Record<string, string> = {
  CA: '中国国际航空',
  CZ: '中国南方航空',
  MU: '中国东方航空',
  FM: '上海航空',
  KN: '中国联合航空',
  HU: '海南航空',
  ZH: '深圳航空',
  MF: '厦门航空',
  SC: '山东航空',
  '3U': '四川航空',
  '9C': '春秋航空',
  HO: '吉祥航空',
  BK: '奥凯航空',
  JD: '首都航空',
  PN: '西部航空',
  EU: '成都航空',
  G5: '华夏航空',
  KY: '昆明航空',
  AQ: '九元航空',
  TV: '西藏航空',
  A6: '湖南航空',
};

function compact(value: string): string {
  return value.replace(/\s+/g, '').replace(/[—−]/g, '-');
}

function findFlightNo(text: string): string {
  const match = text.match(/(?:CA|CZ|MU|FM|KN|HU|ZH|MF|SC|3U|9C|HO|BK|JD|PN|EU|G5|KY|AQ|TV|A6)\d{3,4}/);
  return match ? normalizeFlightNo(match[0]) : '';
}

function findAircraftNo(text: string): string {
  const match = text.match(/B[-—−]?[A-Z0-9]{4}/);
  return match ? normalizeAircraftNo(match[0]) : '';
}

function findGate(text: string): string {
  const match = text.match(/(?:登机口|机位|前往)?(5\d{2}[AB]?)/);
  return match?.[1] ?? '';
}

function findDate(text: string): string {
  const match = text.match(/20\d{2}\D{0,2}\d{1,2}\D{0,2}\d{1,2}/);
  return match ? normalizeDate(match[0]) : '';
}

function cleanName(value: string): string {
  return value
    .replace(/承运方|服务方|检查人|航班号|机号|签字日期|备注/g, '')
    .replace(/[A-Z0-9]{5,}/g, '')
    .replace(/[^\u4e00-\u9fff、，,·]/g, '')
    .trim();
}

function splitNames(value: string): string[] {
  return cleanName(value)
    .split(/[、，,;；\s]+/)
    .map((item) => item.trim())
    .filter((item) => item.length >= 2 && item.length <= 5);
}

function extractCounts(lines: string[]): { baggage: number | null; staff: number | null } {
  const numericIndexes = lines
    .map((line, index) => ({ line: compact(line), index }))
    .filter((item) => /^\d{1,2}$/.test(item.line));
  if (numericIndexes.length >= 2) {
    return {
      baggage: Number(numericIndexes[0].line),
      staff: Number(numericIndexes[1].line),
    };
  }
  const joined = lines.map(compact).join(' ');
  const pair = joined.match(/(?:件数|服务行李)[^\d]{0,8}(\d{1,2})[^\d]{0,8}(\d{1,2})/);
  if (pair) return { baggage: Number(pair[1]), staff: Number(pair[2]) };
  return { baggage: null, staff: null };
}

function extractNames(lines: string[]): Pick<SignFields, 'securityStaff' | 'groundStaff' | 'carrierRep'> {
  const securityIndexes = lines
    .map((line, index) => compact(line).includes('服务方工作人员签字') ? index : -1)
    .filter((index) => index >= 0);
  const carrierIndexes = lines
    .map((line, index) => compact(line).includes('承运方代表签字') ? index : -1)
    .filter((index) => index >= 0);
  const between = (start: number, end: number) => lines.slice(start + 1, end).join(' ');

  let security: string[] = [];
  let ground = '';
  if (securityIndexes.length >= 2) {
    security = splitNames(between(securityIndexes[0], securityIndexes[1]));
    const nextBoundary = carrierIndexes.find((index) => index > securityIndexes[1]) ?? Math.min(lines.length, securityIndexes[1] + 3);
    ground = cleanName(between(securityIndexes[1], nextBoundary)).slice(0, 20);
  }
  let carrier = '';
  if (carrierIndexes.length > 0) {
    carrier = cleanName(lines.slice(carrierIndexes[0] + 1, carrierIndexes[0] + 3).join(' ')).slice(0, 12);
  }
  return { securityStaff: security, groundStaff: ground, carrierRep: carrier };
}

export interface ParseResult {
  fields: SignFields;
  usable: boolean;
  matchedCount: number;
  confidence: number;
}

export function parseRegions(regions: OcrRegion[]): ParseResult {
  const lines = regions
    .filter((region) => region.confidence >= 0.38)
    .map((region) => region.text.replace(/\s+/g, ' ').trim())
    .filter(Boolean);
  const text = compact(lines.join(' ')).toUpperCase();
  const flightNo = findFlightNo(text);
  const aircraftNo = findAircraftNo(text);
  const gate = findGate(text);
  const flightDate = findDate(text);
  const counts = extractCounts(lines);
  const names = extractNames(lines);
  const fields: SignFields = {
    ...EMPTY_FIELDS,
    airline: AIRLINES[flightNo.slice(0, 2)] ?? '',
    flightDate,
    flightNo,
    aircraftNo,
    gate,
    baggageCount: counts.baggage,
    staffCount: counts.staff,
    ...names,
  };
  const matchedCount = [
    fields.flightNo,
    fields.aircraftNo,
    fields.gate,
    fields.flightDate,
    fields.baggageCount,
    fields.staffCount,
    fields.securityStaff.length ? '1' : '',
    fields.carrierRep,
  ].filter(Boolean).length;
  return {
    fields,
    usable: matchedCount >= 3,
    matchedCount,
    confidence: regions.length ? regions.reduce((sum, item) => sum + item.confidence, 0) / regions.length : 0,
  };
}
