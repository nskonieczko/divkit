'use strict';
const fs = require('fs');
const path = require('path');
const { isDeepStrictEqual } = require('util');
const { ROOT, bsc, zipDir, runBrs } = require('./lib');

const knownFile = path.join(ROOT, 'tests/integration_known_failures.json');
const known = fs.existsSync(knownFile) ? JSON.parse(fs.readFileSync(knownFile, 'utf8')) : { failures: [] };
const args = process.argv.slice(2);
const filterIndex = args.indexOf('--file');
const filter = filterIndex < 0 ? null : args[filterIndex + 1];
bsc('test-runners/integration/bsconfig.json');
const staging = path.join(ROOT, 'build/integration-shared');
zipDir(staging, staging + '.zip');
const { out, status } = runBrs(staging + '.zip', ['-n']);
if (!out.includes('DKINT|DONE')) {
    console.error(out.slice(-8000));
    throw new Error(`Integration runner did not complete (${status})`);
}
const failures = [];
let total = 0;
const received = new Set();
const expectedIds = new Set();
function discover(dir, prefix = '') {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
        const name = prefix + entry.name;
        if (entry.isDirectory()) discover(path.join(dir, entry.name), name + '/');
        else if (name.endsWith('.json') && (!filter || name.includes(filter))) {
            const data = JSON.parse(fs.readFileSync(path.join(dir, entry.name), 'utf8'));
            (data.steps ? [data] : data.cases || []).forEach((item, index) => {
                if (!item.platforms || item.platforms.includes('web')) expectedIds.add(`${name}#${index}`);
            });
        }
    }
}
discover(path.resolve(ROOT, '../../test_data/integration_test_data'));
const canonical = value => {
    if (Array.isArray(value)) return value.map(canonical);
    if (value && typeof value === 'object') return Object.fromEntries(Object.keys(value).sort().map(k => [k, canonical(value[k])]));
    return value;
};
for (const line of out.split(/\r?\n/)) {
    if (!line.startsWith('DKINT|{')) continue;
    const result = JSON.parse(line.slice(6));
    if (filter && !result.file.includes(filter)) continue;
    const id = `${result.file}#${result.index}`;
    if (received.has(id) || !expectedIds.has(id)) throw new Error(`Unexpected or duplicate result: ${id}`);
    received.add(id);
    total++;
    const errors = [];
    if (result.crash) errors.push(`CRASH: ${result.crash}`);
    for (const step of result.steps || []) {
        let actual = step.actual;
        let expected = step.expected;
        if (step.kind === 'variable') {
            actual = actual && { type: actual.t, value: actual.v };
            if (expected.type === 'unordered_array') {
                expected = { type: 'array', value: expected.value.map(canonical).sort((a, b) => JSON.stringify(a).localeCompare(JSON.stringify(b))) };
                if (actual && Array.isArray(actual.value)) actual.value = actual.value.map(canonical).sort((a, b) => JSON.stringify(a).localeCompare(JSON.stringify(b)));
            }
            if (expected.type === 'boolean' && (expected.value === 0 || expected.value === 1)) expected.value = Boolean(expected.value);
        }
        if (!isDeepStrictEqual(canonical(actual), canonical(expected))) errors.push(`${step.name || step.kind}: ${JSON.stringify(actual)} != ${JSON.stringify(expected)}`);
    }
    if (errors.length) failures.push({ id: `${result.file}#${result.index}`, reason: errors.join('; ') });
}
if (!total) throw new Error('No integration cases ran');
for (const id of expectedIds) {
    if (!received.has(id)) throw new Error(`Missing integration case: ${id}`);
}
const knownIds = new Set(known.failures.map(f => f.id));
const unexpected = failures.filter(f => !knownIds.has(f.id));
for (const f of unexpected) console.log(`${f.id}: ${f.reason}`);
for (const f of known.failures) {
    if ((!filter || f.id.includes(filter)) && !failures.some(it => it.id === f.id)) console.log(`FIXED ${f.id}`);
}
if (args.includes('--update-known')) fs.writeFileSync(knownFile, JSON.stringify({ failures }, null, 2) + '\n');
console.log(`Shared integration tests: ${total - failures.length}/${total} passed; ${failures.length} failed, ${unexpected.length} unexpected`);
process.exitCode = unexpected.length ? 1 : 0;
