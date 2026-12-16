'use strict';
// Match XCTest method identities to the plan as well as the xcresult counts.
// One reading of a run serves both the choice of retries and the final check (build 49435696778: a test stopped by
// its time allowance printed no "failed" line, but the xcresult summary listed it, and the two disagreed).
const fs = require('node:fs');
const assert = require('node:assert/strict');
// More first-run failures than this mean a real break, not a slow simulator.
const MAX_FAILED = 5;
// Build 49542916488: when the simulator dies, xcresult also counts the test runner's own error as a failed "test".
// It names no test; the tests it cut short are unfinished and owed like any other.
const RUNNER_ERROR = /^FinamiUITests-Runner \(\d+\) encountered an error$/;
function unique(names) {
  assert(names.length && names.every(n => /^test\w+$/.test(n)), 'Missing or invalid UI method names');
  assert.equal(new Set(names).size, names.length, 'Duplicate UI test');
  return [...names].sort();
}
function logged(log, result) {
  return Array.from(log.matchAll(/Test Case '-\[(?:FinamiUITests\.)?FinamiUITests (test\w+)\]' (passed|failed)\b/g))
    .filter(m => m[2] === result).map(m => m[1]);
}
// Per-test results of `xcresulttool get test-results tests`: name -> result. A name seen twice is "Duplicate".
function xcodeResults(tree) {
  if (!tree) return null;
  const results = new Map();
  const walk = node => {
    if (Array.isArray(node)) { node.forEach(walk); return; }
    if (!node || typeof node !== 'object') return;
    const m = node.nodeType === 'Test Case' && /^(test\w+)(?:\(\))?$/.exec(String(node.name || ''));
    if (m) {
      const result = String(node.result || '');
      results.set(m[1], results.has(m[1]) ? 'Duplicate' : result);
    }
    for (const value of Object.values(node)) if (value && typeof value === 'object') walk(value);
  };
  walk(tree);
  // Not proven on a Mac yet: an unexpected shape with no test cases counts as no per-test results at all.
  return results.size ? results : null;
}
// The first run, read by the rule of 16.12 (build 49643571058: the log said "passed" where xcresult had a time-out,
// and the check stopped instead of running three tests again). A test counts as passed only when the log says so once,
// nothing names it failed or stopped by its time allowance, and Xcode's own per-test result says Passed. Every other test
// that started is doubtful and runs again, at most MAX_FAILED of them; a retry must then pass cleanly. Without Xcode's
// per-test results any disagreement stops the part, as on 15.12: numbers alone never decide which tests passed (ChatGPT, 16.12).
function reading(log, summary, tree) {
  const passedLines = logged(log, 'passed'), failedLines = logged(log, 'failed');
  // A test logged as passed after its time allowance ran out (build 136) is not a clean pass.
  const stopped = stoppedByTime(log);
  const doubtful = new Set(failedLines.concat(stopped));
  const notes = [];
  let runner = 0;
  for (const f of summary.testFailures || []) {
    if (f.targetName !== undefined) assert.equal(f.targetName, 'FinamiUITests', 'Failure outside the UI tests: ' + f.targetName);
    if (RUNNER_ERROR.test(String(f.testName || ''))) { runner += 1; continue; }
    const name = String(f.testName || '').replace(/\(\)$/, '');
    assert(/^test\w+$/.test(name), 'Invalid failed test name: ' + f.testName);
    doubtful.add(name);
  }
  assert.equal(summary.skippedTests, 0, 'Skipped UI tests');
  const xcode = xcodeResults(tree);
  const started = new Set(passedLines.concat([...doubtful], xcode ? [...xcode.keys()] : []));
  const once = passedLines.filter(n => passedLines.indexOf(n) === passedLines.lastIndexOf(n));
  const passed = [...new Set(once)].filter(n => !doubtful.has(n) && (!xcode || xcode.get(n) === 'Passed'));
  for (const name of [...new Set(passedLines)].filter(n => !passed.includes(n)))
    notes.push(name + ': the log says passed, ' + (stopped.includes(name) ? 'it also ran out of time' : doubtful.has(name) ? 'it is also named failed' : !once.includes(name) ? 'more than once' : 'Xcode says ' + (xcode.get(name) || 'nothing')));
  if (!xcode) {
    if (summary.passedTests !== passed.length || summary.failedTests !== started.size - passed.length + runner)
      notes.push('the log (' + passed.length + ' clean passes) disagrees with the summary (' + summary.passedTests + ' passed, ' + summary.failedTests + ' failed)');
    assert(!notes.length, 'Results disagree and Xcode gave no per-test results: ' + notes.join('; '));
  }
  const failed = [...started].filter(n => !passed.includes(n)).sort();
  return {names: started.size ? unique([...started]) : [], passed: passed.sort(), failed, runner, notes};
}
// A test stopped by its time allowance. Its log can still say "passed" afterwards (build 136); it never counts as a pass.
function stoppedByTime(log) {
  return Array.from(log.matchAll(/-\[(?:FinamiUITests\.)?FinamiUITests (test\w+)\][^\n]*exceeded execution time allowance/g), m => m[1]);
}
function attempt(log, summary, tree) {
  const passed = logged(log, 'passed');
  const failed = new Set(logged(log, 'failed'));
  assert.equal(failed.size, logged(log, 'failed').length, 'Duplicate UI test');
  for (const name of stoppedByTime(log)) failed.add(name);
  // A test may have several failures; it counts once.
  let runner = 0;
  for (const f of summary.testFailures || []) {
    if (f.targetName !== undefined) assert.equal(f.targetName, 'FinamiUITests', 'Failure outside the UI tests: ' + f.targetName);
    if (RUNNER_ERROR.test(String(f.testName || ''))) { runner += 1; continue; }
    const name = String(f.testName || '').replace(/\(\)$/, '');
    assert(/^test\w+$/.test(name), 'Invalid failed test name: ' + f.testName);
    failed.add(name);
  }
  for (const name of passed) assert(!failed.has(name), 'Contradictory result for ' + name);
  assert.equal(summary.skippedTests, 0, 'Skipped UI tests');
  assert.equal(summary.passedTests, passed.length, 'Passed names disagree with xcresult');
  assert.equal(summary.failedTests, failed.size + runner, 'Failed names disagree with xcresult');
  const xcode = xcodeResults(tree);
  if (xcode) {
    // The same tests, each once, with the same result (ChatGPT, 16.12: an extra or a repeated name was accepted).
    assert.deepEqual([...xcode.keys()].sort(), [...new Set(passed.concat([...failed]))].sort(), 'Xcode names other tests than the log');
    for (const name of passed.concat([...failed]))
      assert.equal(xcode.get(name), passed.includes(name) ? 'Passed' : 'Failed', 'Xcode disagrees about ' + name);
  }
  // A run stopped before its first result has no names; everything is then still owed.
  const names = passed.concat([...failed]);
  return {names: names.length ? unique(names) : [], passed: [...passed].sort(), failed: [...failed].sort(), runner};
}
// What must run again: failed and unfinished tests, or the whole part when the first result cannot be read.
function plan(expected, first, log) {
  const all = unique(expected);
  if (!first) {
    // A test stopped by its time allowance has no "failed" line; its error line names it.
    const failed = new Set(logged(log || '', 'failed').concat(Array.from((log || '').matchAll(
      /-\[(?:FinamiUITests\.)?FinamiUITests (test\w+)\][^\n]*exceeded execution time allowance/g), m => m[1])));
    assert(failed.size <= MAX_FAILED, 'Too many failures to retry: ' + failed.size);
    return all;
  }
  for (const name of first.names) assert(all.includes(name), 'Unknown UI test ' + name);
  assert(first.failed.length <= MAX_FAILED, 'Too many failures to retry: ' + first.failed.length);
  return all.filter(name => !first.passed.includes(name));
}
function verify(expected, first, retried, retry) {
  const all = unique(expected);
  const owed = plan(expected, first, '');
  assert.deepEqual([...retried].sort(), owed, 'Retry list must match failed and unfinished tests');
  if (owed.length) {
    assert(retry, 'Missing retry');
    assert.deepEqual(retry.names, owed, 'Retry ran different tests');
    assert.deepEqual(retry.failed, [], 'Retry failed');
    assert.equal(retry.runner, 0, 'The test runner failed during the retry');
  } else assert(!retry, 'Unexpected retry');
  return all;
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
  const dir = 'simulator-results/';
  const get = file => read(dir+file);
  const lines = file => get(file).split(/\r?\n/).map(x=>x.trim()).filter(Boolean);
  const expected = lines('shard-tests.txt').map(s => s.replace(/^-only-testing:FinamiUITests\/FinamiUITests\//,''));
  assert.equal(expected.length, Number(get('shard-count.txt')));
  // Per-test results are optional: an older runner or a failed xcresulttool call leaves them out.
  const tree = suffix => { try { return JSON.parse(get('test-summary'+suffix+'-tests.json')); } catch { return null; } };
  const load = suffix => attempt(get('ui-tests'+suffix+'.log'),JSON.parse(get('test-summary'+suffix+'.json')),tree(suffix));
  const loadFirst = () => reading(get('ui-tests.log'),JSON.parse(get('test-summary.json')),tree(''));
  const unusable = dir+'first-run-unusable.txt';
  if (mode === 'plan') {
    // Only a missing or unreadable file repeats the whole part. Readable results that contradict each other stop here.
    let first = null, why = '', summary = null;
    if (!fs.existsSync(dir+'ui-tests.log')) why = 'no test log';
    else if (!fs.existsSync(dir+'test-summary.json')) why = 'no xcresult summary';
    else try { summary = JSON.parse(get('test-summary.json')); } catch (error) { why = 'unreadable xcresult summary: '+error.message; }
    if (summary) first = loadFirst();
    if (first && first.notes.length) console.log('::warning title=part '+process.env.PART+' results disagree::'+first.notes.join('; ')+'. These tests run again.');
    if (why) {
      fs.writeFileSync(unusable, why+'\n');
      console.log('::warning title=part '+process.env.PART+' first run unreadable::'+why+'. The whole part runs once more.');
    }
    const log = fs.existsSync(dir+'ui-tests.log') ? get('ui-tests.log') : '';
    const owed = plan(expected, first, log);
    if (first && first.runner) console.log('::warning title=part '+process.env.PART+' test runner failed::The test runner itself failed (the simulator stopped answering); its '+first.failed.length+' failed and '+(owed.length-first.failed.length)+' unfinished tests run again.');
    if (owed.length) fs.writeFileSync(dir+'retried-tests.txt', owed.join('\n')+'\n');
    console.log(owed.length ? 'To run again: '+owed.join(' ') : 'Nothing to run again.');
    return;
  }
  assert.equal(mode,'part');
  const first = fs.existsSync(unusable) ? null : loadFirst();
  const retried = fs.existsSync(dir+'retried-tests.txt') ? lines('retried-tests.txt') : [];
  const names = verify(expected, first, retried, retried.length ? load('-retry') : null);
  const proof = {sha, part:Number(process.env.PART), names, retried, passed:names.length, failed:0, skipped:0};
  fs.writeFileSync(dir+'part-result.json', JSON.stringify(proof)+'\n');
  console.log('Verified '+names.length+' UI tests, '+retried.length+' run again'+(first ? '.' : ' after an unreadable first run.'));
}
module.exports = {attempt,reading,plan,verify,combine};
if (require.main === module) {
  // The reason becomes an annotation, so «see the reason above» points at something.
  try { run(process.argv[2]); }
  catch (error) {
    const detail = error.actual !== undefined || error.expected !== undefined ? ' (got '+JSON.stringify(error.actual)+', expected '+JSON.stringify(error.expected)+')' : '';
    console.log('::error title=part '+(process.env.PART || '?')+' '+process.argv[2]+' refused::'+String(error.message).split('\n')[0]+detail);
    process.exit(1);
  }
}
