#!/usr/bin/env python3
"""Turns a macOS `sample` of the app into one readable annotation: what its main thread was doing.

Build 49484861597: after «Підтвердити оплату» the app did not become idle for 60 seconds and the UI test timed out.
The log only says that it waited; this shows where. Raw logs need a sign-in, annotations do not.

Usage: ci-stall-sample.py <sample file> <last log line> <part>
       ci-stall-sample.py --line <last log line>
       ci-stall-sample.py --self-test
"""
import re
import sys

LINE = re.compile(r'^\s*[+!:| ]*\s*(\d+)\s+(.*\S)\s*$')


def main_thread(text):
    """Lines of the main thread's call tree, as (count, frame)."""
    lines = text.splitlines()
    try:
        start = next(i for i, l in enumerate(lines) if 'com.apple.main-thread' in l)
    except StopIteration:
        return []
    tree = []
    for line in lines[start + 1:]:
        if not line.strip() or re.match(r'^\s*\d+\s+Thread_', line) or line.startswith('Total number in stack'):
            break
        m = LINE.match(line)
        if m:
            tree.append((int(m.group(1)), m.group(2)))
    return tree


def clean(frame):
    frame = re.sub(r'\s*\[0x[0-9a-f,]+\]', '', frame)
    frame = re.sub(r'\s*\+\s*\d+\s*$', '', frame)
    frame = re.sub(r'\s*\+\s*\d+\s+\[', ' [', frame)
    return frame[:220]


def heaviest(text, share=0.5, limit=70):
    """The path the main thread spent most of the sample in: every frame holding at least `share` of its samples."""
    m = re.search(r'^\s*(\d+)\s+Thread_\S+\s+DispatchQueue_1: com\.apple\.main-thread', text, re.M)
    tree = main_thread(text)
    if not m or not tree:
        return []
    total = int(m.group(1))
    path = [clean(f) for n, f in tree if total and n >= total * share]
    return path[-limit:]


def hottest(text, limit=10):
    """The top of the summary of leaf frames, which sample sorts by count."""
    lines = text.splitlines()
    try:
        start = next(i for i, l in enumerate(lines) if l.startswith('Sort by top of stack'))
    except StopIteration:
        return []
    return [clean(l.strip()) for l in lines[start + 1:start + 1 + limit] if l.strip()]


# Only what is known to be code is published: the step time, a known XCTest action, a whole quoted qa. identifier and
# the test name. Everything else in the line (labels, amounts, names) is left out, whatever quotes it has or lacks.
# ChatGPT, 15.12: the earlier filter let `Find "qa.demo 500 UAH"`, `Waiting for 500 UAH` and an unpaired quote through.
ACTIONS = ('Check for interrupting elements', 'Double tap', 'Long press', 'Tap', 'Press', 'Swipe', 'Scroll', 'Type', 'Find', 'Waiting for', 'Wait for',
           'Checking existence of', 'Checking', 'Get', 'Requesting', 'Synthesize event', 'Open', 'Launch', 'Terminate',
           'Set Up', 'Tear Down', 'Assertion Failure')
IDENTIFIER = re.compile(r'(?<!\S)(["\'`])(qa(?:\.[A-Za-z0-9_-]+)+)\1(?=[\s,.;:)]|$)')
TEST = re.compile(r'-\[[A-Za-z0-9_]+(?:\.[A-Za-z0-9_]+)* (test[A-Za-z0-9_]+)\]')
TIME = re.compile(r'^t\s*=\s*(\d{1,6}(?:\.\d{1,3})?)s\s*')


def step(last):
    line = ' '.join(last.split())
    parts = []
    time = TIME.match(line)
    rest = line[time.end():] if time else line
    if time:
        parts.append('t = %ss' % time.group(1))
    action = next((a for a in ACTIONS if rest == a or rest.startswith(a + ' ')), None)
    idle = re.fullmatch(r'Wait for [A-Za-z0-9.-]+ to idle', rest)
    if idle:
        return ' '.join(parts + ['Wait for the app to idle'])
    # `Waiting 15.0s for "…" StaticText to exist`: 110 of the 3 228 timed lines of build 132 (ChatGPT, 15.12).
    if re.match(r'Waiting \d{1,4}(?:\.\d{1,3})?s for ', rest):
        action = 'Waiting for element'
    if action:
        parts.append(action)
    parts += TEST.findall(rest) + [m.group(2) for m in IDENTIFIER.finditer(rest)]
    shown = ' '.join(parts)
    if not shown:
        return '(test step hidden)'
    return shown + ' (other text hidden)'


def annotation(text, last, part):
    path = heaviest(text)
    body = ['Last test step: ' + step(last), 'Main thread (frames in at least half of the samples, outer to inner):']
    body += path or ['(no main thread in the sample)']
    top = hottest(text)
    if top:
        body += ['Hottest frames:'] + top
    message = '\n'.join(body).replace('%', '%25').replace('\r', '').replace('\n', '%0A')
    return f'::warning title=part {part} app stall sample::' + message


def self_test():
    text = '''Call graph:
    2400 Thread_100   DispatchQueue_1: com.apple.main-thread  (serial)
    + 2400 start  (in dyld) + 1903  [0x7ff80001]
    +   2400 main  (in Finora) + 64  [0x10000040]
    +     2390 closure in FinamiStore.commitReserved  (in Finora.debug.dylib) + 12  [0x10000100]
    +     ! 2300 FinamiReminderSync.start()  (in Finora.debug.dylib) + 80  [0x10000200]
    +     ! : 2300 JSONEncoder.encode  (in libswiftFoundation.dylib) + 8  [0x7ff80100]
    +     ! 90 other  (in Finora.debug.dylib) + 1  [0x10000300]
    +     10 idle  (in libsystem_kernel.dylib) + 1  [0x7ff80200]
    2400 Thread_101
    + 2400 thread_start  (in libsystem_pthread.dylib) + 15  [0x7ff80300]

Total number in stack (recursive counted multiple times):
Sort by top of stack, same collapsed (when >= 5):
        JSONEncoder.encode  (in libswiftFoundation.dylib)        2300
        other  (in Finora.debug.dylib)        90
'''
    path = heaviest(text)
    assert path == ['start  (in dyld)', 'main  (in Finora)', 'closure in FinamiStore.commitReserved  (in Finora.debug.dylib)',
                    'FinamiReminderSync.start()  (in Finora.debug.dylib)', 'JSONEncoder.encode  (in libswiftFoundation.dylib)'], path
    assert 'thread_start' not in '\n'.join(path)
    out = annotation(text, 't = 329.97s     Wait for ua.finora.personal to idle\n', 3)
    assert out.startswith('::warning title=part 3 app stall sample::Last test step: t = 329.97s')
    assert '\n' not in out and 'JSONEncoder.encode' in out and '%0AHottest frames:%0A' in out
    assert step('    t =   205.73s Tap "qa.payment.existing" Button') == 't = 205.73s Tap qa.payment.existing (other text hidden)'
    assert step("Test Case '-[FinamiUITests.FinamiUITests testUseExistingDebitFromCheckout]' started.") == \
        'testUseExistingDebitFromCheckout (other text hidden)'
    assert step('t = 300.00s Wait for ua.finora.personal to idle') == 't = 300.00s Wait for the app to idle'
    for leak in ('Find "QA existing debit 500 ₴" Button for \'Card *1234\'', 'Find "qa.demo 500 UAH" Button',
                 'Waiting for 500 UAH', 'Tap "Sample 500 UAH', 'Tap "qa.x" 500 UAH "qa.y 7"', 'testing 500 UAH',
                 'Tap "qa.x"500', "Tap 'qa.a.b' and -[X testY] 500 UAH"):
        out = step(leak)
        assert '500' not in out and 'QA' not in out and '1234' not in out and 'Sample' not in out, (leak, out)
    assert step('Tap "qa.x" 500 UAH "qa.y 7"') == 'Tap qa.x (other text hidden)'
    assert step('Waiting for 500 UAH') == 'Waiting for (other text hidden)'
    assert step('500 UAH') == '(test step hidden)'
    assert step('t = 12.50s Waiting 15.0s for "QA existing debit 500" StaticText to exist') == \
        't = 12.50s Waiting for element (other text hidden)'
    assert step('t = 12.60s Waiting 15.0s for "qa.payment.confirm" Button to exist') == \
        't = 12.60s Waiting for element qa.payment.confirm (other text hidden)'
    assert step('t = 12.70s Check for interrupting elements affecting "QA debit 500" Button') == \
        't = 12.70s Check for interrupting elements (other text hidden)'
    assert 'QA existing' not in annotation(text, 'Waiting for "QA existing debit" Button', 1)
    assert heaviest('no threads here') == [] and '(no main thread in the sample)' in annotation('', 'x', 1)
    print('PASS: stall samples name the main thread path')


if __name__ == '__main__':
    if sys.argv[1:] == ['--self-test']:
        self_test()
    elif len(sys.argv) == 3 and sys.argv[1] == '--line':
        print(step(sys.argv[2]))
    elif len(sys.argv) == 4:
        with open(sys.argv[1], errors='replace') as f:
            print(annotation(f.read(), sys.argv[2], sys.argv[3]))
    else:
        sys.exit(__doc__)
