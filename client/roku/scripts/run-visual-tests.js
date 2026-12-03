'use strict';
const assert = require('assert/strict');
const fs = require('fs');
const path = require('path');
const api = require('brs-node');
const { ROOT, bsc } = require('./lib');

function roundedCoverage(x, y, width, height, radii) {
    function span(v) {
        let left = 0, right = width;
        if (v < radii.tl) left = radii.tl - Math.sqrt(Math.max(0, radii.tl ** 2 - (v - radii.tl) ** 2));
        if (v > height - radii.bl) left = radii.bl - Math.sqrt(Math.max(0, radii.bl ** 2 - (v - height + radii.bl) ** 2));
        if (v < radii.tr) right = width - radii.tr + Math.sqrt(Math.max(0, radii.tr ** 2 - (v - radii.tr) ** 2));
        if (v > height - radii.br) right = width - radii.br + Math.sqrt(Math.max(0, radii.br ** 2 - (v - height + radii.br) ** 2));
        return Math.max(0, Math.min(x + 1, right) - Math.max(x, left));
    }
    function integrate(a, b, fa, fm, fb, estimate, depth) {
        const mid = (a + b) / 2;
        const fl = span((a + mid) / 2), fr = span((mid + b) / 2);
        const l = (mid - a) * (fa + 4 * fl + fm) / 6;
        const r = (b - mid) * (fm + 4 * fr + fb) / 6;
        if (depth === 0 || Math.abs(l + r - estimate) < 1e-10) return l + r + (l + r - estimate) / 15;
        return integrate(a, mid, fa, fl, fm, l, depth - 1) + integrate(mid, b, fm, fr, fb, r, depth - 1);
    }
    const fa = span(y), fm = span(y + 0.5), fb = span(y + 1);
    return integrate(y, y + 1, fa, fm, fb, (fa + 4 * fm + fb) / 6, 20);
}

function referenceTile(tile, alpha = 255) {
    const source = api.createNewCanvas(tile.sw, tile.sh);
    const context = source.getContext('2d');
    context.globalAlpha = alpha / 255;
    for (let y = 0; y < tile.sh; y++) {
        for (let x = 0; x < tile.sw; x++) {
            const sx = tile.sx + x, sy = tile.sy + y;
            context.fillStyle = `rgb(${32 + sx * 32},${32 + sy * 32},${sx * 23 + sy * 17})`;
            context.fillRect(x, y, 1, 1);
        }
    }
    // Native GetPng reads straight RGBA; decoding the source and crop each re-premultiplies it.
    for (let i = 0; i < 2; i++) context.putImageData(context.getImageData(0, 0, tile.sw, tile.sh), 0, 0);
    return source;
}

function roundedTexture(tiles, alpha = 255) {
    const rounded = api.createNewCanvas(20, 16);
    const context = rounded.getContext('2d');
    for (const { tile } of tiles) context.drawImage(referenceTile(tile, alpha), tile.x, tile.y, tile.width, tile.height);
    const pixels = context.getImageData(0, 0, 20, 16);
    for (let y = 0; y < 16; y++) {
        for (let x = 0; x < 20; x++) {
            const i = (y * 20 + x) * 4;
            pixels.data[i + 3] = Math.floor(pixels.data[i + 3] * roundedCoverage(x, y, 20, 16, { tl: 12, tr: 4, br: 8, bl: 0 }) + 0.5);
            if (!pixels.data[i + 3]) pixels.data.fill(0, i, i + 3);
        }
    }
    context.putImageData(pixels, 0, 0);
    return rounded;
}

async function main() {
    bsc('test-runners/visuals/bsconfig.json');
    const staging = path.join(ROOT, 'build/visuals');
    const files = new Map();
    function collect(directory) {
        for (const entry of fs.readdirSync(directory, { withFileTypes: true })) {
            const file = path.join(directory, entry.name);
            if (entry.isDirectory()) collect(file);
            else files.set(path.relative(staging, file).split(path.sep).join('/'), new Blob([fs.readFileSync(file)]));
        }
    }
    collect(staging);
    const extension = require('brs-node/bin/brs-sg.node.js');
    api.registerExtension(() => new extension.BrightScriptExtension());
    const payload = await api.createPayloadFromFileMap(files);
    payload.device.extensions = new Map([[api.SupportedExtension.SceneGraph, 'brs-sg.node.js']]);
    payload.extensions = [api.SupportedExtension.SceneGraph];
    let output = '';
    let frame;
    let timedOut = false;
    api.subscribeHost('visuals', (event, data) => {
        if (typeof data === 'string') output += data + '\n';
        if (event === 'frame') {
            const lit = (x, y) => data.data[(y * data.width + x) * 4] || data.data[(y * data.width + x) * 4 + 1] || data.data[(y * data.width + x) * 4 + 2];
            if (!frame && lit(74, 328) && lit(314, 328) && lit(792, 328)) {
                frame = { width: data.width, height: data.height, data: Uint8ClampedArray.from(data.data) };
            }
        }
    });
    const timeout = setTimeout(() => {
        timedOut = true;
        api.terminateApp();
    }, 60000);
    try {
        await api.executeApp(payload);
    } finally {
        clearTimeout(timeout);
        api.unsubscribeHost('visuals');
    }
    fs.writeFileSync(path.join(ROOT, 'build/visuals-engine.log'), output);
    assert.ok(!timedOut, 'Visual tests timed out');
    const lines = output.split(/\r?\n/).filter(line => line.includes('DKVIS|')).map(line => line.slice(line.indexOf('DKVIS|')));
    const results = lines.filter(line => !line.includes('|CROPS|'));
    console.log(results.join('\n'));
    assert.deepEqual(results, [
        'DKVIS|PASS|nine-1', 'DKVIS|PASS|nine-2', 'DKVIS|PASS|nine-3', 'DKVIS|PASS|nine-4', 'DKVIS|PASS|nine-5',
        'DKVIS|PASS|sdk-nine', 'DKVIS|PASS|sdk-gradient', 'DKVIS|PASS|sdk-shadow', 'DKVIS|PASS|sdk-shimmer-leases',
        'DKVIS|PASS|sdk-cancel-reload'
    ], output.slice(-6000));
    assert.ok(frame && frame.width > 0, 'No fully painted native SDK frame was produced\n' + output.slice(-6000));
    const actual = api.createNewCanvas(frame.width, frame.height);
    const actualContext = actual.getContext('2d');
    const image = actualContext.createImageData(frame.width, frame.height);
    image.data.set(frame.data);
    actualContext.putImageData(image, 0, 0);
    fs.writeFileSync(path.join(ROOT, 'build/visuals-actual.png'), actual.toBuffer('image/png'));
    const expected = api.createNewCanvas(frame.width, frame.height);
    const context = expected.getContext('2d');
    context.imageSmoothingEnabled = true;
    context.fillStyle = 'black';
    context.fillRect(0, 0, frame.width, frame.height);
    const cases = lines.filter(line => line.includes('|CROPS|')).map(line => JSON.parse(line.slice(line.indexOf('|CROPS|') + 7)));
    for (const result of cases) {
        for (const { tile, png } of result.tiles) {
            fs.writeFileSync(path.join(ROOT, 'build', `nine-${result.id}-${tile.index}.png`), Buffer.from(png, 'base64'));
            if (result.id < 4) context.drawImage(referenceTile(tile), 64 + tile.x * 8 + (result.id - 1) * 240, 64 + tile.y * 8, tile.width * 8, tile.height * 8);
        }
    }
    const slices = cases.find(result => result.id === 3).tiles;
    const rounded = roundedTexture(slices);
    context.drawImage(rounded, 784, 64, 160, 128);
    context.drawImage(roundedTexture(slices, 128), 1024, 64, 160, 128);
    context.drawImage(rounded, 64, 320);
    const gradient = api.createNewCanvas(20, 16);
    const gradientContext = gradient.getContext('2d');
    const gradientPixels = gradientContext.createImageData(20, 16);
    const cosine = Math.cos(Math.PI / 6), sine = Math.sin(Math.PI / 6);
    const length = 20 * cosine + 16 * sine;
    for (let y = 0; y < 16; y++) {
        for (let x = 0; x < 20; x++) {
            const t = Math.max(0, Math.min(1, 0.5 + ((x + 0.5 - 10) * cosine - (y + 0.5 - 8) * sine) / length));
            const i = (y * 20 + x) * 4;
            gradientPixels.data[i] = Math.floor(255 * (1 - t) + 0.5);
            gradientPixels.data[i + 2] = Math.floor(255 * t + 0.5);
            gradientPixels.data[i + 3] = 255;
        }
    }
    gradientContext.putImageData(gradientPixels, 0, 0);
    context.drawImage(gradient, 304, 320);
    context.fillStyle = '#00ff00';
    context.fillRect(782, 321, 20, 16);
    fs.writeFileSync(path.join(ROOT, 'build/visuals-reference.png'), expected.toBuffer('image/png'));
    const regions = [
        ['normal', 64, 64, 112, 80], ['undersized', 304, 64, 24, 16],
        ['DPR2', 544, 64, 160, 128], ['rounded', 784, 64, 160, 128],
        ['transparent rounded', 1024, 64, 160, 128],
        ['SDK rounded nine-patch', 64, 320, 20, 16],
        ['SDK arbitrary-angle gradient', 304, 320, 20, 16],
        ['SDK shadow offset', 780, 319, 24, 20]
    ];
    for (const [name, x, y, width, height] of regions) {
        const got = actualContext.getImageData(x, y, width, height).data;
        const want = context.getImageData(x, y, width, height).data;
        let maximumError = 0;
        for (let i = 0; i < got.length; i++) maximumError = Math.max(maximumError, Math.abs(got[i] - want[i]));
        assert.ok(maximumError <= 1, `SceneGraph ${name}: maximum channel error ${maximumError}`);
    }
    console.log('Visuals: native crops, eight complete SceneGraph reference regions and SDK shimmer frame-lease cleanup passed');
}

main().catch(error => {
    console.error(error);
    process.exitCode = 1;
});
