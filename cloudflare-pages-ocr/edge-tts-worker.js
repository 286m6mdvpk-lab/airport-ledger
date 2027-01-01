// Cloudflare-native adaptation of the MIT-licensed node-edge-tts protocol
// client. It keeps the Microsoft Edge neural voice protocol while replacing
// Node's `ws` transport with the Workers fetch/WebSocket API.
import { createHash } from "node:crypto";
import { Buffer } from "node:buffer";

const CHROMIUM_FULL_VERSION = "143.0.3650.75";
export const SEC_MS_GEC_VERSION = `2-${CHROMIUM_FULL_VERSION}`;
export const TRUSTED_CLIENT_TOKEN = "6A5AA1D4EAFF4E9FB37E23D68491D6F4";
const WINDOWS_FILE_TIME_EPOCH = 11644473600n;

const PREFIX = Buffer.from(
  [
    "Q29weXJpZ2h0IChDKSBNaWNyb3NvZnQg",
    "Q29ycG9yYXRpb24uIEFsbCByaWdodHMgcmVzZXJ2ZWQu",
  ].join(""),
  "base64",
);
const COEFFICIENTS = [
  [0xe82e91b1, 0xb32700d0],
  [0x44de24c6, 0x88dff51d],
  [0x3beb65bc, 0x29514038],
  [0xc89c5933, 0xb328cbdf],
  [0x8d1ec211, 0xd405b4d5],
  [0x314ef5d5, 0x26e55f3c],
  [0xe92491b1, 0x607801c6],
  [0xf0a5b9d5, 0x82b2c1fb],
  [0x06064cf3, 0xfa51a3da],
  [0xda79fa60, 0x207cc464],
  [0xbed20560, 0x3c3c74f3],
  [0x89f9c9f8, 0xd2d14b61],
  [0x35fa38c6, 0xbb04a2c1],
  [0xcb49e3c6, 0xc5626167],
];
const mul = Math.imul;
const rol16 = (value) => ((value << 16) | (value >>> 16)) >>> 0;

function cs64Digest(data, shaDigest) {
  const keyA = (shaDigest.readUInt32LE(0) | 1) >>> 0;
  const keyB = (shaDigest.readUInt32LE(4) | 1) >>> 0;
  const factors = [
    mul(keyA, 0x82893933) >>> 0,
    mul(keyB, 0x82893933) >>> 0,
  ];
  const terms = COEFFICIENTS.map(([coefficient], index) =>
    mul(coefficient, factors[index % 2]) >>> 0,
  );
  const offsets = COEFFICIENTS.map(([, offset]) => offset);
  const padded = Buffer.alloc(Math.ceil((data.length + 1) / 8) * 8);
  padded.set(data, 1);
  for (let index = 0; index < padded.length / 4; index += 1) {
    const word = padded.readUInt32LE(index * 4);
    let term = mul(word, index % 2 === 0 ? keyA : keyB);
    let offset = mul(rol16(word), index % 2 === 0 ? 0xef0569fb : 0xc31713db);
    if (index === 0) {
      term = (term + mul(0xf2f90b1a, factors[0])) >>> 0;
      offset = (offset + 0x0b1a0000) >>> 0;
    }
    terms.push(term >>> 0);
    offsets.push(offset >>> 0);
  }
  let swapAcc = 0;
  let swapLast = 0;
  let state = 0;
  let acc = 0;
  for (let index = 0; index < terms.length; index += 2) {
    const x = terms[index];
    const y = terms[index + 1];
    let t = rol16((offsets[index] + x) >>> 0);
    let q = mul(t, 0x76f50f34);
    swapAcc += (mul(rol16(q), 0xc3efea97) + q) >>> 0;
    t = rol16((offsets[index + 1] + y) >>> 0);
    q = mul(t, 0x1881ce3c);
    swapLast = (mul(rol16(q), 0x35bd1ec9) + q) >>> 0;
    swapAcc = (swapAcc + swapLast) >>> 0;
    state = (mul(state, keyA) + x) >>> 0;
    for (const constant of [
      0xcf98b111,
      0x87085b9f,
      0x12ceb96d,
      0x257e1d83,
    ]) {
      state = mul(rol16(state), constant) >>> 0;
    }
    acc += state;
    t = (mul(state, keyB) + y) >>> 0;
    t = mul(rol16(t), 0xa27416f5) >>> 0;
    t = mul(rol16(t), 0xd38396ff) >>> 0;
    state = mul(rol16(mul(rol16(t), 0x7c932b89)), 0xbfa49f69) >>> 0;
    acc = (acc + state) >>> 0;
  }
  const result = Buffer.allocUnsafe(8);
  result.writeUInt32LE((swapLast ^ state) >>> 0, 0);
  result.writeUInt32LE((swapAcc ^ acc) >>> 0, 4);
  return result;
}

export function generateSecMsGecTokenV2(unixSeconds = Date.now() / 1000) {
  const epochSeconds = BigInt(Math.floor(unixSeconds)) + WINDOWS_FILE_TIME_EPOCH;
  const roundedSeconds = epochSeconds - (epochSeconds % 300n);
  const ticks = roundedSeconds * 10000000n;
  const data = Buffer.from(`${ticks}${TRUSTED_CLIENT_TOKEN}`, "ascii");
  const sha = createHash("sha256")
    .update(new Uint8Array(PREFIX))
    .update(new Uint8Array(data))
    .digest();
  const cs64 = cs64Digest(data, sha);
  return `${cs64.toString("hex").toUpperCase()}-${sha.toString("hex").toUpperCase()}`;
}

function escapeXml(value) {
  return String(value).replace(/[<>&"']/g, (character) => {
    switch (character) {
      case "<":
        return "&lt;";
      case ">":
        return "&gt;";
      case "&":
        return "&amp;";
      case '"':
        return "&quot;";
      case "'":
        return "&apos;";
      default:
        return character;
    }
  });
}

function randomHex(bytes = 16) {
  return Array.from(crypto.getRandomValues(new Uint8Array(bytes)), (value) =>
    value.toString(16).padStart(2, "0"),
  ).join("");
}

function concatChunks(chunks) {
  const total = chunks.reduce((sum, chunk) => sum + chunk.length, 0);
  const result = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    result.set(chunk, offset);
    offset += chunk.length;
  }
  return result;
}

export async function synthesizeEdgeSpeech({
  text,
  voice,
  lang,
  rate = "-8%",
  pitch = "-5Hz",
  volume = "+0%",
  outputFormat = "audio-24khz-48kbitrate-mono-mp3",
  timeoutMs = 15000,
}) {
  const connectionId = randomHex(16);
  const token = generateSecMsGecTokenV2();
  const url =
    "https://speech.platform.bing.com/consumer/speech/synthesize/readaloud/edge/v1" +
    `?TrustedClientToken=${TRUSTED_CLIENT_TOKEN}` +
    `&ConnectionId=${connectionId}` +
    `&Sec-MS-GEC=${token}` +
    `&Sec-MS-GEC-Version=${SEC_MS_GEC_VERSION}`;
  const response = await fetch(url, {
    headers: {
      Upgrade: "websocket",
      "Sec-WebSocket-Version": "13",
      Pragma: "no-cache",
      "Cache-Control": "no-cache",
      Origin: "chrome-extension://jdiccldimpdaibmpdkjnbmckianbfold",
      "User-Agent":
        `Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 ` +
        `(KHTML, like Gecko) Chrome/${CHROMIUM_FULL_VERSION.split(".")[0]}.0.0.0 ` +
        `Safari/537.36 Edg/${CHROMIUM_FULL_VERSION.split(".")[0]}.0.0.0`,
      "Accept-Language": "en-US,en;q=0.9",
    },
  });
  const socket = response.webSocket;
  if (response.status !== 101 || !socket) {
    throw new Error(`神经语音握手失败（HTTP ${response.status}）`);
  }
  socket.accept();
  return new Promise((resolve, reject) => {
    const audioChunks = [];
    const diagnostics = [];
    let settled = false;
    let messageChain = Promise.resolve();
    const timer = setTimeout(() => {
      if (settled) return;
      settled = true;
      try {
        socket.close(1000, "timeout");
      } catch {}
      reject(new Error("神经语音响应超时"));
    }, timeoutMs);
    const finish = (error) => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      try {
        socket.close();
      } catch {}
      if (error) {
        reject(error);
      } else if (!audioChunks.length) {
        reject(new Error(`神经语音未返回音频（${diagnostics.slice(0, 8).join(",")}）`));
      } else {
        resolve(concatChunks(audioChunks));
      }
    };
    socket.addEventListener("message", (event) => {
      messageChain = messageChain
        .then(async () => {
          const raw = event.data;
          if (typeof raw === "string") {
            diagnostics.push(`text:${raw.length}:${raw.includes("Path:turn.end") ? "end" : raw.includes("Path:audio") ? "audio" : "meta"}`);
            if (raw.includes("Path:turn.end")) finish();
            return;
          }
          let data = null;
          if (raw instanceof ArrayBuffer) {
            data = new Uint8Array(raw);
          } else if (typeof raw?.arrayBuffer === "function") {
            data = new Uint8Array(await raw.arrayBuffer());
          }
          diagnostics.push(`bin:${data?.length ?? -1}`);
          if (!data || data.length < 2) return;
          const payloadOffset = new DataView(
            data.buffer,
            data.byteOffset,
            data.byteLength,
          ).getUint16(0, false);
          if (payloadOffset + 2 > data.length) return;
          const audio = data.slice(payloadOffset + 2);
          if (audio.length) audioChunks.push(audio);
        })
        .catch((error) => finish(error));
    });
    socket.addEventListener("error", () => finish(new Error("神经语音连接失败")));
    socket.addEventListener("close", (event) => {
      if (!settled && event.code !== 1000) {
        finish(new Error(`神经语音连接提前关闭（${event.code}）`));
      }
    });
    const requestId = randomHex(16);
    socket.send(
      "Content-Type:application/json; charset=utf-8\r\nPath:speech.config\r\n\r\n" +
        JSON.stringify({
          context: {
            synthesis: {
              audio: {
                metadataoptions: {
                  sentenceBoundaryEnabled: "false",
                  wordBoundaryEnabled: "false",
                },
                outputFormat,
              },
            },
          },
        }),
    );
    socket.send(
      `X-RequestId:${requestId}\r\n` +
        "Content-Type:application/ssml+xml\r\nPath:ssml\r\n\r\n" +
        `<speak version="1.0" xmlns="http://www.w3.org/2001/10/synthesis" ` +
        `xmlns:mstts="https://www.w3.org/2001/mstts" xml:lang="${lang}">` +
        `<voice name="${voice}"><prosody rate="${rate}" pitch="${pitch}" volume="${volume}">` +
        `${escapeXml(text)}</prosody></voice></speak>`,
    );
  });
}
