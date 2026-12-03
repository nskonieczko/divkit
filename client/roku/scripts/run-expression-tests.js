'use strict';
// Runs DivKit's shared expression tests (test_data/expression_test_data) against the Roku
// expression engine headlessly in brs-node and compares failures with the known-failures list.
// Usage: node scripts/run-expression-tests.js [--verbose] [--file <name.json>] [--update-known]
const fs = require('fs');
const path = require('path');
const { ROOT, bsc, zipDir, runBrs } = require('./lib');

const args = process.argv.slice(2);
const verbose = args.includes('--verbose');
const fileIdx = args.indexOf('--file');
const onlyFile = fileIdx >= 0 ? args[fileIdx + 1] : null;
const updateKnown = args.includes('--update-known');

const PROJECT = 'test-runners/expressions/bsconfig.json';
const KNOWN_FILE = path.join(ROOT, 'tests', 'expression_known_failures.json');
const STAGING = path.join(ROOT, 'build', 'expr-shared');

bsc(PROJECT);
const zip = STAGING + '.zip';
zipDir(STAGING, zip);
const { status, out } = runBrs(zip, ['-n']);

const perFile = new Map();
const failures = new Map();
let done = false;
for (const line of out.split(/\r?\n/)) {
    if (!line.startsWith('DKTEST|')) {
        continue;
    }
    const parts = line.split('|');
    if (parts[1] === 'DONE') {
        done = true;
        continue;
    }
    const [, kind, file, index, actual, expected] = parts;
    if (onlyFile && file !== onlyFile) {
        continue;
    }
    const stat = perFile.get(file) || { passed: 0, failed: 0 };
    if (kind === 'PASS') {
        stat.passed++;
    } else {
        stat.failed++;
        failures.set(`${file}#${index}`, { actual, expected });
    }
    perFile.set(file, stat);
}

if (!done) {
    process.stdout.write(out.slice(-5000) + '\n');
    console.error(`Expression test channel did not finish (exit status ${status}).`);
    process.exit(1);
}

const known = fs.existsSync(KNOWN_FILE) ? JSON.parse(fs.readFileSync(KNOWN_FILE, 'utf8')) : { failures: [] };
const knownMap = new Map(known.failures.map(it => [it.id, it.reason]));

let passed = 0;
let total = 0;
const files = [...perFile.keys()].sort();
for (const file of files) {
    const { passed: p, failed: f } = perFile.get(file);
    passed += p;
    total += p + f;
    if (verbose || f) {
        console.log(`${f ? 'FAIL' : 'ok  '} ${file}: ${p}/${p + f}`);
    }
}

const unexpected = [...failures.keys()].filter(id => !knownMap.has(id));
const fixed = [...knownMap.keys()].filter(id => !failures.has(id) && (!onlyFile || id.startsWith(onlyFile + '#')));

for (const id of unexpected) {
    const { actual, expected } = failures.get(id);
    console.log(`UNEXPECTED ${id}\n    actual:   ${actual}\n    expected: ${expected}`);
}
for (const id of fixed) {
    console.log(`FIXED (remove from known failures) ${id}`);
}

console.log(`\nShared expression tests: ${passed}/${total} passed (${(100 * passed / Math.max(total, 1)).toFixed(2)}%), ` +
    `${failures.size} failed (${failures.size - unexpected.length} known, ${unexpected.length} unexpected)`);

if (updateKnown) {
    const list = [...failures.keys()].sort().map(id => ({ id, reason: knownMap.get(id) || 'TODO' }));
    fs.writeFileSync(KNOWN_FILE, JSON.stringify({ ...known, failures: list }, null, 2) + '\n');
    console.log(`Updated ${path.relative(ROOT, KNOWN_FILE)}`);
}

process.exit(unexpected.length ? 1 : 0);
