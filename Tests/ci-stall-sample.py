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


def step(last):
    """The test step without text it quoted: identifiers starting with qa. stay, anything else in quotes becomes …."""
    keep = lambda m: m.group(0) if m.group(2).startswith('qa.') else m.group(1) + '…' + m.group(1)
    line = re.sub(r'(["\'`])(.*?)\1', keep, last.strip())
    return line[:200]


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
    assert step('t = 205.73s Tap "qa.payment.existing" Button') == 't = 205.73s Tap "qa.payment.existing" Button'
    assert step('Find "QA existing debit 500 ₴" Button for \'Card *1234\'') == 'Find "…" Button for \'…\''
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
