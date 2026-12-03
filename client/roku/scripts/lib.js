'use strict';
const { execFileSync, spawnSync } = require('child_process');
const fs = require('fs');
const path = require('path');

const ROOT = path.resolve(__dirname, '..');
const BIN = path.join(ROOT, 'node_modules', '.bin');

function bsc(project) {
    const res = spawnSync(path.join(BIN, 'bsc'), ['--project', project], { cwd: ROOT, encoding: 'utf8' });
    const out = (res.stdout || '') + (res.stderr || '');
    if (res.status !== 0 || /\berror\b.*BS\d+|\[error\]/i.test(out) && /error/i.test(out.split('\n').filter(l => /error/i.test(l)).join(''))) {
        if (res.status !== 0) {
            process.stdout.write(out);
            throw new Error(`bsc failed for ${project}`);
        }
    }
    return out;
}

function zipDir(dir, zipFile) {
    if (fs.existsSync(zipFile)) {
        fs.unlinkSync(zipFile);
    }
    execFileSync('zip', ['-qr', zipFile, '.'], { cwd: dir });
}

function runBrs(zipFile, extraArgs = [], opts = {}) {
    const res = spawnSync(path.join(BIN, 'brs-cli'), [...extraArgs, zipFile], {
        cwd: ROOT,
        encoding: 'utf8',
        maxBuffer: 1024 * 1024 * 512,
        timeout: opts.timeout || 30 * 60 * 1000
    });
    return { status: res.status, out: (res.stdout || '') + (res.stderr || '') };
}

module.exports = { ROOT, bsc, zipDir, runBrs };
