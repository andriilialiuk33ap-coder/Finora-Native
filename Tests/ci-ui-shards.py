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
# Seconds each test took on the Intel runner (builds 148, 150 and 151, 2026-12-22). Lines of code say little about it:
# the three longest tests met in part 1 and it ran far longer than the others. Only the balance of the parts depends on
# these numbers; a test without one still runs and counts as LINE seconds for each of its lines.
SECONDS = {
    'testAccountReportFieldsIndependentAndPersist': 187,
    'testAccountVisibilityHidesAndShowsOnHome': 120,
    'testAllFiveTabsOpen': 172,
    'testAllUpcomingPaymentsAndArchive': 110,
    'testAppearanceSheetsSelectionAndPersistence': 584,
    'testB131AtlasAndPrism': 214,
    'testB131GlassAndInk': 228,
    'testB131OrbitAndPulse': 228,
    'testB131StudioHomes': 162,
    'testB138ActionCenterRoutes': 169,
    'testBalanceReconciliationPersists': 226,
    'testBrokenScheduleLeadsToHealthCheck': 165,
    'testCaptureLinksExistingExpense': 239,
    'testCashFlowIncomeAndSimulation': 320,
    'testCashFlowShowsBothDailyAmountsAndSavesScenario': 154,
    'testCategoryIconAndNamePersist': 453,
    'testCollapsedDashboardPreviewPersistsAndRespectsPrivacy': 77,
    'testCompactAccountGridAlignmentAndDetails': 65,
    'testConceptCreationMenu': 84,
    'testDashboardSizeChangesAndPersists': 124,
    'testDesignGalleryAppliesAndRestores': 134,
    'testDiagnosticsRunsLocalParser': 78,
    'testDuplicateSubscriptionPeriod': 160,
    'testExistingOperationLinksToInstallment': 175,
    'testExportAndRulesScreensOpen': 76,
    'testFullInstallmentPreview': 125,
    'testFutureObligationsOpen': 44,
    'testGlobalSearchOpensReconciliation': 83,
    'testHealthCheckNamesBrokenSchedule': 85,
    'testHiddenAccountMasksDerivedAmounts': 201,
    'testHiddenAmountsCanBeShownAgain': 182,
    'testHiddenSubscriptionFromSearch': 71,
    'testHomeAccountTemplateAndRightPersist': 232,
    'testHomeQuickActionsOpenEditor': 66,
    'testHomeReviewOpensMatchingOperations': 43,
    'testImportHubOpensAndShowsReview': 105,
    'testInboxFiltersAndDiagnostics': 99,
    'testInboxSavedCategoryCanBeSelectedAndPersisted': 154,
    'testInboxShowsSavedOperationsThatNeedAnswers': 51,
    'testIncomingOperationsFromJournal': 231,
    'testIndependentAccountPrivacyAndLayout': 61,
    'testInstallmentCollapsePersists': 121,
    'testInstallmentPaidFromSelectedAccount': 264,
    'testLaunchPerformance': 98,
    'testLookAccountsAndVisibility': 79,
    'testLookAllPaymentsAndDetails': 78,
    'testLookBalanceCardSwitchesAndHides': 27,
    'testLookDataChecksAreOneList': 100,
    'testLookHidesTotalsOfAHiddenAccount': 29,
    'testLookHomeAndCalendar': 40,
    'testLookOperationWindowAndEditor': 80,
    'testManualSubscriptionPaymentIsNotRepeated': 191,
    'testMoreReselectReturnsToRoot': 76,
    'testNewHomesHideAmountsAndCharts': 252,
    'testNextScreensOpen': 125,
    'testNumberPadKeyboardCloses': 78,
    'testOnlyEightLooksAvailable': 341,
    'testOperationSelectionSheets': 484,
    'testPaymentCalendarOpensAndChangesMonth': 73,
    'testPumbZeroNextPaymentOCR': 194,
    'testScanOrderIsOneCard': 120,
    'testScanUpdatesKnownInstallment': 120,
    'testInboxChoosesSeveral': 120,
    'testLookQueueOpensFromMenu': 60,
    'testRealVisionOCRPopulatesInstallmentFields': 244,
    'testRealVisionOCRPopulatesTwoColumnInstallmentFields': 67,
    'testRecurringSuggestionCreatesSubscription': 188,
    'testReminderEditorProtectsChanges': 180,
    'testRetiredDesignsOpenNearestStudioHome': 301,
    'testRetiredWalletMigratesToAccent': 85,
    'testSeparateManualPurchase': 109,
    'testStatementImportOpensFromTools': 68,
    'testStudioHiddenSubscriptionKeepsBalanceTotals': 20,
    'testStudioMaskedAccountHidesBalanceTotals': 37,
    'testStudioPlannedOperationsAreShown': 51,
    'testStudioTabsCoreFlows': 165,
    'testUnsavedOperationIsOfferedAfterRestart': 134,
    'testUseExistingDebitFromCheckout': 506,
}
LINE = 6
TEST = re.compile(r'^\s*func (test\w+)\s*\(')
ANY_FUNC = re.compile(r'^\s*(?:@\w+\s+)*(?:(?:private|fileprivate|override|static|final|public|internal)\s+)*func \w+')


def tests():
    """(name, weight) in source order. The weight is its measured time, or an estimate from its lines."""
    lines = SOURCE.read_text(encoding='utf-8').splitlines()
    starts = [i for i, line in enumerate(lines) if ANY_FUNC.match(line)] + [len(lines)]
    found = []
    for index, start in enumerate(starts[:-1]):
        match = TEST.match(lines[start])
        if match:
            found.append((match.group(1), SECONDS.get(match.group(1), LINE * max(1, starts[index + 1] - start))))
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
