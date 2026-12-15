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
console.log('PASS: UI gate checks missing, duplicate, skipped, retried, stopped, unfinished and mismatched tests');
