'use strict';

// Runs the shipped BrightScript kernel and PNG encoder, then decodes their
// actual PNG bytes. The independent oracle uses Cairo's matrix inverse and
// numerical integration of rounded silhouettes, not the kernel's arc formula.
// This proves the source equations and portable RGBA output, not native
// Skia/Core Animation color management, dithering, or device GPU quantization.
const assert = require('assert');
const fs = require('fs');
const path = require('path');
const { Writable } = require('stream');
const { createCanvas } = require('canvas');
const { PNG } = require('pngjs');
const brs = require('brs-node');

const ROOT = path.resolve(__dirname, '../..');
const CORNERS = ['top-left', 'top-right', 'bottom-right', 'bottom-left'];
const cases = [];
for (const reference of ['android', 'ios']) {
    for (const angle of [0, 30, 44.75, 45, 90, 135, 180, 225, 270, 315, -30, -450]) {
        for (const elapsed of [0, 0.41, 1]) {
            cases.push({
                reference, width: 13, height: 7, scale: 1.25, elapsed,
                params: {
                    angle, duration: 2,
                    colors: ['#104017FC', '#A0F0AA20', '#F0204080'],
                    locations: [0.13, 0.44, 0.91],
                    corner_radius: { 'top-left': 3, 'top-right': 1.5, 'bottom-right': 4, 'bottom-left': 0 }
                }
            });
        }
    }
    cases.push({ reference, width: 4.5, height: 3.25, elapsed: 0.5 });
    cases.push({
        reference, width: 3, height: 3, elapsed: 1,
        params: {
            duration: 2, colors: ['#80FFFFFF', '#80FFFFFF'], locations: [0, 1],
            corner_radius: { 'top-left': 8, 'top-right': 2, 'bottom-right': 1, 'bottom-left': 4 }
        }
    });
    cases.push({
        reference, width: 1, height: 1, elapsed: 1,
        params: { duration: 2, colors: ['#00FF0000', '#800000FF'], locations: [0, 1] }
    });
    cases.push({
        reference, width: 2, height: 2, elapsed: 1,
        params: { duration: 2, colors: ['#FF0000', '#00FF00', '#0000FF'], locations: [0, 0.5, 0.5] }
    });
}
cases.push({
    reference: 'android', width: 257, height: 131, elapsed: 0.53,
    params: {
        angle: 33, duration: 1.6, colors: ['#80402010', '#F0FFA060'], locations: [0.1, 0.9],
        corner_radius: { 'top-left': 127, 'top-right': 4, 'bottom-right': 32, 'bottom-left': 0 }
    }
});

function integrate(f, a, b, epsilon = 1e-11) {
    if (b <= a) return 0;
    const simpson = (left, right, fl, fm, fr) => (right - left) * (fl + 4 * fm + fr) / 6;
    function recurse(left, right, fl, fm, fr, whole, tolerance, depth) {
        const mid = (left + right) / 2;
        const f1 = f((left + mid) / 2), f2 = f((mid + right) / 2);
        const first = simpson(left, mid, fl, f1, fm), last = simpson(mid, right, fm, f2, fr);
        const delta = first + last - whole;
        if (depth <= 0 || Math.abs(delta) < 15 * tolerance) return first + last + delta / 15;
        return recurse(left, mid, fl, f1, fm, first, tolerance / 2, depth - 1) +
            recurse(mid, right, fm, f2, fr, last, tolerance / 2, depth - 1);
    }
    const fl = f(a), fm = f((a + b) / 2), fr = f(b);
    return recurse(a, b, fl, fm, fr, simpson(a, b, fl, fm, fr), epsilon, 24);
}

function coverage(job, x, y) {
    const w = job.width, h = job.height;
    const radii = CORNERS.map(key => (job.params?.corner_radius?.[key] || 0) * (job.scale || 1));
    const [tl, tr, br, bl] = radii;
    const finiteScale = Math.min(1, ...[
        [w, tl + tr], [w, bl + br], [h, tl + bl], [h, tr + br]
    ].filter(([, sum]) => sum > 0).map(([dimension, sum]) => dimension / sum));
    const [a, b, c, d] = radii.map(r => r * finiteScale);
    const verticalOverlap = px => {
        let top = 0, bottom = h;
        const arc = (r, distance) => r - Math.sqrt(Math.max(0, r * r - distance * distance));
        if (px < a) top = Math.max(top, arc(a, a - px));
        if (px > w - b) top = Math.max(top, arc(b, px - w + b));
        if (px < d) bottom = Math.min(bottom, h - arc(d, d - px));
        if (px > w - c) bottom = Math.min(bottom, h - arc(c, px - w + c));
        return Math.max(0, Math.min(y + 1, bottom) - Math.max(y, top));
    };
    const left = Math.max(0, x), right = Math.min(w, x + 1);
    // Splitting at arc boundaries avoids numerical aliasing of very thin arcs.
    const cuts = [left, right, a, w - b, d, w - c]
        .filter(v => v >= left && v <= right).sort((a, b) => a - b);
    let result = 0;
    for (let i = 1; i < cuts.length; i++) result += integrate(verticalOverlap, cuts[i - 1], cuts[i]);
    return Math.max(0, Math.min(1, result));
}

function configuration(job) {
    const ios = job.reference === 'ios', params = job.params || {};
    let colors = ios ? ['#FFE9E9E9', '#FFFBFBFB', '#FFE9E9E9'] : ['#FF7F7F7F', '#FFAAAAAA', '#FF7F7F7F'];
    let positions = ios ? [0, 0.5, 1] : [0.3, 0.5, 0.7];
    if (!ios || (params.colors && params.locations)) {
        colors = params.colors || colors;
        positions = params.locations || positions;
    }
    colors = colors.map(color => {
        const bytes = color.slice(1).match(/../g).map(value => parseInt(value, 16));
        return bytes.length === 4 ? [...bytes.slice(1), bytes[0]] : [...bytes, 255];
    });
    const duration = params.duration ?? (ios ? 1 : 1.6);
    const progress = (job.elapsed / duration) % 1;
    const angle = params.angle || 0;
    let field;
    if (ios) {
        // Intersection of a center ray with the square's edges, independently
        // of the four tangent cases in ShimmerGeometry.swift / BrightScript.
        const ux = Math.cos(angle * Math.PI / 180), uy = Math.sin(angle * Math.PI / 180);
        const length = Math.max(job.width, job.height) / Math.max(Math.abs(ux), Math.abs(uy));
        const shift = -Math.max(...positions) + progress * (1 - Math.min(...positions) + Math.max(...positions));
        field = (x, y) => 0.5 + ((x - job.width / 2) * ux + (y - job.height / 2) * uy) / length - shift;
    } else {
        const normalized = ((Math.trunc(angle) % 360) + 360) % 360;
        const sector = Math.floor((normalized + 45) / 90) % 4;
        const correction = [0, 90, 180, 270][sector];
        const rotation = (angle - correction) * Math.PI / 180;
        const vertical = sector % 2 === 1;
        const distance = vertical ?
            job.height + Math.abs(Math.tan(rotation)) * job.width :
            job.width + Math.abs(Math.tan(rotation)) * job.height;
        const shift = distance * (2 * progress - 1) * (sector >= 2 ? -1 : 1);
        const context = createCanvas(1, 1).getContext('2d');
        context.translate(job.width / 2, job.height / 2);
        context.rotate(rotation);
        context.translate(-job.width / 2, -job.height / 2);
        context.translate(vertical ? 0 : shift, vertical ? shift : 0);
        const inverse = context.getTransform().inverse();
        field = (x, y) => vertical ?
            (inverse.b * x + inverse.d * y + inverse.f) / job.height :
            (inverse.a * x + inverse.c * y + inverse.e) / job.width;
    }
    return { colors, positions, field };
}

function expectedPixel(job, config, x, y) {
    const value = config.field(x + 0.5, y + 0.5);
    let index = 0;
    while (index < config.positions.length && config.positions[index] <= value) index++;
    let color;
    if (!index) color = config.colors[0];
    else if (index === config.positions.length) color = config.colors.at(-1);
    else {
        const fraction = (value - config.positions[index - 1]) / (config.positions[index] - config.positions[index - 1]);
        color = config.colors[index].map((c, channel) => config.colors[index - 1][channel] * (1 - fraction) + c * fraction);
    }
    const alpha = Math.round(color[3] * coverage(job, x, y));
    return [...color.slice(0, 3).map(c => alpha ? Math.round(c) : 0), alpha];
}

let source = ['DKVPixel.bs', 'DKVPixelShadow.bs', 'DKXShimmerRender.bs', 'DKVGifDecoder.bs']
    .map(file => fs.readFileSync(path.join(ROOT, 'src/components/divkit/render', file), 'utf8').replace(/^import .*$/gm, '')).join('\n');
cases.forEach((job, index) => {
    const json = JSON.stringify(job).replaceAll('"', '""');
    source += `\nr = DKXS_Raster(ParseJson("${json}"))\nif not r.ok then throw r.error\n`;
    source += `print "SHIMMER=${index}:"; DKVG_Png(r.pixels, r.width, r.height).ToBase64String()\n`;
});
const scanned = brs.Lexer.scan(source), parsed = brs.Parser.parse(scanned.tokens);
assert.deepStrictEqual([...scanned.errors, ...parsed.errors], [], 'BrightScript parses');
let output = '';
const stdout = new Writable({ write(chunk, encoding, done) { output += chunk.toString(); done(); } });
const interpreter = new brs.Interpreter({ stdout, stderr: stdout, post: false, entryPoint: false });
interpreter.exec(parsed.statements);
assert.deepStrictEqual(interpreter.errors, [], output);
const lines = output.split(/\r?\n/).filter(line => line.startsWith('SHIMMER='));
assert.strictEqual(lines.length, cases.length, output);
let checkedPixels = 0;
lines.forEach((line, index) => {
    const png = PNG.sync.read(Buffer.from(line.slice(line.indexOf(':') + 1), 'base64'));
    const job = cases[index], config = configuration(job);
    assert.strictEqual(png.width, Math.ceil(job.width));
    assert.strictEqual(png.height, Math.ceil(job.height));
    for (let y = 0; y < png.height; y++) {
        for (let x = 0; x < png.width; x++) {
            const expected = expectedPixel(job, config, x, y), at = (y * png.width + x) * 4;
            const actual = [...png.data.subarray(at, at + 4)];
            assert.deepStrictEqual(actual, expected, `case ${index} ${job.reference} ${job.params?.angle || 0}deg (${x},${y})`);
            checkedPixels++;
        }
    }
});
console.log(`PASS: ${cases.length} real BrightScript PNGs, ${checkedPixels} pixel references; every RGBA byte matches exactly.`);
