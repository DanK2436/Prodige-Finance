import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import zlib from 'node:zlib';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(__dirname, '../..');
const OUT_ICONS = path.join(ROOT, 'packaging', 'icons');
fs.mkdirSync(OUT_ICONS, { recursive: true });

function hexToRgb(hex) {
  const clean = hex.replace('#', '');
  return [
    parseInt(clean.slice(0, 2), 16),
    parseInt(clean.slice(2, 4), 16),
    parseInt(clean.slice(4, 6), 16),
  ];
}

function insideRoundedRect(x, y, rx, ry, rw, rh, rad) {
  if (x < rx || x > rx + rw || y < ry || y > ry + rh) return false;
  const cx = x < rx + rad ? rx + rad : x > rx + rw - rad ? rx + rw - rad : x;
  const cy = y < ry + rad ? ry + rad : y > ry + rh - rad ? ry + rh - rad : y;
  const dx = x - cx;
  const dy = y - cy;
  return dx * dx + dy * dy <= rad * rad;
}

/**
 * Échantillonne le logo officiel Prodige Finance (coordonnées 120x120) en RGBA.
 */
function renderLogoPixel(nx, ny, variant = 'client') {
  const bgHex = variant === 'admin' ? '#042C24' : '#F2F5F1';
  const pHex = variant === 'admin' ? '#FFFFFF' : '#042C24';
  const cutoutHex = bgHex;

  if (!insideRoundedRect(nx, ny, 6, 6, 108, 108, 26)) {
    return [0, 0, 0, 0];
  }

  let color = hexToRgb(bgHex);

  // Monogramme P géométrique
  const inStem = nx >= 36 && nx <= 52 && ny >= 28 && ny <= 92;
  const inTopBand = nx >= 36 && nx <= 70 && ny >= 28 && ny <= 79;
  const dxBow = nx - 70;
  const dyBow = ny - 53.5;
  const inRightArc = nx >= 70 && (dxBow * dxBow) / (30 * 30) + (dyBow * dyBow) / (25.5 * 25.5) <= 1;

  if (inStem || inTopBand || inRightArc) {
    color = hexToRgb(pHex);
  }

  // Évidement intérieur du P
  const inHoleRect = nx >= 52 && nx <= 68 && ny >= 43 && ny <= 64;
  const dxHole = nx - 68;
  const dyHole = ny - 53.5;
  const inHoleArc = nx >= 68 && (dxHole * dxHole) / (15.5 * 15.5) + (dyHole * dyHole) / (10.5 * 10.5) <= 1;
  if (inHoleRect || inHoleArc) {
    color = hexToRgb(cutoutHex);
  }

  // 3 barres de croissance (#5CB84C, #08852E, #046820)
  if (insideRoundedRect(nx, ny, 20, 72, 12, 20, 3)) {
    color = hexToRgb('#5CB84C');
  } else if (insideRoundedRect(nx, ny, 36, 58, 12, 34, 3)) {
    color = hexToRgb('#08852E');
  } else if (insideRoundedRect(nx, ny, 52, 44, 12, 48, 3)) {
    color = hexToRgb('#046820');
  }

  // Badge doré discret en bas à droite pour l'icône Admin
  if (variant === 'admin') {
    const bx = nx - 92;
    const by = ny - 92;
    if (bx * bx + by * by <= 13 * 13) {
      color = hexToRgb('#F59E0B');
    }
    if (bx * bx + by * by <= 6 * 6) {
      color = hexToRgb('#042C24');
    }
  }

  return [color[0], color[1], color[2], 255];
}

function rasterizeRgba(size, variant) {
  const buf = Buffer.alloc(size * size * 4);
  const subs = 2; // anti-aliasing 2x2
  for (let py = 0; py < size; py++) {
    for (let px = 0; px < size; px++) {
      let r = 0;
      let g = 0;
      let b = 0;
      let a = 0;
      for (let sy = 0; sy < subs; sy++) {
        for (let sx = 0; sx < subs; sx++) {
          const nx = ((px + (sx + 0.5) / subs) / size) * 120;
          const ny = ((py + (sy + 0.5) / subs) / size) * 120;
          const [pr, pg, pb, pa] = renderLogoPixel(nx, ny, variant);
          r += pr;
          g += pg;
          b += pb;
          a += pa;
        }
      }
      const idx = (py * size + px) * 4;
      buf[idx] = Math.round(r / 4);
      buf[idx + 1] = Math.round(g / 4);
      buf[idx + 2] = Math.round(b / 4);
      buf[idx + 3] = Math.round(a / 4);
    }
  }
  return buf;
}

const CRC_TABLE = (() => {
  const t = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) {
      c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    }
    t[n] = c >>> 0;
  }
  return t;
})();

function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) {
    c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  }
  return (c ^ 0xffffffff) >>> 0;
}

function makeChunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const typeBuf = Buffer.from(type, 'ascii');
  const crcBuf = Buffer.alloc(4);
  crcBuf.writeUInt32BE(crc32(Buffer.concat([typeBuf, data])), 0);
  return Buffer.concat([len, typeBuf, data, crcBuf]);
}

function encodePng(size, rgba) {
  const sig = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(size, 0);
  ihdr.writeUInt32BE(size, 4);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 6; // RGBA
  ihdr[10] = 0;
  ihdr[11] = 0;
  ihdr[12] = 0;

  const stride = size * 4 + 1;
  const raw = Buffer.alloc(stride * size);
  for (let y = 0; y < size; y++) {
    raw[y * stride] = 0; // filter None
    rgba.copy(raw, y * stride + 1, y * size * 4, (y + 1) * size * 4);
  }
  const idat = zlib.deflateSync(raw, { level: 9 });
  return Buffer.concat([sig, makeChunk('IHDR', ihdr), makeChunk('IDAT', idat), makeChunk('IEND', Buffer.alloc(0))]);
}

function buildIco(pngEntries) {
  // Format ICO moderne avec images PNG embarquées (supporté Windows Vista/10/11 & Inno Setup)
  const count = pngEntries.length;
  const header = Buffer.alloc(6);
  header.writeUInt16LE(0, 0);
  header.writeUInt16LE(1, 2);
  header.writeUInt16LE(count, 4);

  const dir = Buffer.alloc(count * 16);
  let offset = 6 + count * 16;

  for (let i = 0; i < count; i++) {
    const { size, png } = pngEntries[i];
    const entryOff = i * 16;
    dir[entryOff] = size >= 256 ? 0 : size;
    dir[entryOff + 1] = size >= 256 ? 0 : size;
    dir[entryOff + 2] = 0;
    dir[entryOff + 3] = 0;
    dir.writeUInt16LE(1, entryOff + 4);
    dir.writeUInt16LE(32, entryOff + 6);
    dir.writeUInt32LE(png.length, entryOff + 8);
    dir.writeUInt32LE(offset, entryOff + 12);
    offset += png.length;
  }

  return Buffer.concat([header, dir, ...pngEntries.map((e) => e.png)]);
}

for (const variant of ['client', 'admin']) {
  const prefix = variant === 'client' ? 'app' : 'admin';
  const icoSizes = [16, 32, 48, 64, 256];
  const entries = icoSizes.map((s) => ({ size: s, png: encodePng(s, rasterizeRgba(s, variant)) }));
  fs.writeFileSync(path.join(OUT_ICONS, `${prefix}_icon.ico`), buildIco(entries));

  const png512 = encodePng(512, rasterizeRgba(512, variant));
  fs.writeFileSync(path.join(OUT_ICONS, `${prefix}_icon_512.png`), png512);

  // Tailles standard Android mipmap
  const androidDensities = {
    'mipmap-mdpi': 48,
    'mipmap-hdpi': 72,
    'mipmap-xhdpi': 96,
    'mipmap-xxhdpi': 144,
    'mipmap-xxxhdpi': 192,
  };
  for (const [folder, dim] of Object.entries(androidDensities)) {
    const dir = path.join(OUT_ICONS, 'android', variant, folder);
    fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(path.join(dir, 'ic_launcher.png'), encodePng(dim, rasterizeRgba(dim, variant)));
  }
}

console.log('Brand icons generated in', OUT_ICONS);
