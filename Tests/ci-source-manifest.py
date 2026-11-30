#!/usr/bin/env python3
"""Check the release inventory and record hashes of the actual checkout.

Content edits are allowed by default; missing baseline files are not.
Use --strict for an exact baseline comparison, or --write-baseline after a
reviewed inventory change. Never regenerate the baseline in CI.
"""
import argparse
import hashlib
import json
import re
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parent.parent
BASELINE = ROOT / '.github/finami-source-manifest.json'
DIRS = ('Finora', 'FinamiWidgets', 'WidgetShared', 'Config', 'Tests', 'UITests', '.github/workflows')
FILES = ('project.yml', 'project-widget-groups.yml', 'Package.swift')


def inventory():
    paths = [ROOT / name for name in FILES]
    for name in DIRS:
        folder = ROOT / name
        if not folder.is_dir():
            raise ValueError(f'Missing source directory: {name}')
        paths.extend(p for p in folder.rglob('*') if p.is_file() and '__pycache__' not in p.parts and not p.name.startswith('.'))
    entries = []
    for folder in ('Finora', 'WidgetShared'):
        for path in (ROOT / folder).rglob('*.swift'):
            # Match entry-point attribute at a line start, not a comment or string.
            source = path.read_text(encoding='utf-8')
            entries.extend([path.relative_to(ROOT).as_posix()] * len(re.findall(r'^\s*@main\b', source, re.MULTILINE)))
    if entries != ['Finora/Finora.swift']:
        raise ValueError(f'Expected exactly one application @main in Finora/Finora.swift; found {entries}')
    result = {}
    for path in sorted(paths):
        if path.is_symlink() or not path.is_file():
            raise ValueError(f'Missing or symlinked source: {path.relative_to(ROOT)}')
        digest = hashlib.sha256()
        with path.open('rb') as stream:
            for block in iter(lambda: stream.read(65536), b''):
                digest.update(block)
        result[path.relative_to(ROOT).as_posix()] = digest.hexdigest()
    return result


def write(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2, sort_keys=True) + '\n', encoding='utf-8')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--write-baseline', action='store_true')
    parser.add_argument('--strict', action='store_true')
    parser.add_argument('--output', type=Path)
    args = parser.parse_args()
    if args.write_baseline and (args.strict or args.output):
        parser.error('--write-baseline cannot be combined with other options')
    try:
        actual = inventory()
        if args.write_baseline:
            write(BASELINE, {'schema': 1, 'algorithm': 'sha256', 'files': actual})
            print(f'Baseline recorded: {len(actual)} files')
            return 0
        baseline = json.loads(BASELINE.read_text(encoding='utf-8'))
        if baseline['schema'] != 1 or baseline['algorithm'] != 'sha256' or not baseline['files']:
            raise ValueError('Invalid or empty baseline')
        expected = baseline['files']
        missing = sorted(expected.keys() - actual.keys())
        added = sorted(actual.keys() - expected.keys())
        changed = sorted(k for k in expected.keys() & actual.keys() if expected[k] != actual[k])
        if args.output:
            write(args.output, {'schema': 1, 'algorithm': 'sha256', 'files': actual, 'missing': missing, 'added': added, 'changed': changed})
        for label, items in [('MISSING', missing), ('ADDED', added), ('CHANGED', changed)]:
            for item in items:
                print(f'{label}: {item}')
        print(f'Inventory: {len(actual)} files, {len(missing)} missing, {len(added)} added, {len(changed)} changed')
        return int(bool(missing or (args.strict and (added or changed))))
    except (OSError, ValueError, KeyError, TypeError) as error:
        print(f'Source manifest error: {error}', file=sys.stderr)
        return 1


if __name__ == '__main__':
    sys.exit(main())
