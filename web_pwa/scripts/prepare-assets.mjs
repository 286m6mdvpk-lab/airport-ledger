import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const projectRoot = path.resolve(root, '..');
const modelSource = path.join(projectRoot, 'assets', 'models');
const modelTarget = path.join(root, 'public', 'models');
const ortSource = path.join(root, 'node_modules', 'onnxruntime-web', 'dist');
const ortTarget = path.join(root, 'public', 'ort');

fs.mkdirSync(modelTarget, { recursive: true });
fs.mkdirSync(ortTarget, { recursive: true });

for (const name of [
  'pp_ocrv5_det_mobile.onnx',
  'pp_ocrv5_rec_mobile.onnx',
  'pp_ocrv5_dict.txt',
]) {
  fs.copyFileSync(path.join(modelSource, name), path.join(modelTarget, name));
}

for (const name of [
  'ort-wasm-simd-threaded.wasm',
  'ort-wasm-simd-threaded.mjs',
]) {
  fs.copyFileSync(path.join(ortSource, name), path.join(ortTarget, name));
}
for (const name of [
  'ort-wasm-simd-threaded.jsep.wasm',
  'ort-wasm-simd-threaded.jsep.mjs',
]) {
  fs.rmSync(path.join(ortTarget, name), { force: true });
}

console.log('已同步 PP-OCRv5 模型和浏览器推理运行库。');
