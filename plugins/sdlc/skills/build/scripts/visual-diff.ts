#!/usr/bin/env node
import fs from 'node:fs';
import { createRequire } from 'node:module';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import zlib from 'node:zlib';

interface DecodedPng {
  width: number;
  height: number;
  rgba: Buffer;
}

type DiffSeverity = 'PASS' | 'P2' | 'P1' | 'P0';

interface DiffResult {
  severity: DiffSeverity;
  reason?: string;
  baselineSize: string;
  actualSize: string;
  diffPixels: number;
  totalPixels: number;
  diffRatio: number;
  heatmap?: string | null;
}

const PNG_FORMAT_HINT = 'The diff reads only 8-bit non-interlaced RGB and RGBA PNG files. Convert the file first, for example with `magick in.png -depth 8 -interlace none PNG32:out.png` or `convert in.png -depth 8 -interlace none PNG32:out.png`, or take the screenshot with the capture command.';

interface ParsedFlags {
  flags: Record<string, string>;
  pos: string[];
}

const MAX_PIXELS = 50_000_000;

const PNG_SIG = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);

function crc32(buf: Buffer): number {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) {
    c ^= buf[i];
    for (let k = 0; k < 8; k++) {
      c = (c >>> 1) ^ (0xedb88320 & -(c & 1));
    }
  }
  return (c ^ 0xffffffff) >>> 0;
}

function pngChunk(type: string, data: Buffer): Buffer {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const tag = Buffer.from(type, 'ascii');
  const body = Buffer.concat([tag, data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body), 0);
  return Buffer.concat([len, body, crc]);
}

function encodeRgbaPng(width: number, height: number, rgba: Buffer): Buffer {
  const stride = width * 4;
  const raw = Buffer.alloc((stride + 1) * height);
  for (let y = 0; y < height; y++) {
    raw[y * (stride + 1)] = 0;
    rgba.copy(raw, y * (stride + 1) + 1, y * stride, (y + 1) * stride);
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8;
  ihdr[9] = 6;
  ihdr[10] = 0;
  ihdr[11] = 0;
  ihdr[12] = 0;
  const idat = zlib.deflateSync(raw);
  return Buffer.concat([PNG_SIG, pngChunk('IHDR', ihdr), pngChunk('IDAT', idat), pngChunk('IEND', Buffer.alloc(0))]);
}

function paeth(a: number, b: number, c: number): number {
  const p = a + b - c;
  const pa = Math.abs(p - a);
  const pb = Math.abs(p - b);
  const pc = Math.abs(p - c);
  if (pa <= pb && pa <= pc) return a;
  if (pb <= pc) return b;
  return c;
}

function decodePng(filePath: string): DecodedPng {
  const buf = fs.readFileSync(filePath);
  if (buf.length < 8 || !buf.subarray(0, 8).equals(PNG_SIG)) {
    throw new Error(`Not a valid PNG: ${filePath}`);
  }
  let width = 0;
  let height = 0;
  let bitDepth = 0;
  let colorType = 0;
  let compression = 0;
  let filterMethod = 0;
  let interlace = 0;
  let hasIhdr = false;
  let hasIend = false;
  const idats: Buffer[] = [];
  let offset = 8;
  while (offset + 12 <= buf.length) {
    const len = buf.readUInt32BE(offset);
    if (offset + 12 + len > buf.length) {
      throw new Error(`Truncated PNG chunk in ${filePath}`);
    }
    const type = buf.subarray(offset + 4, offset + 8).toString('ascii');
    const data = buf.subarray(offset + 8, offset + 8 + len);
    if (crc32(buf.subarray(offset + 4, offset + 8 + len)) !== buf.readUInt32BE(offset + 8 + len)) {
      throw new Error(`Corrupt PNG chunk ${type} (CRC mismatch) in ${filePath}`);
    }
    if ((offset === 8) !== (type === 'IHDR')) {
      throw new Error(`The IHDR chunk is not the first chunk in ${filePath}`);
    }
    offset += 12 + len;
    if (type === 'IHDR') {
      if (data.length < 13) throw new Error(`Invalid IHDR chunk in ${filePath}`);
      width = data.readUInt32BE(0);
      height = data.readUInt32BE(4);
      bitDepth = data[8];
      colorType = data[9];
      compression = data[10];
      filterMethod = data[11];
      interlace = data[12];
      hasIhdr = true;
    } else if (type === 'IDAT') {
      idats.push(data);
    } else if (type === 'IEND') {
      hasIend = true;
      break;
    }
  }
  if (!hasIend) {
    throw new Error(`Missing IEND chunk in ${filePath}`);
  }
  if (!hasIhdr || width === 0 || height === 0 || width > 16384 || height > 16384) {
    throw new Error(`Invalid PNG dimensions (${width}x${height}) in ${filePath}`);
  }
  if (width * height > MAX_PIXELS) {
    throw new Error(`The PNG ${filePath} is ${width}x${height}, which is more than ${MAX_PIXELS} pixels. Capture a smaller viewport or crop the image first.`);
  }
  if (compression !== 0 || filterMethod !== 0 || interlace !== 0) {
    throw new Error(`Unsupported PNG encoding in ${filePath} (compression=${compression}, filter=${filterMethod}, interlace=${interlace}). ${PNG_FORMAT_HINT}`);
  }
  if (bitDepth !== 8 || (colorType !== 2 && colorType !== 6)) {
    throw new Error(`Unsupported PNG format in ${filePath} (bitDepth=${bitDepth}, colorType=${colorType}). ${PNG_FORMAT_HINT}`);
  }
  const bpp = colorType === 6 ? 4 : 3;
  const stride = width * bpp;
  let raw: Buffer;
  try {
    raw = zlib.inflateSync(Buffer.concat(idats), { maxOutputLength: (stride + 1) * height });
  } catch {
    throw new Error(`Invalid or oversized PNG image data in ${filePath}`);
  }
  if (raw.length < (stride + 1) * height) {
    throw new Error(`Truncated PNG image data in ${filePath}`);
  }
  const recon = Buffer.alloc(stride * height);
  let inPos = 0;
  for (let y = 0; y < height; y++) {
    const filter = raw[inPos++];
    if (filter > 4) {
      throw new Error(`Invalid PNG scanline filter (${filter}) at row ${y}`);
    }
    const rowOff = y * stride;
    const prevOff = (y - 1) * stride;
    for (let x = 0; x < stride; x++) {
      const xVal = raw[inPos++];
      const a = x >= bpp ? recon[rowOff + x - bpp] : 0;
      const b = y > 0 ? recon[prevOff + x] : 0;
      const c = x >= bpp && y > 0 ? recon[prevOff + x - bpp] : 0;
      let v = xVal;
      if (filter === 1) v = (xVal + a) & 0xff;
      else if (filter === 2) v = (xVal + b) & 0xff;
      else if (filter === 3) v = (xVal + ((a + b) >> 1)) & 0xff;
      else if (filter === 4) v = (xVal + paeth(a, b, c)) & 0xff;
      recon[rowOff + x] = v;
    }
  }
  const rgba = Buffer.alloc(width * height * 4);
  if (bpp === 4) {
    recon.copy(rgba);
  } else {
    for (let i = 0, j = 0; i < recon.length; i += 3, j += 4) {
      rgba[j] = recon[i];
      rgba[j + 1] = recon[i + 1];
      rgba[j + 2] = recon[i + 2];
      rgba[j + 3] = 255;
    }
  }
  return { width, height, rgba };
}

function diffPngFiles(baselinePath: string, actualPath: string, heatmapPath?: string): DiffResult {
  const base = decodePng(baselinePath);
  const act = decodePng(actualPath);
  const mismatch = base.width !== act.width || base.height !== act.height;
  const width = Math.max(base.width, act.width);
  const height = Math.max(base.height, act.height);
  const totalPixels = width * height;
  if (totalPixels > MAX_PIXELS) {
    throw new Error(`The compared area ${width}x${height} is more than ${MAX_PIXELS} pixels. Capture a smaller viewport or crop the images first.`);
  }
  const heat = heatmapPath ? Buffer.alloc(totalPixels * 4) : null;
  let diffPixels = 0;
  for (let i = 0; i < totalPixels * 4; i += 4) {
    const x = (i / 4) % width;
    const y = Math.floor(i / 4 / width);
    const inBoth = x < base.width && y < base.height && x < act.width && y < act.height;
    const bi = (y * base.width + x) * 4;
    const ai = (y * act.width + x) * 4;
    let changed = !inBoth;
    if (inBoth && (base.rgba[bi + 3] !== 0 || act.rgba[ai + 3] !== 0)) {
      const dr = Math.abs(base.rgba[bi] - act.rgba[ai]);
      const dg = Math.abs(base.rgba[bi + 1] - act.rgba[ai + 1]);
      const db = Math.abs(base.rgba[bi + 2] - act.rgba[ai + 2]);
      const da = Math.abs(base.rgba[bi + 3] - act.rgba[ai + 3]);
      changed = dr + dg + db + da > 12;
    }
    if (changed) {
      diffPixels++;
      if (heat) {
        heat[i] = 255;
        heat[i + 1] = 48;
        heat[i + 2] = 48;
        heat[i + 3] = 255;
      }
    } else if (heat) {
      const gray = Math.round(act.rgba[ai] * 0.3 + act.rgba[ai + 1] * 0.59 + act.rgba[ai + 2] * 0.11);
      heat[i] = gray;
      heat[i + 1] = gray;
      heat[i + 2] = gray;
      heat[i + 3] = 255;
    }
  }
  if (heatmapPath && heat) {
    fs.mkdirSync(path.dirname(path.resolve(heatmapPath)), { recursive: true });
    fs.writeFileSync(heatmapPath, encodeRgbaPng(width, height, heat));
  }
  const rawRatio = totalPixels > 0 ? diffPixels / totalPixels : 0;
  const diffRatio = Number(rawRatio.toFixed(6));
  let severity: DiffSeverity = 'PASS';
  if (mismatch) severity = 'P0';
  else if (rawRatio >= 0.01) severity = 'P1';
  else if (diffPixels > 0) severity = 'P2';
  return {
    severity,
    ...(mismatch ? { reason: 'viewport dimension mismatch' } : {}),
    baselineSize: `${base.width}x${base.height}`,
    actualSize: `${act.width}x${act.height}`,
    diffPixels,
    totalPixels,
    diffRatio,
    heatmap: heatmapPath || null
  };
}

function parseFlags(args: string[], usage: string, known: string[]): ParsedFlags {
  const flags: Record<string, string> = {};
  const pos: string[] = [];
  for (let i = 0; i < args.length; i++) {
    const a = args[i];
    if (a === '--') {
      pos.push(...args.slice(i + 1));
      break;
    }
    if (a === '--help' || a === '-h') {
      process.stdout.write(usage);
      process.exit(0);
    }
    if (a.startsWith('-') && a.length > 1 && !a.startsWith('--')) {
      process.stderr.write(`Unknown flag ${a}.\n${usage}`);
      process.exit(1);
    }
    if (!a.startsWith('--')) {
      pos.push(a);
      continue;
    }
    const body = a.slice(2);
    const eq = body.indexOf('=');
    const name = eq >= 0 ? body.slice(0, eq) : body;
    if (!known.includes(name)) {
      process.stderr.write(`Unknown flag --${name}.\n${usage}`);
      process.exit(1);
    }
    const value = eq >= 0 ? body.slice(eq + 1) : args[i + 1];
    const isFlag = value !== undefined && /^-./.test(value);
    if (eq < 0 && value !== undefined && !isFlag) i++;
    if (!value || (eq < 0 && isFlag)) {
      process.stderr.write(`Missing value for --${name}.\n`);
      process.exit(1);
    }
    flags[name] = value;
  }
  return { flags, pos };
}

async function loadPlaywright(): Promise<typeof import('playwright')> {
  const unwrap = (mod: unknown): typeof import('playwright') => {
    const m = mod as { chromium?: unknown; default?: { chromium?: unknown } };
    return (m.chromium ? m : (m.default || m)) as typeof import('playwright');
  };
  try {
    const cwdReq = createRequire(path.join(process.cwd(), 'package.json'));
    const resolved = cwdReq.resolve('playwright');
    return unwrap(await import(pathToFileURL(resolved).href));
  } catch {
    return unwrap(await import('playwright'));
  }
}

async function runCapture(args: string[]): Promise<void> {
  const usage = 'Usage: visual-diff.ts capture <url> <out.png> [--viewport 1280x800] [--baseline base.png] [--heatmap diff.png]\n';
  const { flags, pos } = parseFlags(args, usage, ['viewport', 'baseline', 'heatmap']);
  const [url, outPath] = pos;
  if (!url || !outPath) {
    process.stderr.write(usage);
    process.exit(1);
  }
  let target: URL;
  try {
    target = new URL(url);
  } catch {
    process.stderr.write(`Invalid URL: ${url}. Use an http, https, or file URL.\n`);
    process.exit(1);
  }
  if (!['http:', 'https:', 'file:'].includes(target.protocol)) {
    process.stderr.write(`Unsupported URL scheme ${target.protocol} in ${url}. Use an http, https, or file URL.\n`);
    process.exit(1);
  }
  const vpMatch = (flags.viewport === undefined ? '1280x800' : flags.viewport).match(/^(\d+)x(\d+)$/i);
  const vw = vpMatch ? Number(vpMatch[1]) : 0;
  const vh = vpMatch ? Number(vpMatch[2]) : 0;
  if (vw <= 0 || vh <= 0 || vw > 16384 || vh > 16384 || vw * vh > MAX_PIXELS) {
    process.stderr.write(`Invalid --viewport value: ${flags.viewport}. Use <width>x<height> from 1x1 to 16384x16384 with at most ${MAX_PIXELS} pixels, for example 1280x800.\n`);
    process.exit(1);
  }
  let playwright: typeof import('playwright');
  try {
    playwright = await loadPlaywright();
  } catch {
    process.stderr.write('playwright is not installed. Run `npm install -D playwright && npx playwright install chromium` in your project first.\n');
    process.exit(1);
  }
  fs.mkdirSync(path.dirname(path.resolve(outPath)), { recursive: true });
  const browser = await playwright.chromium.launch();
  const consoleErrors: string[] = [];
  const pageErrors: string[] = [];
  let httpStatus: number | null = null;
  let dom: { horizontalOverflow: boolean; clippedCount: number; clippedSample: Array<{ tag: string; text: string; axis: string }>; brokenImages: string[] };
  try {
    const page = await browser.newPage({ viewport: { width: vw, height: vh } });
    page.on('console', (msg) => {
      if (msg.type() === 'error') consoleErrors.push(msg.text());
    });
    page.on('pageerror', (err) => pageErrors.push(String(err)));
    const response = await page.goto(target.href, { waitUntil: 'load' });
    httpStatus = response ? response.status() : null;
    dom = await page.evaluate(() => {
      const horizontalOverflow = document.documentElement.scrollWidth > window.innerWidth + 1;
      const clipped: Array<{ tag: string; text: string; axis: string }> = [];
      const brokenImages: string[] = [];
      const all: Element[] = [];
      const walk = (root: Document | ShadowRoot): void => {
        for (const el of root.querySelectorAll('*')) {
          all.push(el);
          if (el.shadowRoot) walk(el.shadowRoot);
        }
      };
      walk(document);
      for (const img of all.filter((el): el is HTMLImageElement => el instanceof HTMLImageElement)) {
        const style = window.getComputedStyle(img);
        if (style.display === 'none' || style.visibility === 'hidden') continue;
        if (img.complete && img.naturalWidth === 0) {
          brokenImages.push(img.getAttribute('src') || img.alt || 'img');
        }
      }
      const ctx = document.createElement('canvas').getContext('2d');
      const cased = (t: string, tt: string) => (tt === 'uppercase' ? t.toUpperCase() : tt === 'lowercase' ? t.toLowerCase() : tt === 'capitalize' ? t.replace(/(^|\s)(\S)/g, (_m, a, c) => a + c.toUpperCase()) : t);
      const inkOf = (text: string, ps: CSSStyleDeclaration) => {
        if (!ctx) return null;
        ctx.font = `${ps.fontStyle} ${ps.fontWeight} ${ps.fontSize} ${ps.fontFamily}`;
        ctx.fontVariantCaps = ps.fontVariantCaps as CanvasFontVariantCaps;
        const m = ctx.measureText(cased(text.trim(), ps.textTransform));
        return { fontAscent: m.fontBoundingBoxAscent, fontHeight: m.fontBoundingBoxAscent + m.fontBoundingBoxDescent, ascent: m.actualBoundingBoxAscent, descent: m.actualBoundingBoxDescent };
      };
      const lineRuns = (node: Node) => {
        const t = node.textContent || '';
        const rg = document.createRange();
        const runs: Array<{ top: number; text: string; rect: { top: number; left: number; right: number; width: number; height: number } }> = [];
        let cur: { top: number; text: string; rect: { top: number; left: number; right: number; width: number; height: number } } | null = null;
        for (let i = 0; i < t.length; i++) {
          rg.setStart(node, i);
          rg.setEnd(node, i + 1);
          const rs = rg.getClientRects();
          if (!rs.length) continue;
          const top = Math.round(rs[0].top);
          if (!cur || cur.top !== top) {
            cur = { top, text: '', rect: { top: rs[0].top, left: rs[0].left, right: rs[0].right, width: 1, height: rs[0].height } };
            runs.push(cur);
          }
          cur.rect.left = Math.min(cur.rect.left, rs[0].left);
          cur.rect.right = Math.max(cur.rect.right, rs[0].right);
          cur.text += t[i];
        }
        return runs;
      };
      for (const el of all) {
        const style = window.getComputedStyle(el);
        if (style.display === 'none' || style.visibility === 'hidden') continue;
        if (style.textOverflow === 'ellipsis') continue;
        if (style.webkitLineClamp && style.webkitLineClamp !== 'none') continue;
        const rect = el.getBoundingClientRect();
        if (rect.width <= 1 || rect.height <= 1) continue;
        const clipX = style.overflowX === 'hidden' || style.overflowX === 'clip';
        const clipY = style.overflowY === 'hidden' || style.overflowY === 'clip';
        if (!clipX && !clipY) continue;
        if (el.clientWidth === 0 || el.clientHeight === 0) continue;
        const textNodes: Text[] = [];
        const tw = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
        for (let n = tw.nextNode(); n; n = tw.nextNode()) {
          if (!(n.textContent || '').trim()) continue;
          if (n.parentElement && window.getComputedStyle(n.parentElement).visibility !== 'visible') continue;
          let box = n.parentElement;
          while (box && box !== el && window.getComputedStyle(box).display === 'contents') box = box.parentElement;
          if (box && !box.checkVisibility({ visibilityProperty: true, opacityProperty: true, contentVisibilityAuto: true })) continue;
          let owner = n.parentElement;
          let inner = false;
          while (owner && owner !== el) {
            const os = window.getComputedStyle(owner);
            if (os.overflow !== 'visible' || os.position === 'absolute' || os.position === 'fixed') { inner = true; break; }
            owner = owner.parentElement;
          }
          if (!inner) textNodes.push(n as Text);
        }
        const text = textNodes.map((n) => n.textContent || '').join(' ').trim();
        if (!text) continue;
        const el2 = el as HTMLElement;
        const scaled = Math.abs(rect.width - el2.offsetWidth) > 1 || Math.abs(rect.height - el2.offsetHeight) > 1 || (style.transform !== 'none' && !/^matrix\(1, 0, 0, 1,/.test(style.transform));
        const left = scaled ? rect.left : rect.left + el.clientLeft;
        const top = scaled ? rect.top : rect.top + el.clientTop;
        const right = scaled ? rect.right : left + el.clientWidth;
        const bottom = scaled ? rect.bottom : top + el.clientHeight;
        const zoomY = el2.offsetHeight > 0 ? rect.height / el2.offsetHeight : 1;
        const simple = style.writingMode === 'horizontal-tb' && (style.transform === 'none' || /^matrix\(([-\d.e]+), 0, 0, ([-\d.e]+),/.test(style.transform));
        const tolY = Math.max(2, 0.15 * parseFloat(style.fontSize || '0'));
        let outX = false;
        let outY = false;
        for (const node of textNodes) {
          if ((outX || !clipX) && (outY || !clipY)) break;
          const whole = document.createRange();
          whole.selectNodeContents(node);
          const rects = Array.from(whole.getClientRects()).filter((r) => r.width > 0 || r.height > 0);
          if (!rects.length) continue;
          for (const r of rects) if (r.right > right + 2 || r.left < left - 2) outX = true;
          const nb = whole.getBoundingClientRect();
          const lineH = rects[0].height;
          if (!clipY || (nb.top > top + lineH && nb.bottom < bottom - lineH)) continue;
          if (simple) {
            for (const run of lineRuns(node)) {
              const r = run.rect;
              if (r.width === 0 && r.height === 0) continue;
              const ink = inkOf(run.text, window.getComputedStyle(node.parentElement || el));
              if (r.right > right + 2 || r.left < left - 2) outX = true;
              if (ink) {
                const k = r.height > 0 && ink.fontHeight > 0 ? r.height / ink.fontHeight : zoomY;
                const inkTop = r.top + (ink.fontAscent - ink.ascent) * k;
                const inkBottom = r.top + (ink.fontAscent + ink.descent) * k;
                if (inkBottom > bottom + 1 || inkTop < top - 1) outY = true;
              }
            }
          } else {
            const range = document.createRange();
            range.selectNodeContents(node);
            for (const r of range.getClientRects()) {
              if (r.width === 0 && r.height === 0) continue;
              if (r.right > right + 2 || r.left < left - 2) outX = true;
              if (r.bottom > bottom + tolY || r.top < top - tolY) outY = true;
            }
          }
        }
        if (clipX && outX) clipped.push({ tag: el.tagName.toLowerCase(), text: text.slice(0, 40), axis: 'x' });
        if (clipY && outY) clipped.push({ tag: el.tagName.toLowerCase(), text: text.slice(0, 40), axis: 'y' });
      }
      return {
        horizontalOverflow,
        clippedCount: clipped.length,
        clippedSample: clipped.slice(0, 5),
        brokenImages
      };
    });
    await page.screenshot({ path: outPath, fullPage: true });
  } finally {
    await browser.close();
  }
  const diff = flags.baseline ? diffPngFiles(flags.baseline, outPath, flags.heatmap) : null;
  const hasP0 = dom.horizontalOverflow || dom.clippedCount > 0 || dom.brokenImages.length > 0 || consoleErrors.length > 0 || pageErrors.length > 0 || (httpStatus !== null && httpStatus >= 400) || (diff && diff.severity === 'P0');
  const severity: DiffSeverity = hasP0 ? 'P0' : (diff ? diff.severity : 'PASS');
  process.stdout.write(`${JSON.stringify({ url, outPath, severity, httpStatus, dom, consoleErrors, pageErrors, diff }, null, 2)}\n`);
  process.exit(severity === 'P0' || severity === 'P1' ? 2 : 0);
}

async function main(): Promise<void> {
  const [cmd, ...rest] = process.argv.slice(2);
  if (cmd === 'diff') {
    const usage = 'Usage: visual-diff.ts diff <baseline.png> <actual.png> [--heatmap diff.png]\n';
    const { flags, pos } = parseFlags(rest, usage, ['heatmap']);
    if (pos.length < 2) {
      process.stderr.write(usage);
      process.exit(1);
    }
    const result = diffPngFiles(pos[0], pos[1], flags.heatmap);
    process.stdout.write(`${JSON.stringify(result, null, 2)}\n`);
    process.exit(result.severity === 'P0' || result.severity === 'P1' ? 2 : 0);
  } else if (cmd === 'capture') {
    await runCapture(rest);
  } else {
    process.stdout.write('Usage:\n  visual-diff.ts capture <url> <out.png> [--viewport 1280x800] [--baseline base.png] [--heatmap diff.png]\n  visual-diff.ts diff <baseline.png> <actual.png> [--heatmap diff.png]\n');
    process.exit(cmd === '--help' || cmd === '-h' ? 0 : 1);
  }
}

main().catch((err) => {
  process.stderr.write(`${err instanceof Error ? err.message : String(err)}\n`);
  process.exit(1);
});
