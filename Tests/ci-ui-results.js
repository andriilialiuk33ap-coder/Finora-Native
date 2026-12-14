'use strict';
// Match XCTest method identities to the plan as well as the xcresult counts.
const fs = require('node:fs');
const assert = require('node:assert/strict');
function unique(names) {
  assert(names.length && names.every(n => /^test\w+$/.test(n)), 'Missing or invalid UI method names');
  assert.equal(new Set(names).size, names.length, 'Duplicate UI test');
  return [...names].sort();
}
function attempt(log, summary) {
  const passed = [], failed = [];
  for (const m of log.matchAll(/Test Case '-\[(?:FinamiUITests\.)?FinamiUITests (test\w+)\]' (passed|failed)\b/g)) {
    (m[2] === 'passed' ? passed : failed).push(m[1]);
  }
  assert.equal(summary.skippedTests, 0, 'Skipped UI tests');
  assert.equal(summary.passedTests, passed.length, 'Passed names disagree with xcresult');
  assert.equal(summary.failedTests, failed.length, 'Failed names disagree with xcresult');
  return {names: unique(passed.concat(failed)), failed: failed.sort()};
}
function verify(expected, first, retried, retry) {
  assert.deepEqual(first.names, unique(expected), 'Unexpected UI method set');
  assert.deepEqual(first.failed, [...retried].sort(), 'Retry list must match failures');
  if (retried.length) {
    assert(retried.length <= 5 && retry, 'Missing retry or too many failures');
    assert.deepEqual(retry.names, first.failed, 'Retry ran different tests');
    assert.deepEqual(retry.failed, [], 'Retry failed');
  } else assert(!retry, 'Unexpected retry');
  return first.names;
}
function combine(parts, methods, sha) {
  assert(sha && parts.length === 4);
  const actual = parts.flatMap((p, i) => {
    assert.equal(p.sha, sha, 'Mismatched source commit');
    assert.equal(p.part, i+1);
    assert.equal(p.failed, 0);
    assert.equal(p.skipped, 0);
    assert.equal(p.passed, p.names.length);
    if (p.retried.length) console.log('::warning::Passed on retry: '+unique(p.retried).join(', '));
    return unique(p.names);
  });
  assert.deepEqual(unique(actual), unique(methods), 'Coverage differs from Swift source');
  return actual.length;
}
function run(mode) {
  const read = file => fs.readFileSync(file,'utf8');
  const sha = process.env.GITHUB_SHA;
  assert(sha);
  if (mode === 'gate') {
    const methods = Array.from(read('UITests/FinamiUITests.swift').matchAll(/^\s*func (test\w+)\s*\(/gm), m => m[1]);
    const parts = [1,2,3,4].map(i => JSON.parse(read('parts/Finami-UI-Gate-'+i+'/part-result.json')));
    console.log('All '+combine(parts, methods, sha)+' distinct UI tests passed.');
    return;
  }
  assert.equal(mode,'part');
  const get = file => read('simulator-results/'+file);
  const lines = file => get(file).split(/\r?\n/).map(x=>x.trim()).filter(Boolean);
  const expected = lines('shard-tests.txt').map(s => s.replace(/^-only-testing:FinamiUITests\/FinamiUITests\//,''));
  assert.equal(expected.length, Number(get('shard-count.txt')));
  const load = suffix => attempt(get('ui-tests'+suffix+'.log'),JSON.parse(get('test-summary'+suffix+'.json')));
  const retried = fs.existsSync('simulator-results/retried-tests.txt') ? lines('retried-tests.txt') : [];
  const names = verify(expected, load(''), retried, retried.length ? load('-retry') : null);
  const proof = {sha, part:Number(process.env.PART), names, retried, passed:names.length, failed:0, skipped:0};
  fs.writeFileSync('simulator-results/part-result.json', JSON.stringify(proof)+'\n');
  console.log('Verified '+names.length+' UI tests, '+retried.length+' retried.');
}
module.exports = {attempt,verify,combine};
if (require.main === module) run(process.argv[2]);
