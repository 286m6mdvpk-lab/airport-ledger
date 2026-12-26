import * as ort from 'onnxruntime-web/wasm';
import type { OcrRegion } from './types';

ort.env.wasm.wasmPaths = '/ort/';
ort.env.wasm.numThreads = Math.min(2, navigator.hardwareConcurrency || 2);
ort.env.logLevel = 'error';

interface BoxCandidate {
  left: number;
  top: number;
  right: number;
  bottom: number;
  score: number;
}

let detSession: ort.InferenceSession | null = null;
let recSession: ort.InferenceSession | null = null;
let dictionary: string[] | null = null;
let loading: Promise<void> | null = null;

export function ocrBackendLabel(): string {
  return '内置 PP-OCRv5 · 浏览器离线模型';
}

export async function prepareOcr(): Promise<void> {
  if (detSession && recSession && dictionary) return;
  if (loading) return loading;
  loading = (async () => {
    const options: ort.InferenceSession.SessionOptions = {
      executionProviders: ['wasm'],
      graphOptimizationLevel: 'all',
    };
    [detSession, recSession, dictionary] = await Promise.all([
      ort.InferenceSession.create('/models/pp_ocrv5_det_mobile.onnx', options),
      ort.InferenceSession.create('/models/pp_ocrv5_rec_mobile.onnx', options),
      fetch('/models/pp_ocrv5_dict.txt', { cache: 'force-cache' })
        .then((response) => response.text())
        .then((text) => text.split(/\r?\n/)),
    ]);
  })();
  try {
    await loading;
  } finally {
    loading = null;
  }
}

function imageToCanvas(image: ImageBitmap, width: number, height: number): HTMLCanvasElement {
  const canvas = document.createElement('canvas');
  canvas.width = width;
  canvas.height = height;
  const context = canvas.getContext('2d', { willReadFrequently: true });
  if (!context) throw new Error('手机浏览器不支持 Canvas');
  context.drawImage(image, 0, 0, width, height);
  return canvas;
}

function detSize(width: number, height: number, maxSide: number): [number, number] {
  let ratio = 1;
  if (Math.max(width, height) > maxSide) ratio = maxSide / Math.max(width, height);
  const round32 = (value: number) => {
    const scaled = Math.floor(value * ratio);
    if (scaled % 32 === 0) return scaled;
    return Math.max(32, Math.floor(scaled / 32) * 32);
  };
  return [round32(width), round32(height)];
}

function fillImageTensor(
  context: CanvasRenderingContext2D,
  width: number,
  height: number,
  mode: 'det' | 'rec',
  targetWidth = width,
): Float32Array {
  const source = context.getImageData(0, 0, width, height).data;
  const tensor = new Float32Array(3 * targetWidth * height);
  const plane = targetWidth * height;
  for (let y = 0; y < height; y += 1) {
    for (let x = 0; x < width; x += 1) {
      const sourceIndex = (y * width + x) * 4;
      const targetIndex = y * targetWidth + x;
      const blue = source[sourceIndex] / 255;
      const green = source[sourceIndex + 1] / 255;
      const red = source[sourceIndex + 2] / 255;
      if (mode === 'det') {
        tensor[targetIndex] = (blue - 0.485) / 0.229;
        tensor[plane + targetIndex] = (green - 0.456) / 0.224;
        tensor[2 * plane + targetIndex] = (red - 0.406) / 0.225;
      } else {
        tensor[targetIndex] = blue * 2 - 1;
        tensor[plane + targetIndex] = green * 2 - 1;
        tensor[2 * plane + targetIndex] = red * 2 - 1;
      }
    }
  }
  return tensor;
}

function extractBoxes(
  probabilities: Float32Array,
  width: number,
  height: number,
  sourceWidth: number,
  sourceHeight: number,
): BoxCandidate[] {
  const binary = new Uint8Array(width * height);
  for (let i = 0; i < probabilities.length; i += 1) {
    if (probabilities[i] > 0.3) binary[i] = 1;
  }
  const dilated = new Uint8Array(width * height);
  for (let y = 0; y < height; y += 1) {
    for (let x = 0; x < width; x += 1) {
      if (!binary[y * width + x]) continue;
      for (let dy = 0; dy < 2; dy += 1) {
        for (let dx = 0; dx < 2; dx += 1) {
          if (x + dx < width && y + dy < height) {
            dilated[(y + dy) * width + x + dx] = 1;
          }
        }
      }
    }
  }

  const visited = new Uint8Array(width * height);
  const queueX = new Int32Array(width * height);
  const queueY = new Int32Array(width * height);
  const boxes: BoxCandidate[] = [];
  for (let index = 0; index < dilated.length; index += 1) {
    if (!dilated[index] || visited[index]) continue;
    let head = 0;
    let tail = 0;
    queueX[tail] = index % width;
    queueY[tail] = Math.floor(index / width);
    tail += 1;
    visited[index] = 1;
    let minX = width;
    let maxX = 0;
    let minY = height;
    let maxY = 0;
    let count = 0;
    let scoreSum = 0;
    while (head < tail) {
      const x = queueX[head];
      const y = queueY[head];
      head += 1;
      minX = Math.min(minX, x);
      maxX = Math.max(maxX, x);
      minY = Math.min(minY, y);
      maxY = Math.max(maxY, y);
      count += 1;
      scoreSum += probabilities[y * width + x];
      const neighbors = [[x - 1, y], [x + 1, y], [x, y - 1], [x, y + 1]];
      for (const [nx, ny] of neighbors) {
        if (nx < 0 || ny < 0 || nx >= width || ny >= height) continue;
        const next = ny * width + nx;
        if (!dilated[next] || visited[next]) continue;
        visited[next] = 1;
        queueX[tail] = nx;
        queueY[tail] = ny;
        tail += 1;
      }
    }
    if (count < 9) continue;
    const boxWidth = maxX - minX + 1;
    const boxHeight = maxY - minY + 1;
    if (boxWidth < 3 || boxHeight < 3) continue;
    const score = scoreSum / Math.max(1, count);
    if (score < 0.5) continue;
    const distance = (boxWidth * boxHeight * 1.6) / Math.max(1, 2 * (boxWidth + boxHeight));
    const left = Math.max(0, minX - distance);
    const top = Math.max(0, minY - distance);
    const right = Math.min(width - 1, maxX + distance);
    const bottom = Math.min(height - 1, maxY + distance);
    boxes.push({
      left: Math.floor((left / width) * sourceWidth),
      top: Math.floor((top / height) * sourceHeight),
      right: Math.ceil(((right + 1) / width) * sourceWidth),
      bottom: Math.ceil(((bottom + 1) / height) * sourceHeight),
      score,
    });
  }
  boxes.sort((a, b) => {
    const rowA = Math.round(a.top / 18);
    const rowB = Math.round(b.top / 18);
    return rowA === rowB ? a.left - b.left : rowA - rowB;
  });
  return boxes.filter((box) => box.right - box.left > 4 && box.bottom - box.top > 4);
}

async function detect(image: ImageBitmap, maxSideLen: number): Promise<{ boxes: BoxCandidate[]; canvas: HTMLCanvasElement }> {
  const [width, height] = detSize(image.width, image.height, maxSideLen);
  const canvas = imageToCanvas(image, width, height);
  const context = canvas.getContext('2d', { willReadFrequently: true });
  if (!context) throw new Error('无法读取图片像素');
  const tensor = fillImageTensor(context, width, height, 'det');
  const feeds: Record<string, ort.Tensor> = {
    [detSession!.inputNames[0]]: new ort.Tensor('float32', tensor, [1, 3, height, width]),
  };
  const output = await detSession!.run(feeds);
  const result = output[detSession!.outputNames[0]];
  const dimensions = result.dims as number[];
  const probabilities = result.data as Float32Array;
  return {
    boxes: extractBoxes(
      probabilities,
      dimensions[3],
      dimensions[2],
      image.width,
      image.height,
    ),
    canvas: imageToCanvas(image, image.width, image.height),
  };
}

function decodeCtc(output: ort.Tensor): { text: string; confidence: number } {
  const dims = output.dims as number[];
  const steps = dims[1];
  const classes = dims[2];
  const data = output.data as Float32Array;
  const chars = ['', ...(dictionary ?? []), ' '];
  let previous = 0;
  let sum = 0;
  let count = 0;
  let text = '';
  for (let step = 0; step < steps; step += 1) {
    let bestIndex = 0;
    let bestValue = -Infinity;
    const offset = step * classes;
    for (let index = 0; index < classes; index += 1) {
      const value = data[offset + index];
      if (value > bestValue) {
        bestValue = value;
        bestIndex = index;
      }
    }
    if (bestIndex > 0 && bestIndex !== previous) {
      text += chars[bestIndex] ?? '';
      sum += bestValue;
      count += 1;
    }
    previous = bestIndex;
  }
  return { text, confidence: count ? sum / count : 0 };
}

async function recognizeCrop(
  canvas: HTMLCanvasElement,
  box: BoxCandidate,
): Promise<OcrRegion | null> {
  const cropWidth = Math.max(1, box.right - box.left);
  const cropHeight = Math.max(1, box.bottom - box.top);
  const ratio = cropWidth / cropHeight;
  const targetWidth = Math.min(3200, Math.max(320, Math.round(48 * ratio)));
  const crop = document.createElement('canvas');
  crop.width = targetWidth;
  crop.height = 48;
  const context = crop.getContext('2d', { willReadFrequently: true });
  if (!context) return null;
  context.fillStyle = '#000';
  context.fillRect(0, 0, targetWidth, 48);
  const drawWidth = Math.min(targetWidth, Math.max(1, Math.ceil(48 * ratio)));
  context.drawImage(
    canvas,
    box.left,
    box.top,
    cropWidth,
    cropHeight,
    0,
    0,
    drawWidth,
    48,
  );
  const tensor = fillImageTensor(context, drawWidth, 48, 'rec', targetWidth);
  const feeds: Record<string, ort.Tensor> = {
    [recSession!.inputNames[0]]: new ort.Tensor('float32', tensor, [1, 3, 48, targetWidth]),
  };
  const output = await recSession!.run(feeds);
  const decoded = decodeCtc(output[recSession!.outputNames[0]]);
  if (!decoded.text.trim()) return null;
  return {
    text: decoded.text,
    confidence: decoded.confidence,
    points: [
      [box.left, box.top],
      [box.right, box.top],
      [box.right, box.bottom],
      [box.left, box.bottom],
    ],
  };
}

export async function rotateBlob(blob: Blob, degrees: number): Promise<Blob> {
  const bitmap = await createImageBitmap(blob);
  const normalized = ((degrees % 360) + 360) % 360;
  const swap = normalized === 90 || normalized === 270;
  const canvas = document.createElement('canvas');
  canvas.width = swap ? bitmap.height : bitmap.width;
  canvas.height = swap ? bitmap.width : bitmap.height;
  const context = canvas.getContext('2d');
  if (!context) throw new Error('浏览器无法旋转照片');
  context.translate(canvas.width / 2, canvas.height / 2);
  context.rotate((normalized * Math.PI) / 180);
  context.drawImage(bitmap, -bitmap.width / 2, -bitmap.height / 2);
  return new Promise((resolve, reject) => {
    canvas.toBlob(
      (result) => result ? resolve(result) : reject(new Error('照片旋转失败')),
      'image/jpeg',
      0.9,
    );
  });
}

export async function recognize(
  source: Blob,
  maxSideLen = 960,
  timeoutMs = 8000,
): Promise<OcrRegion[]> {
  const started = performance.now();
  await prepareOcr();
  const bitmap = await createImageBitmap(source);
  const { boxes, canvas } = await detect(bitmap, maxSideLen);
  const regions: OcrRegion[] = [];
  for (const box of boxes.slice(0, 120)) {
    if (performance.now() - started >= timeoutMs) break;
    const region = await recognizeCrop(canvas, box);
    if (region && region.confidence >= 0.38) regions.push(region);
  }
  return regions;
}
