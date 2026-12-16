'use strict';
const assert = require('node:assert/strict');
const {attempt,reading,plan,verify,combine} = require('./ci-ui-results.js');
const log = (n, result='passed') => "Test Case '-[FinamiUITests.FinamiUITests "+n+"]' "+result+" (4.123 seconds).\n";
const ok = {passedTests:1,failedTests:0,skippedTests:0};
const first = attempt(log('testA')+log('testB','failed'), {...ok,failedTests:1});
const retry = attempt(log('testB'),ok);
assert.deepEqual(verify(['testA','testB'],first,['testB'],retry),['testA','testB']);
assert.throws(() => verify(['testA','testB'],first,[],null));
assert.throws(() => verify(['testA','testB'],first,['testB'],attempt(log('testC'),ok)));
assert.throws(() => attempt(log('testA'),{...ok,skippedTests:1}));
assert.throws(() => attempt(log('testA')+log('testA'),{...ok,passedTests:2}));
assert.throws(() => attempt('',ok));
// Build 49435696778: testC was stopped by its time allowance. Only the xcresult summary names it.
const fail = (...names) => names.map(n => ({testName: n+'()', targetName: 'FinamiUITests'}));
const stopped = attempt(log('testA')+log('testB','failed'), {passedTests:1,failedTests:2,skippedTests:0,testFailures:fail('testB','testC')});
assert.deepEqual(stopped.failed, ['testB','testC']);
// testD never started because the run was stopped.
const four = ['testA','testB','testC','testD'];
assert.deepEqual(plan(four, stopped, ''), ['testB','testC','testD']);
const again = attempt(log('testB')+log('testC')+log('testD'), {passedTests:3,failedTests:0,skippedTests:0});
assert.deepEqual(verify(four, stopped, ['testB','testC','testD'], again), four);
assert.throws(() => verify(four, stopped, ['testB','testC'], attempt(log('testB')+log('testC'), {...ok,passedTests:2})));
assert.throws(() => verify(four, stopped, ['testB','testC','testD'], attempt(log('testB')+log('testC')+log('testD','failed'), {passedTests:2,failedTests:1,skippedTests:0})));
// Several failures of one test count once; a failure outside the UI target, a contradiction or an unknown test is refused.
assert.deepEqual(attempt(log('testA')+log('testB','failed'), {...ok,failedTests:1,testFailures:fail('testB','testB')}).failed, ['testB']);
assert.throws(() => attempt(log('testA'), {...ok,failedTests:1,testFailures:[{testName:'testB()',targetName:'Other'}]}));
assert.throws(() => attempt(log('testA'), {...ok,failedTests:1,testFailures:fail('testA')}));
assert.throws(() => plan(['testA'], attempt(log('testA')+log('testZ'), {...ok,passedTests:2}), ''));
// More than five failures is a real break; an unreadable first run repeats the whole part, but not after many failures.
const six = ['testA','testB','testC','testD','testE','testF','testG'];
assert.throws(() => plan(six, attempt(log('testG')+six.slice(0,6).map(n => log(n,'failed')).join(''), {...ok,failedTests:6}), ''));
assert.deepEqual(plan(four, null, log('testA')+log('testB','failed')), four);
assert.throws(() => plan(six, null, six.slice(0,6).map(n => log(n,'failed')).join('')));
const whole = attempt(four.map(n => log(n)).join(''), {...ok,passedTests:4});
assert.deepEqual(verify(four, null, four, whole), four);
assert.throws(() => verify(four, null, ['testB','testC','testD'], again));
const methods = ['testA','testB','testC','testD'];
const parts = methods.map((name,i) => ({part:i+1, names:[name], sha:'abc', retried:[], passed:1, failed:0, skipped:0}));
assert.equal(combine(parts, methods, 'abc'),4);
assert.throws(() => combine(parts,methods,'other'));
assert.throws(() => combine(parts.slice(0,3),methods,'abc'));
assert.throws(() => combine(parts,methods.concat(['testE']),'abc'));
parts[2].names = ['testB'];
assert.throws(() => combine(parts,methods,'abc'));
// The command itself, plan then part, as the UI job runs it.
const {spawnSync} = require('node:child_process');
const os = require('node:os'), fs = require('node:fs'), path = require('node:path');
function job(files) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'finami-gate-'));
  fs.mkdirSync(path.join(root, 'simulator-results'));
  const all = {'shard-tests.txt': four.map(n => '-only-testing:FinamiUITests/FinamiUITests/'+n).join('\n')+'\n', 'shard-count.txt': '4\n', ...files};
  for (const [name, text] of Object.entries(all)) fs.writeFileSync(path.join(root, 'simulator-results', name), text);
  const run = (mode, more = {}) => {
    for (const [name, text] of Object.entries(more)) fs.writeFileSync(path.join(root, 'simulator-results', name), text);
    return spawnSync(process.execPath, [path.join(__dirname, 'ci-ui-results.js'), mode], {cwd: root, env: {...process.env, GITHUB_SHA: 'abc', PART: '1'}, encoding: 'utf8'});
  };
  const read = name => { const p = path.join(root, 'simulator-results', name); return fs.existsSync(p) ? fs.readFileSync(p, 'utf8') : null; };
  return {run, read, done: () => fs.rmSync(root, {recursive: true, force: true})};
}
const passedAll = {'ui-tests-retry.log': ['testB','testC','testD'].map(n => log(n)).join(''), 'test-summary-retry.json': JSON.stringify({passedTests:3,failedTests:0,skippedTests:0})};
let j = job({'ui-tests.log': log('testA')+log('testB','failed'), 'test-summary.json': JSON.stringify({passedTests:1,failedTests:2,skippedTests:0,testFailures:fail('testB','testC')})});
assert.equal(j.run('plan').status, 0); assert.equal(j.read('retried-tests.txt'), 'testB\ntestC\ntestD\n'); assert.equal(j.read('first-run-unusable.txt'), null);
assert.equal(j.run('part', passedAll).status, 0); assert.equal(JSON.parse(j.read('part-result.json')).passed, 4); j.done();
// ChatGPT, 15.12: a readable summary that contradicts the log was taken for an unreadable run and the part passed.
// Since 16.12 the contradicted test is doubtful: it is not counted, it runs again, and only a clean retry passes the part.
j = job({'ui-tests.log': log('testA'), 'test-summary.json': JSON.stringify({passedTests:1,failedTests:1,skippedTests:0,testFailures:fail('testA')})});
assert.equal(j.run('plan').status, 0); assert.equal(j.read('retried-tests.txt'), four.join('\n')+'\n'); assert.equal(j.read('first-run-unusable.txt'), null);
assert.notEqual(j.run('part', passedAll).status, 0);
assert.equal(j.run('part', {'ui-tests-retry.log': four.map(n => log(n)).join(''), 'test-summary-retry.json': JSON.stringify({passedTests:4,failedTests:0,skippedTests:0})}).status, 0); j.done();
// No summary: the whole part runs again and must pass in full.
j = job({'ui-tests.log': log('testA')+"<unknown>:0: error: -[FinamiUITests.FinamiUITests testB] : Test exceeded execution time allowance of 20 minutes\n"});
assert.equal(j.run('plan').status, 0); assert.equal(j.read('retried-tests.txt'), four.join('\n')+'\n');
assert.notEqual(j.run('part', passedAll).status, 0);
assert.equal(j.run('part', {'ui-tests-retry.log': four.map(n => log(n)).join(''), 'test-summary-retry.json': JSON.stringify({passedTests:4,failedTests:0,skippedTests:0})}).status, 0); j.done();
// Stopped before the first result: nothing is known, everything is owed.
j = job({'ui-tests.log': 't = 60.05s Terminate ua.finora.personal:0\n', 'test-summary.json': JSON.stringify({passedTests:0,failedTests:0,skippedTests:0})});
assert.equal(j.run('plan').status, 0); assert.equal(j.read('retried-tests.txt'), four.join('\n')+'\n'); j.done();
// Six stopped tests in a log without summary are a real break.
j = job({'ui-tests.log': six.slice(0,6).map(n => "error: -[FinamiUITests.FinamiUITests "+n+"] : Test exceeded execution time allowance of 20 minutes\n").join('')});
assert.notEqual(j.run('plan').status, 0); j.done();
// Build 49542916488, part 1: the simulator stopped booting. xcresult counted the test runner's own error as a third
// failure; it is not a test. The two failed and the unfinished tests run again; the runner error is not a test name.
const runner = {testName: 'FinamiUITests-Runner (31838) encountered an error', testIdentifierString: 'FinamiUITests-Runner (31838) encountered an error', targetName: 'FinamiUITests'};
const broken = attempt(log('testA')+log('testB','failed'), {passedTests:1,failedTests:3,skippedTests:0,testFailures:[runner, ...fail('testB','testC')]});
assert.deepEqual(broken.failed, ['testB','testC']); assert.equal(broken.runner, 1);
assert.deepEqual(plan(four, broken, ''), ['testB','testC','testD']);
assert.deepEqual(verify(four, broken, ['testB','testC','testD'], again), four);
// The count must still add up, and a runner error during the retry is not a pass.
assert.throws(() => attempt(log('testA')+log('testB','failed'), {passedTests:1,failedTests:2,skippedTests:0,testFailures:[runner, ...fail('testB','testC')]}));
assert.throws(() => verify(four, broken, ['testB','testC','testD'], attempt(log('testB')+log('testC')+log('testD'), {passedTests:3,failedTests:1,skippedTests:0,testFailures:[runner]})));
assert.throws(() => attempt(log('testA'), {...ok,failedTests:1,testFailures:[{testName:'Something else encountered an error',targetName:'FinamiUITests'}]}));
j = job({'ui-tests.log': log('testA')+log('testB','failed'), 'test-summary.json': JSON.stringify({passedTests:1,failedTests:3,skippedTests:0,testFailures:[runner, ...fail('testB','testC')]})});
let planned = j.run('plan');
assert.equal(planned.status, 0, planned.stdout+planned.stderr); assert.equal(j.read('retried-tests.txt'), 'testB\ntestC\ntestD\n');
assert.match(planned.stdout, /test runner itself failed/);
assert.equal(j.run('part', passedAll).status, 0); j.done();
// Build 49643571058, part 1 (16.12): testA was logged as passed after its time allowance ran out, and xcresult named it
// failed; testB failed while the app was closed and was logged again as passed; testC failed. The check stopped and
// nothing ran again. Now the three doubtful tests run again; testD is counted, because the log and Xcode agree.
const xcode = results => ({testNodes: [{nodeType: 'Test Plan', name: 'Finora', children: [{nodeType: 'Unit test bundle', name: 'FinamiUITests',
  children: [{nodeType: 'Test Suite', name: 'FinamiUITests', children: Object.entries(results).map(([n, r]) => ({nodeType: 'Test Case', name: n+'()', result: r}))}]}]}]});
const log136 = log('testA')+log('testB','failed')+log('testB')+log('testC','failed')+log('testD');
const sum136 = {passedTests:2,failedTests:2,skippedTests:0,testFailures:fail('testA','testC')};
assert.throws(() => attempt(log136, sum136), /Contradictory result for testA/);
const read136 = reading(log136, sum136, xcode({testA:'Failed', testB:'Passed', testC:'Failed', testD:'Passed'}));
assert.deepEqual(read136.passed, ['testD']); assert.deepEqual(read136.failed, ['testA','testB','testC']);
assert.equal(read136.notes.length, 2);
assert.deepEqual(plan(four, read136, ''), ['testA','testB','testC']);
const clean = attempt(log('testA')+log('testB')+log('testC'), {passedTests:3,failedTests:0,skippedTests:0}, xcode({testA:'Passed', testB:'Passed', testC:'Passed'}));
assert.deepEqual(verify(four, read136, ['testA','testB','testC'], clean), four);
// Xcode must agree about the retry too.
assert.throws(() => attempt(log('testA')+log('testB')+log('testC'), {passedTests:3,failedTests:0,skippedTests:0}, xcode({testA:'Passed', testB:'Failed', testC:'Passed'})), /Xcode disagrees about testB/);
// Without Xcode's per-test results the counts disagree (one clear pass, two in the summary): nothing is counted.
const blind = reading(log136, sum136, null);
assert.deepEqual(blind.passed, []); assert.deepEqual(plan(four, blind, ''), four);
// A per-test file of an unknown shape is no per-test file.
assert.deepEqual(reading(log136, sum136, {something: 'else'}), blind);
// An ordinary failure reads the same as before.
assert.deepEqual(reading(log('testA')+log('testB','failed'), {...ok,failedTests:1}, null), {...attempt(log('testA')+log('testB','failed'), {...ok,failedTests:1}), notes: []});
// More than five doubtful tests are still a real break.
assert.throws(() => plan(six, reading(six.slice(0,6).map(n => log(n)).join('')+log('testG'), {passedTests:7,failedTests:0,skippedTests:0},
  xcode(Object.fromEntries(six.map((n, i) => [n, i < 6 ? 'Failed' : 'Passed'])))), ''), /Too many failures/);
j = job({'ui-tests.log': log136, 'test-summary.json': JSON.stringify(sum136), 'test-summary-tests.json': JSON.stringify(xcode({testA:'Failed', testB:'Passed', testC:'Failed', testD:'Passed'}))});
planned = j.run('plan');
assert.equal(planned.status, 0, planned.stdout+planned.stderr); assert.equal(j.read('retried-tests.txt'), 'testA\ntestB\ntestC\n');
assert.match(planned.stdout, /::warning title=part 1 results disagree::testA: the log says passed, it is also named failed; testB: /);
const retried = {'ui-tests-retry.log': log('testA')+log('testB')+log('testC'), 'test-summary-retry.json': JSON.stringify({passedTests:3,failedTests:0,skippedTests:0}),
  'test-summary-retry-tests.json': JSON.stringify(xcode({testA:'Passed', testB:'Passed', testC:'Failed'}))};
let checked = j.run('part', retried);
assert.notEqual(checked.status, 0); assert.match(checked.stdout, /::error title=part 1 part refused::Xcode disagrees about testC/);
retried['test-summary-retry-tests.json'] = JSON.stringify(xcode({testA:'Passed', testB:'Passed', testC:'Passed'}));
checked = j.run('part', retried);
assert.equal(checked.status, 0, checked.stdout+checked.stderr); assert.deepEqual(JSON.parse(j.read('part-result.json')).retried, ['testA','testB','testC']); j.done();
// A refused plan says why in an annotation.
j = job({'ui-tests.log': six.slice(0,6).map(n => "error: -[FinamiUITests.FinamiUITests "+n+"] : Test exceeded execution time allowance of 20 minutes\n").join('')});
assert.match(j.run('plan').stdout, /::error title=part 1 plan refused::Too many failures to retry: 6/); j.done();
console.log('PASS: UI gate checks missing, duplicate, skipped, retried, stopped, unfinished and mismatched tests');
