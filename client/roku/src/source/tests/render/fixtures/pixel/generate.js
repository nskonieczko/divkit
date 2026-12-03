'use strict';
// Independent references from the existing node-canvas/Cairo renderer.
// Run from client/roku: node src/source/tests/render/fixtures/pixel/generate.js
// Gaussian reference uses the full 2-D formula, not separable implementation.
const fs = require('fs');
const path = require('path');
const { createCanvas } = require('canvas');

const cases = [
    { name: 'non-square-30deg', width: 7, height: 3, angle: 30, colors: ['#000000', '#FFFFFF'] },
    { name: 'non-square-137deg', width: 5, height: 3, angle: 137, colors: ['#FF0000', '#0000FF'] },
    { name: 'radial-outside', width: 4, height: 3, center: [-1, 1], radius: Math.sqrt(29), colors: ['#000000', '#FFFFFF'] }
];
const references = cases.map(test => {
    const canvas = createCanvas(test.width, test.height);
    const context = canvas.getContext('2d');
    let gradient;
    let background;
    if (test.center) {
        gradient = context.createRadialGradient(...test.center, 0, ...test.center, test.radius);
        background = {
            type: 'radial_gradient', colors: test.colors,
            center_x: { type: 'fixed', value: -1, unit: 'px' },
            center_y: { type: 'fixed', value: 1, unit: 'px' },
            radius: { type: 'relative', value: 'farthest_corner' }
        };
    } else {
        const dx = Math.cos(test.angle * Math.PI / 180);
        const dy = -Math.sin(test.angle * Math.PI / 180);
        const half = (Math.abs(test.width * dx) + Math.abs(test.height * dy)) / 2;
        gradient = context.createLinearGradient(
            test.width / 2 - dx * half, test.height / 2 - dy * half,
            test.width / 2 + dx * half, test.height / 2 + dy * half
        );
        background = { type: 'gradient', colors: test.colors, angle: test.angle };
    }
    // Cairo uses straight-alpha interpolation; restrict this renderer oracle to
    // opaque gradients. Premultiplied transparent cases have analytic tests.
    test.colors.forEach((color, i) => gradient.addColorStop(i / (test.colors.length - 1), color));
    context.fillStyle = gradient;
    context.fillRect(0, 0, test.width, test.height);
    fs.writeFileSync(path.join(__dirname, `${test.name}.png`), canvas.toBuffer('image/png'));
    return {
        name: test.name,
        job: { kind: 'gradient', width: test.width, height: test.height, background },
        rgba: Buffer.from(context.getImageData(0, 0, test.width, test.height).data).toString('hex')
    };
});
fs.writeFileSync(path.join(__dirname, 'canvas.json'), JSON.stringify(references, null, 2) + '\n');
const field = [];
for (let y = -4; y <= 4; y++) {
    for (let x = -4; x <= 4; x++) field.push(Math.exp(-(x * x + y * y) / 2));
}
const normalization = field.reduce((sum, value) => sum + value, 0);
fs.writeFileSync(path.join(__dirname, 'gaussian.json'), JSON.stringify({
    reference: '2-D exp(-(x*x+y*y)/2), sigma=1, normalized on [-4,4]^2, alpha8 nearest',
    alpha: field.map(value => Math.round(255 * value / normalization))
}, null, 2) + '\n');

// Independently integrate circular clipping as horizontal spans over 16384
// subrows per pixel, then convolve with the full 2-D exponential field.
function coverage(width, height, radius, x, y, subrows) {
    let area = 0;
    for (let sub = 0; sub < subrows; sub++) {
        const sy = y + (sub + 0.5) / subrows;
        if (sy < 0 || sy > height) continue;
        const circleY = sy < radius ? radius - sy : sy > height - radius ? sy - (height - radius) : 0;
        const inset = circleY ? radius - Math.sqrt(radius * radius - circleY * circleY) : 0;
        area += Math.max(0, Math.min(x + 1, width - inset) - Math.max(x, inset)) / subrows;
    }
    return area;
}
const width = 3, height = 2, radius = 0.75;
const shiftX = 0.25, shiftY = -0.5;
const outputWidth = 12, outputHeight = 11, originX = -4, originY = -5;
const shape = [];
for (let py = 0; py < outputHeight; py++) {
    for (let px = 0; px < outputWidth; px++) {
        const x = px + originX - shiftX;
        const y = py + originY - shiftY;
        shape.push(Math.round(255 * coverage(width, height, radius, x, y, 16384)));
    }
}
const rgba = [];
for (let y = 0; y < outputHeight; y++) {
    for (let x = 0; x < outputWidth; x++) {
        let alpha = 0;
        for (let ky = -4; ky <= 4; ky++) {
            for (let kx = -4; kx <= 4; kx++) {
                const sx = x + kx, sy = y + ky;
                if (sx >= 0 && sx < outputWidth && sy >= 0 && sy < outputHeight) {
                    alpha += shape[sy * outputWidth + sx] * Math.exp(-(kx * kx + ky * ky) / 2) / normalization;
                }
            }
        }
        alpha = Math.round(alpha / 255 * 128 * 0.5);
        rgba.push(...(alpha ? [64, 128, 192, alpha] : [0, 0, 0, 0]));
    }
}
fs.writeFileSync(path.join(__dirname, 'rounded-shadow.json'), JSON.stringify({
    reference: 'Independent 16384-subrow shape integral, alpha8 mask, full 2-D Gaussian sigma=1, ARGB alpha128*opacity0.5',
    job: {
        kind: 'shadow', width, height, radii: { tl: radius, tr: radius, br: radius, bl: radius },
        shadow: {
            blur: 2, color: '#804080C0', alpha: 0.5,
            offset: { x: { value: shiftX, unit: 'px' }, y: { value: shiftY, unit: 'px' } }
        }
    },
    bounds: [outputWidth, outputHeight, originX, originY],
    rgba: Buffer.from(rgba).toString('hex')
}, null, 2) + '\n');
const largeCorners = [[540, 158, 158], [2000, 585, 585], [2000, 1, 1910], [2000, 1999, 0]];
fs.writeFileSync(path.join(__dirname, 'large-corners.json'), JSON.stringify(largeCorners.map(([radius, x, y]) => ({
    radius, x, y, coverage: coverage(radius * 2, radius * 2, radius, x, y, 1048576)
})), null, 2) + '\n');
