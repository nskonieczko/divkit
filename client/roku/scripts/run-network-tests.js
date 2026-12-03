'use strict';
const fs = require('fs');
const path = require('path');
const http = require('http');
const { spawn } = require('child_process');
const assert = require('assert/strict');
const { ROOT, bsc, zipDir } = require('./lib');

async function main() {
    bsc('test-runners/network/bsconfig.json');
    const requests = [];
    const server = http.createServer((request, response) => {
        let body = '';
        request.on('data', chunk => { body += chunk; });
        request.on('end', () => {
            requests.push({ path: request.url, method: request.method, headers: request.headers, body });
            response.setHeader('Content-Type', 'application/json');
            if (request.url === '/patch') {
                response.end(JSON.stringify({ changes: [{ id: 'target', items: [{
                    type: 'container', id: 'form',
                    variables: [{ name: 'typed', type: 'integer', value: 12 }],
                    items: [{ type: 'text', text: 'downloaded' }]
                }] }] }));
            } else if (request.url === '/submit') {
                response.end('{}');
            } else if (request.url === '/lottie') {
                response.end(JSON.stringify({
                    v: '5.7.4', w: 16, h: 16, fr: 30, ip: 0, op: 30,
                    layers: [{ ty: 1, ind: 1, ip: 0, op: 30, st: 0, sw: 16, sh: 16, sc: '#ff0000',
                        ks: { o: { k: 100 }, a: { k: [0, 0] }, p: { k: [0, 0] },
                            s: { k: [100, 100] }, r: { k: 0 } } }]
                }));
            } else if (request.url === '/gif') {
                response.setHeader('Content-Type', 'image/gif');
                response.end(fs.readFileSync(path.join(ROOT,
                    'src/source/tests/render/fixtures/gif/loop-finite.gif')));
            } else {
                response.writeHead(503);
                response.end('{}');
            }
        });
    });
    await new Promise((resolve, reject) => {
        server.once('error', reject);
        server.listen(0, '127.0.0.1', resolve);
    });
    try {
        const staging = path.join(ROOT, 'build/network');
        fs.writeFileSync(path.join(staging, 'network.json'), JSON.stringify({
            base: `http://127.0.0.1:${server.address().port}`
        }));
        const zip = staging + '.zip';
        zipDir(staging, zip);
        const { code, output } = await new Promise((resolve, reject) => {
            const child = spawn(path.join(ROOT, 'node_modules/.bin/brs-cli'), [zip], { cwd: ROOT });
            let output = '';
            const timeout = setTimeout(() => {
                child.kill();
                reject(new Error('Network tests timed out'));
            }, 90000);
            child.on('error', error => { clearTimeout(timeout); reject(error); });
            child.stdout.on('data', chunk => { output += chunk; });
            child.stderr.on('data', chunk => { output += chunk; });
            child.on('close', code => { clearTimeout(timeout); resolve({ code, output }); });
        });
        const results = output.split(/\r?\n/).filter(line => line.includes('DKNET|'));
        process.stdout.write(results.join('\n') + '\n');
        assert.equal(code, 0, output.slice(-5000));
        assert.deepEqual(results.map(line => line.slice(line.indexOf('DKNET|'))), [
            'DKNET|PASS|download', 'DKNET|PASS|submit', 'DKNET|PASS|failure',
            'DKNET|PASS|lottie', 'DKNET|PASS|asset_failure',
            'DKNET|PASS|gif_package', 'DKNET|PASS|gif_http', 'DKNET|PASS|gif_failure'
        ], output.slice(-5000));
        assert.deepEqual(requests.map(({ path, method }) => ({ path, method })), [
            { path: '/patch', method: 'GET' },
            { path: '/submit', method: 'POST' },
            { path: '/fail', method: 'GET' },
            { path: '/lottie', method: 'GET' },
            { path: '/asset-fail', method: 'GET' },
            { path: '/gif', method: 'GET' },
            { path: '/gif-fail', method: 'GET' }
        ]);
        assert.deepEqual(JSON.parse(requests[1].body), { status: 1, typed: 12 });
        assert.equal(requests[1].headers['content-type'], 'application/json');
        assert.equal(requests[1].headers['x-test'], 'Roku');
        console.log('Network/media Task tests: 8/8 passed with real loopback HTTP and packaged GIF');
    } finally {
        await new Promise(resolve => server.close(resolve));
    }
}

main().catch(error => {
    console.error(error);
    process.exitCode = 1;
});
