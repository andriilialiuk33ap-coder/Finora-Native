'use strict';
const assert = require('node:assert/strict');
const {attempt,plan,verify,combine} = require('./ci-ui-results.js');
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
j = job({'ui-tests.log': log('testA'), 'test-summary.json': JSON.stringify({passedTests:1,failedTests:1,skippedTests:0,testFailures:fail('testA')})});
assert.notEqual(j.run('plan').status, 0); assert.equal(j.read('retried-tests.txt'), null); assert.equal(j.read('first-run-unusable.txt'), null); j.done();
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
console.log('PASS: UI gate checks missing, duplicate, skipped, retried, stopped, unfinished and mismatched tests');
