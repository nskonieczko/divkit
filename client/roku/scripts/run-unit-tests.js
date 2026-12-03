'use strict';
// Builds a Rooibos test channel and runs it headlessly with brs-node.
// Usage: node scripts/run-unit-tests.js [--project bsconfig.test.json] [--verbose]
const fs = require('fs');
const path = require('path');
const { ROOT, bsc, zipDir, runBrs } = require('./lib');

const args = process.argv.slice(2);
const projIdx = args.indexOf('--project');
const project = projIdx >= 0 ? args[projIdx + 1] : 'bsconfig.test.json';
const config = JSON.parse(fs.readFileSync(path.join(ROOT, project), 'utf8'));
const stagingDir = path.join(ROOT, config.stagingDir);

bsc(project);
// Canonical component libraries are not auto-loaded as global source by the simulator.
// Rooibos needs the same helper closure as the production component, not just bsc imports.
const sceneFile = path.join(stagingDir, 'components/rooibos/RooibosScene.xml');
const libraries = [
    'DKVPixel.bs', 'DKVPixelShadow.bs', 'DKVPixelResources.bs',
    'DKVGifDecoder.bs', 'DKXShimmerRender.bs', 'DKXShimmer.bs'
].map(file => `components/divkit/render/${file.replace(/\.bs$/, '.brs')}`)
    .filter(file => fs.existsSync(path.join(stagingDir, file)));
if (libraries.length && fs.existsSync(sceneFile)) {
    const scripts = libraries.map(file => `    <script type="text/brightscript" uri="pkg:/${file}" />`).join('\n');
    fs.writeFileSync(sceneFile, fs.readFileSync(sceneFile, 'utf8').replace('</component>', scripts + '\n</component>'));
}
const zip = stagingDir.replace(/\/$/, '') + '.zip';
zipDir(stagingDir, zip);
const { out } = runBrs(zip);
const verbose = args.includes('--verbose');
const lines = out.split('\n');
const report = lines.filter(l => verbose || /^\s*(Total|Passed|Crashed|Failed|Ignored|Time|RESULT):|\[Rooibos Result\]|\bFAIL\b|Crash/.test(l));
process.stdout.write(report.join('\n') + '\n');
if (!/\[Rooibos Result\]: PASS/.test(out)) {
    if (!verbose) {
        process.stdout.write(out.slice(-20000));
    }
    process.exit(1);
}
