'use strict';
// Builds the Rooibos test channel and runs it headlessly with brs-node.
const path = require('path');
const { ROOT, bsc, zipDir, runBrs } = require('./lib');

bsc('bsconfig.test.json');
const zip = path.join(ROOT, 'build', 'unit.zip');
zipDir(path.join(ROOT, 'build', 'unit'), zip);
const { out } = runBrs(zip);
const verbose = process.argv.includes('--verbose');
const lines = out.split('\n');
const report = lines.filter(l => verbose || /FAIL|Crash|Error|RESULT|Rooibos Result|Total|Passed|Failed|Ignored|Time/i.test(l));
process.stdout.write(report.join('\n') + '\n');
if (!/\[Rooibos Result\]: PASS/.test(out)) {
    if (!verbose) {
        process.stdout.write(out.slice(-20000));
    }
    process.exit(1);
}
