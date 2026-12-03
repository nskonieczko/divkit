'use strict';
// Generates the small white mask PNGs used by the SceneGraph renderer (tinted with blendColor).
// Usage: node test-runners/render/gen-assets.js
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

const OUT = path.join(__dirname, '..', '..', 'src', 'components', 'divkit', 'render', 'assets');

const CRC_TABLE = (() => {
    const t = new Uint32Array(256);
    for (let n = 0; n < 256; n++) {
        let c = n;
        for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
        t[n] = c >>> 0;
    }
    return t;
})();

function crc32(buf) {
    let c = 0xffffffff;
    for (const b of buf) c = CRC_TABLE[(c ^ b) & 0xff] ^ (c >>> 8);
    return (c ^ 0xffffffff) >>> 0;
}

function chunk(type, data) {
    const len = Buffer.alloc(4);
    len.writeUInt32BE(data.length);
    const td = Buffer.concat([Buffer.from(type, 'ascii'), data]);
    const crc = Buffer.alloc(4);
    crc.writeUInt32BE(crc32(td));
    return Buffer.concat([len, td, crc]);
}

// rgba: Uint8Array w*h*4
function png(w, h, rgba) {
    const ihdr = Buffer.alloc(13);
    ihdr.writeUInt32BE(w, 0);
    ihdr.writeUInt32BE(h, 4);
    ihdr[8] = 8;
    ihdr[9] = 6;
    const raw = Buffer.alloc((w * 4 + 1) * h);
    for (let y = 0; y < h; y++) {
        raw[y * (w * 4 + 1)] = 0;
        Buffer.from(rgba.buffer, y * w * 4, w * 4).copy(raw, y * (w * 4 + 1) + 1);
    }
    return Buffer.concat([
        Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
        chunk('IHDR', ihdr),
        chunk('IDAT', zlib.deflateSync(raw, { level: 9 })),
        chunk('IEND', Buffer.alloc(0)),
    ]);
}

// Coverage based image: alpha(x, y) in 0..1 sampled 4x4 per pixel.
function mask(w, h, inside) {
    const data = new Uint8Array(w * h * 4);
    const S = 4;
    for (let y = 0; y < h; y++) {
        for (let x = 0; x < w; x++) {
            let cov = 0;
            for (let sy = 0; sy < S; sy++) {
                for (let sx = 0; sx < S; sx++) {
                    if (inside(x + (sx + 0.5) / S, y + (sy + 0.5) / S)) cov++;
                }
            }
            const i = (y * w + x) * 4;
            data[i] = data[i + 1] = data[i + 2] = 255;
            data[i + 3] = Math.round((cov / (S * S)) * 255);
        }
    }
    return data;
}

const SIZE = 64;
const CORNERS = {
    // circle centre for each quarter (the corner of the box is the image corner opposite to it)
    tl: [SIZE, SIZE],
    tr: [0, SIZE],
    br: [0, 0],
    bl: [SIZE, 0],
};
exportAssets();

function exportAssets() {
    fs.mkdirSync(OUT, { recursive: true });
    for (const f of fs.readdirSync(OUT)) {
        if (f.endsWith('.png')) fs.unlinkSync(path.join(OUT, f));
    }
    const write = (name, w, h, data) => fs.writeFileSync(path.join(OUT, name), png(w, h, data));

    // Quarter rings: inner radius ratio k / 16 (k = 0 is a filled quarter disk).
    for (const [corner, [cx, cy]] of Object.entries(CORNERS)) {
        for (let k = 0; k < 16; k++) {
            const ri = (SIZE * k) / 16;
            write(`dk_ring_${corner}_${k}.png`, SIZE, SIZE, mask(SIZE, SIZE, (x, y) => {
                const d = Math.hypot(x - cx, y - cy);
                return d <= SIZE && d >= ri;
            }));
        }
    }

    const C = 128;
    write('dk_circle.png', C, C, mask(C, C, (x, y) => Math.hypot(x - C / 2, y - C / 2) <= C / 2));

    // Blurred shadow nine-patch: a 1px guide border + 48px body (16px blur ramp on each side).
    const B = 16;
    const body = B * 3;
    const W = body + 2;
    const data = new Uint8Array(W * W * 4);
    const gauss = t => 1 / (1 + Math.exp(-t * 5)); // smooth ramp
    for (let y = 0; y < body; y++) {
        for (let x = 0; x < body; x++) {
            const dx = Math.min(x + 0.5, body - x - 0.5) / B; // 0..1.5
            const dy = Math.min(y + 0.5, body - y - 0.5) / B;
            const a = gauss(Math.min(dx, 1) * 2 - 1) * gauss(Math.min(dy, 1) * 2 - 1);
            const i = ((y + 1) * W + (x + 1)) * 4;
            data[i] = data[i + 1] = data[i + 2] = 255;
            data[i + 3] = Math.round(Math.min(1, a / (gauss(1) * gauss(1))) * 255);
        }
    }
    // stretch guides (black, opaque) on the top and left borders over the middle third
    for (let p = B + 1; p <= 2 * B; p++) {
        let i = p * 4;
        data[i + 3] = 255;
        i = (p * W) * 4;
        data[i + 3] = 255;
    }
    write('dk_shadow.9.png', W, W, data);
    console.log(`assets written to ${path.relative(process.cwd(), OUT)}`);
}
