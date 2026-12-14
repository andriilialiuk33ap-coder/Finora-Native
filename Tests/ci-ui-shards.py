#!/usr/bin/env python3
"""Split the XCUITest methods of UITests/FinamiUITests.swift over parallel CI machines.

The split is computed from the source every time, so a new test is never forgotten:
every `func test...()` lands in exactly one part.

  --shard N --of K   print the -only-testing arguments of part N (1-based), one per line
  --count N --of K   print how many tests part N has
  --check            verify the split for 4 parts and print it
"""
import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / 'UITests/FinamiUITests.swift'
TARGET = 'FinamiUITests'
CLASS = 'FinamiUITests'
# Tests whose cost is in helpers or in the system (OCR, relaunches, screenshots), not in their own lines.
EXTRA = {
    # Weight the repeated app launches, not just the few lines calling a shared helper.
    'testApprovedDesignMatrixScreenshots': 96,
    'testApprovedDesignMatrixProScreenshots': 96,
    'testApprovedDesignMatrixOriginalScreenshots': 112,
    'testApprovedDesignMatrixOriginalProScreenshots': 112,
    'testB131StudioHomes': 90,
    'testB131GlassAndInk': 75,
    'testB131OrbitAndPulse': 90,
    'testB131AtlasAndPrism': 75,
    'testRetiredDesignsOpenNearestStudioHome': 100,
    'testNewHomesHideAmountsAndCharts': 45,
    'testOperationSelectionSheets': 48,
    'testAccountVisibilityHidesAndShowsOnHome': 30,
    'testUseExistingDebitFromCheckout': 36,
    'testLaunchPerformance': 60,
    'testRealVisionOCRPopulatesInstallmentFields': 60,
    'testRealVisionOCRPopulatesTwoColumnInstallmentFields': 60,
    'testPumbZeroNextPaymentOCR': 60,
}
TEST = re.compile(r'^\s*func (test\w+)\s*\(')
ANY_FUNC = re.compile(r'^\s*(?:@\w+\s+)*(?:(?:private|fileprivate|override|static|final|public|internal)\s+)*func \w+')


def tests():
    """(name, weight) in source order. The weight is the number of lines up to the next function, plus EXTRA."""
    lines = SOURCE.read_text(encoding='utf-8').splitlines()
    starts = [i for i, line in enumerate(lines) if ANY_FUNC.match(line)] + [len(lines)]
    found = []
    for index, start in enumerate(starts[:-1]):
        match = TEST.match(lines[start])
        if match:
            found.append((match.group(1), max(1, starts[index + 1] - start) + EXTRA.get(match.group(1), 0)))
    names = [name for name, _ in found]
    # The same rule as the UI release gate, so both always count the same tests.
    expected = len(re.findall(r'^\s*func test\w+\s*\(', SOURCE.read_text(encoding='utf-8'), re.M))
    if len(names) != expected or len(set(names)) != len(names):
        raise SystemExit(f'Cannot read the UI tests: found {len(names)} names, {len(set(names))} distinct, expected {expected}')
    return found


def split(count):
    """Longest first, each to the lightest part; ties go to the lower part number. Inside a part, source order."""
    if count < 1:
        raise SystemExit('--of must be at least 1')
    found = tests()
    order = {name: index for index, (name, _) in enumerate(found)}
    parts = [[] for _ in range(count)]
    load = [0] * count
    for name, weight in sorted(found, key=lambda item: (-item[1], order[item[0]])):
        lightest = min(range(count), key=lambda part: (load[part], part))
        parts[lightest].append(name)
        load[lightest] += weight
    return [sorted(part, key=order.get) for part in parts], load, [name for name, _ in found]


def check(count=4):
    parts, load, names = split(count)
    placed = [name for part in parts for name in part]
    if sorted(placed) != sorted(names) or len(placed) != len(set(placed)):
        raise SystemExit('FAIL: a UI test is missing from the parts or is in two parts')
    if any(not part for part in parts):
        raise SystemExit('FAIL: a part has no UI tests')
    for number, (part, weight) in enumerate(zip(parts, load), start=1):
        print(f'part {number}: {len(part)} tests, weight {weight}')
    print(f'PASS: {len(names)} UI tests in {count} parts, each exactly once')


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--shard', type=int)
    parser.add_argument('--count', type=int)
    parser.add_argument('--of', type=int, default=4)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    if args.check:
        check(args.of)
        return 0
    number = args.shard or args.count
    if not number or not 1 <= number <= args.of:
        parser.error('give --shard N or --count N with 1 <= N <= --of')
    part = split(args.of)[0][number - 1]
    if args.count:
        print(len(part))
    else:
        for name in part:
            print(f'-only-testing:{TARGET}/{CLASS}/{name}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
