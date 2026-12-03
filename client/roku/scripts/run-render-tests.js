'use strict';
// Headless render smoke test: renders every self-contained card of test_data/snapshot_test_data
// and test_data/samples with the Roku renderer in brs-node (no crash, sane bounds, node reuse,
// D-pad navigation) and compares failures with tests/render_known_failures.json.
// Templates and expressions are resolved by the real card runtime before rendering.
// Usage: node scripts/run-render-tests.js [--verbose] [--filter <substring>] [--update-known]
const fs = require('fs');
const path = require('path');
const { ROOT, bsc, zipDir, runBrs } = require('./lib');

const args = process.argv.slice(2);
const verbose = args.includes('--verbose');
const filterIdx = args.indexOf('--filter');
const filter = filterIdx >= 0 ? args[filterIdx + 1] : null;
const updateKnown = args.includes('--update-known');

const PROJECT = 'test-runners/render/bsconfig.json';
const KNOWN_FILE = path.join(ROOT, 'tests', 'render_known_failures.json');
const STAGING = path.join(ROOT, 'build', 'render-smoke');
const DATA_ROOT = path.resolve(ROOT, '..', '..', 'test_data');
const SOURCES = ['snapshot_test_data', 'samples'];

function walk(dir, out) {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
        const full = path.join(dir, entry.name);
        if (entry.isDirectory()) {
            walk(full, out);
        } else if (entry.name.endsWith('.json')) {
            out.push(full);
        }
    }
    return out;
}

function skipReason(text, json) {
    if (!json || !json.card || !Array.isArray(json.card.states) || !json.card.states.length) {
        return 'no card states';
    }
    return null;
}

const cards = [];
const skipped = {};
for (const src of SOURCES) {
    for (const file of walk(path.join(DATA_ROOT, src), []).sort()) {
        const id = path.relative(DATA_ROOT, file).split(path.sep).join('/');
        if (filter && !id.includes(filter)) {
            continue;
        }
        const text = fs.readFileSync(file, 'utf8');
        let json = null;
        try {
            json = JSON.parse(text);
        } catch (e) {
            json = null;
        }
        const reason = skipReason(text, json);
        if (reason) {
            skipped[reason] = (skipped[reason] || 0) + 1;
            continue;
        }
        cards.push({ id, text });
    }
}

bsc(PROJECT);
const cardsDir = path.join(STAGING, 'smoke', 'cards');
fs.rmSync(path.join(STAGING, 'smoke'), { recursive: true, force: true });
fs.mkdirSync(cardsDir, { recursive: true });
const names = new Map();
cards.forEach((card, i) => {
    const name = `${String(i).padStart(4, '0')}.json`;
    names.set(name, card.id);
    fs.writeFileSync(path.join(cardsDir, name), card.text);
});
const zip = STAGING + '.zip';
let status = 0;
let out = '';
const allNames = [...names.keys()];
// Each simulation has its own SceneGraph heap; bound it independently of corpus size.
for (let offset = 0; offset < allNames.length; offset += 80) {
    fs.writeFileSync(path.join(STAGING, 'smoke', 'index.json'), JSON.stringify(allNames.slice(offset, offset + 80)));
    zipDir(STAGING, zip);
    const batch = runBrs(zip);
    out += batch.out;
    if (batch.status !== 0 || !batch.out.includes('DKTEST|DONE')) {
        status = batch.status || 1;
        break;
    }
}

const results = new Map();
const infos = new Map();
let done = false;
for (const line of out.split(/\r?\n/)) {
    const at = line.indexOf('DKTEST|');
    if (at < 0) {
        continue;
    }
    const parts = line.slice(at).split('|');
    if (parts[1] === 'DONE') {
        done = status === 0;
        continue;
    }
    const componentIds = { component: "DKRenderer component", view: "DivKitView component", sample: "MainScene sample" };
    const id = componentIds[parts[2]] || names.get(parts[2]);
    if (!id) {
        continue;
    }
    results.set(id, parts[1] === "PASS" ? null : parts.slice(3).join("|") || "unknown");
    if (parts[1] === "PASS") { infos.set(id, parts.slice(3).join("|")); }
}

// Cards that never reported crashed the whole channel.
if (!results.has("DKRenderer component")) { results.set("DKRenderer component", done ? "no result" : "channel crashed"); }
if (!results.has("DivKitView component")) { results.set("DivKitView component", done ? "no result" : "channel crashed"); }
if (!results.has("MainScene sample")) { results.set("MainScene sample", done ? "no result" : "channel crashed"); }
for (const id of names.values()) {
    if (!results.has(id)) {
        results.set(id, done ? 'no result' : 'channel crashed before this card');
    }
}
if (!done) {
    process.stdout.write(out.slice(-4000) + '\n');
    console.error(`Render smoke channel did not finish (exit status ${status}).`);
}

const known = fs.existsSync(KNOWN_FILE) ? JSON.parse(fs.readFileSync(KNOWN_FILE, 'utf8')) : { failures: [] };
const knownMap = new Map(known.failures.map(it => [it.id, it.reason]));
const failures = [...results.entries()].filter(([, reason]) => reason !== null);
const unexpected = failures.filter(([id]) => !knownMap.has(id));
const fixed = [...knownMap.keys()].filter(id => results.has(id) && results.get(id) === null);

for (const [id, reason] of results) {
    if (verbose || reason !== null) {
        console.log(`${reason === null ? 'ok  ' : 'FAIL'} ${id}${reason === null ? " " + (infos.get(id) || "") : ": " + reason}`);
    }
}
for (const [id, reason] of unexpected) {
    console.log(`UNEXPECTED ${id}: ${reason}`);
}
for (const id of fixed) {
    console.log(`FIXED (remove from known failures) ${id}`);
}

const total = results.size;
const passed = total - failures.length;
const skippedText = Object.entries(skipped).map(([k, v]) => `${v} ${k}`).join(', ') || 'none';
console.log(`\nRender smoke tests: ${passed}/${total} passed (${(100 * passed / Math.max(total, 1)).toFixed(2)}%), ` +
    `${failures.length} failed (${failures.length - unexpected.length} known, ${unexpected.length} unexpected); skipped: ${skippedText}`);

if (updateKnown) {
    const list = failures.map(([id, reason]) => ({ id, reason })).sort((a, b) => a.id.localeCompare(b.id));
    fs.writeFileSync(KNOWN_FILE, JSON.stringify({ ...known, failures: list }, null, 2) + '\n');
    console.log(`Updated ${path.relative(ROOT, KNOWN_FILE)}`);
}

process.exit(unexpected.length || !done ? 1 : 0);
