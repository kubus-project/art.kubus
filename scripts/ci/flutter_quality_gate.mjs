#!/usr/bin/env node
// Verdict of the "Flutter analysis, lint, format, and tests" job: it stands for every part the
// check is split into. A part that failed, was cancelled, is missing or was skipped fails it. The
// one legitimate skip is the motion acceptance, which the draft tier does not run.
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

export const FLUTTER_QUALITY_PARTS = ['flutter_static', 'flutter_tests', 'flutter_contracts', 'flutter_motion'];
export const DRAFT_SKIPPED_PARTS = ['flutter_motion'];

export function flutterQualityFailures(needs, tier) {
  return FLUTTER_QUALITY_PARTS.flatMap((part) => {
    const result = needs[part]?.result;
    if (result === 'success') return [];
    if (result === 'skipped' && tier === 'draft' && DRAFT_SKIPPED_PARTS.includes(part)) return [];
    return [`${part}: ${result || 'missing'}`];
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  const failures = flutterQualityFailures(JSON.parse(process.env.NEEDS_JSON || '{}'), process.env.TIER);
  if (failures.length) {
    console.error(`Flutter quality parts were not acceptable: ${failures.join(', ')}`);
    process.exitCode = 1;
  }
}
