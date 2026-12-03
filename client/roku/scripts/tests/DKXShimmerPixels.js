'use strict';

// Runs the shipped BrightScript kernel and PNG encoder, then decodes their
// actual PNG bytes. The independent oracle uses Cairo's matrix inverse and
// numerical integration of rounded silhouettes, not the kernel's arc formula.
// Checked-in native Core Animation captures separately validate the iOS
// working color space. Regenerate those ONLY with --refresh-native on macOS;
// ordinary runs require neither Swift nor Apple frameworks.
// This does not prove universal device GPU filtering/dithering/AA equivalence.
const assert = require('assert');
const fs = require('fs');
const path = require('path');
const { Writable } = require('stream');
const { execFileSync } = require('child_process');
const { createCanvas } = require('canvas');
const { PNG } = require('pngjs');
const brs = require('brs-node');

const ROOT = path.resolve(__dirname, '../..');
const FIXTURE = path.join(ROOT, 'src/source/tests/render/fixtures/shimmer/native-core-animation.json');
if (process.argv.includes('--refresh-native')) refreshNative();
const native = JSON.parse(fs.readFileSync(FIXTURE, 'utf8'));

function refreshNative() {
    const build = path.join(ROOT, 'build/dkx-shimmer-native');
    fs.mkdirSync(path.join(build, 'work'), { recursive: true });
    const binary = path.join(build, 'exporter');
    execFileSync('swiftc', [
        '-module-cache-path', path.join(build, 'cache'),
        path.join(__dirname, 'DKXShimmerAppleReference.swift'), '-o', binary
    ], { env: { ...process.env, TMPDIR: path.join(build, 'work') } });
    const profiles = JSON.parse(execFileSync(binary, ['--profiles'], { input: '[]' }));
    function profile(name) {
        const bytes = Buffer.from(profiles[name].icc, 'base64'), tags = {};
        for (let i = 0; i < bytes.readUInt32BE(128); i++) {
            const at = 132 + i * 12;
            tags[bytes.toString('ascii', at, at + 4)] = bytes.readUInt32BE(at + 4);
        }
        const columns = ['rXYZ', 'gXYZ', 'bXYZ'].map(tag =>
            [8, 12, 16].map(offset => bytes.readInt32BE(tags[tag] + offset) / 65536));
        const result = { name: profiles[name].name, matrixD50: [0, 1, 2].map(row => columns.map(c => c[row])) };
        if (name === 'generic_rgb') {
            assert.strictEqual(bytes.toString('ascii', tags.rTRC, tags.rTRC + 4), 'curv');
            assert.strictEqual(bytes.readUInt32BE(tags.rTRC + 8), 1);
            result.gamma = bytes.readUInt16BE(tags.rTRC + 12) / 256;
        }
        return result;
    }
    const jobs = [];
    const pairs = [
        ['#000000', '#FFFFFF'], ['#FF0000', '#0000FF'], ['#00FF00', '#FF00FF'],
        ['#00FF0000', '#800000FF'], ['#80D021F0', '#B014A02F'], ['#1648A0', '#DFA023']
    ];
    let seed = 41;
    const randomColor = () => '#' + Array.from({ length: 4 }, () => {
        seed = (seed * 1664525 + 1013904223) >>> 0;
        return (seed >>> 24).toString(16).padStart(2, '0');
    }).join('');
    for (let i = 0; i < 12; i++) pairs.push([randomColor(), randomColor()]);
    for (const colors of pairs) jobs.push({
        reference: 'ios', width: 257, height: 3, elapsed: 1,
        params: { duration: 2, colors, locations: [0, 1] }
    });
    for (const angle of [0, 30, 90, 135, 180, 270]) {
        for (const elapsed of [0.4, 1, 1.6]) jobs.push({
            reference: 'ios', width: 17, height: 9, elapsed,
            params: { angle, duration: 2, colors: ['#104017FC', '#A0F0AA20', '#F0204080'], locations: [0.13, 0.44, 0.91] }
        });
    }
    jobs.push({ reference: 'ios', width: 13, height: 7, elapsed: 0.5 });
    jobs.push({
        reference: 'ios', width: 8, height: 2, elapsed: 1,
        params: { angle: 90, duration: 2, colors: ['#FF0000', '#0000FF'], locations: [0, 1] }
    });
    for (const job of jobs) job.referenceScale = job.width >= 257 ? 1 : 33;
    const frames = JSON.parse(execFileSync(binary, [], { input: JSON.stringify(jobs), maxBuffer: 32 * 1024 * 1024 }));
    // Preserve a counterexample too: native low-resolution raster sampling is
    // not reproduced by the continuous color-field model. Do not hide that
    // difference by replacing every native capture with a dense point sample.
    const probeJob = { ...jobs[22], referenceScale: 1 };
    const [probe] = JSON.parse(execFileSync(binary, [], { input: JSON.stringify([probeJob]) }));
    const data = {
        reference: 'CAGradientLayer.render(in:) into explicit sRGB premultiplied RGBA8',
        platform: execFileSync('sw_vers', ['-productVersion'], { encoding: 'utf8' }).trim(),
        scope: 'Core Animation software color/alpha interpolation; not universal device/GPU or edge-AA equivalence',
        sampling: '18 full-resolution native frames; 20 native 33x-density center-sample frames isolate steep color fields from resolution-dependent native raster sampling',
        profiles: { srgb: profile('srgb'), generic: profile('generic_rgb') },
        maxPremultipliedByteError: 2,
        frames: jobs.map((job, i) => ({ job, rgbaPremultiplied: Buffer.from(frames[i].pixels).toString('base64') })),
        lowResolutionProbe: {
            purpose: 'Remaining nonconformance evidence, NOT a passing color-field conformance case',
            job: probeJob,
            rgbaPremultiplied: Buffer.from(probe.pixels).toString('base64')
        }
    };
    fs.mkdirSync(path.dirname(FIXTURE), { recursive: true });
    fs.writeFileSync(FIXTURE, JSON.stringify(data, null, 2) + '\n');
}

function inverse(matrix) {
    const [[a, b, c], [d, e, f], [g, h, i]] = matrix;
    const determinant = a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g);
    return [[e * i - f * h, c * h - b * i, b * f - c * e],
        [f * g - d * i, a * i - c * g, c * d - a * f],
        [d * h - e * g, b * g - a * h, a * e - b * d]].map(row => row.map(v => v / determinant));
}
const multiply = (matrix, vector) => matrix.map(row => row.reduce((sum, v, i) => sum + v * vector[i], 0));
const clamp = v => Math.max(0, Math.min(1, v));
const srgbDecode = v => v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4;
const srgbEncode = v => v <= 0.0031308 ? v * 12.92 : 1.055 * v ** (1 / 2.4) - 0.055;
const toGeneric = color => [
    ...multiply(inverse(native.profiles.generic.matrixD50),
        multiply(native.profiles.srgb.matrixD50, color.slice(0, 3).map(v => srgbDecode(v / 255))))
        .map(v => clamp(v) ** (1 / native.profiles.generic.gamma)), color[3]
];
const fromGeneric = color => [
    ...multiply(inverse(native.profiles.srgb.matrixD50),
        multiply(native.profiles.generic.matrixD50, color.slice(0, 3).map(v => v ** native.profiles.generic.gamma)))
        .map(v => srgbEncode(clamp(v)) * 255), color[3]
];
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
    if (ios) colors = colors.map(toGeneric);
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
    return { colors, positions, field, ios };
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
    if (config.ios) color = fromGeneric(color);
    const alpha = Math.round(color[3] * coverage(job, x, y));
    return [...color.slice(0, 3).map(c => alpha ? Math.round(c) : 0), alpha];
}

let source = ['DKVPixel.bs', 'DKVPixelShadow.bs', 'DKXShimmerRender.bs', 'DKVGifDecoder.bs']
    .map(file => fs.readFileSync(path.join(ROOT, 'src/components/divkit/render', file), 'utf8').replace(/^import .*$/gm, '')).join('\n');
const references = [...native.frames, native.lowResolutionProbe];
const allJobs = [...cases, ...references.map(frame => frame.job)];
allJobs.forEach((job, index) => {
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
assert.strictEqual(lines.length, allJobs.length, output);
let checkedPixels = 0;
let nativeProbeMaxError = 0;
lines.forEach((line, index) => {
    const png = PNG.sync.read(Buffer.from(line.slice(line.indexOf(':') + 1), 'base64'));
    const job = allJobs[index], config = configuration(job);
    assert.strictEqual(png.width, Math.ceil(job.width));
    assert.strictEqual(png.height, Math.ceil(job.height));
    if (index >= cases.length) {
        const fixture = references[index - cases.length];
        const isProbe = fixture === native.lowResolutionProbe;
        const reference = Buffer.from(fixture.rgbaPremultiplied, 'base64');
        assert.strictEqual(reference.length, png.data.length);
        for (let at = 0; at < reference.length; at += 4) {
            const alpha = png.data[at + 3];
            for (let channel = 0; channel < 4; channel++) {
                const actual = channel === 3 ? alpha : Math.round(png.data[at + channel] * alpha / 255);
                const error = Math.abs(actual - reference[at + channel]);
                if (isProbe) nativeProbeMaxError = Math.max(nativeProbeMaxError, error);
                else assert(error <= native.maxPremultipliedByteError,
                    `native case ${index - cases.length} pixel ${at / 4} channel ${channel}: ${actual} != ${reference[at + channel]}`);
            }
        }
        return;
    }
    for (let y = 0; y < png.height; y++) {
        for (let x = 0; x < png.width; x++) {
            const expected = expectedPixel(job, config, x, y), at = (y * png.width + x) * 4;
            const actual = [...png.data.subarray(at, at + 4)];
            assert.deepStrictEqual(actual, expected, `case ${index} ${job.reference} ${job.params?.angle || 0}deg (${x},${y})`);
            checkedPixels++;
        }
    }
});
// Regression ceiling only: the preserved native sampling difference is not a parity target.
assert(nativeProbeMaxError <= 11, `native low-resolution sampling regression: ${nativeProbeMaxError} > 11 bytes`);
console.log(`PASS: ${cases.length} real BrightScript PNGs, ${checkedPixels} pixel references; every RGBA byte matches exactly.`);
console.log(`PASS: ${native.frames.length} independent native Core Animation frames; premultiplied error <=${native.maxPremultipliedByteError} bytes.`);
console.log(`KNOWN LIMITATION: native 1x steep-ramp sampling probe differs by up to ${nativeProbeMaxError} premultiplied bytes; dense point references do not establish device pixel equivalence.`);
