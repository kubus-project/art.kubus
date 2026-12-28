#!/usr/bin/env node
// Merges the lcov files of the test shards: line hits are added per source file.
// Usage: node scripts/ci/merge_lcov.mjs <output> <input>...
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

export function mergeLcov(reports) {
  const sources = new Map();
  for (const report of reports) {
    let lines;
    for (const record of report.split(/\r?\n/)) {
      if (record.startsWith('SF:')) {
        const source = record.slice(3);
        if (!sources.has(source)) sources.set(source, new Map());
        lines = sources.get(source);
      } else if (record.startsWith('DA:')) {
        if (!lines) throw new Error(`Line data outside a source record: ${record}`);
        const [line, hits] = record.slice(3).split(',').map(Number);
        lines.set(line, (lines.get(line) ?? 0) + hits);
      } else if (record === 'end_of_record') {
        lines = undefined;
      } else if (record && !/^L[FH]:/.test(record)) {
        // Flutter writes line records only; anything else would be silently lost here.
        throw new Error(`Unsupported lcov record: ${record}`);
      }
    }
  }
  return [...sources].sort(([a], [b]) => (a < b ? -1 : 1)).map(([source, lines]) => [
    `SF:${source}`,
    ...[...lines].sort(([a], [b]) => a - b).map(([line, hits]) => `DA:${line},${hits}`),
    `LF:${lines.size}`,
    `LH:${[...lines.values()].filter((hits) => hits > 0).length}`,
    'end_of_record',
    '',
  ].join('\n')).join('');
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  const [output, ...inputs] = process.argv.slice(2);
  if (!output || !inputs.length) {
    console.error('Usage: merge_lcov.mjs <output> <input>...');
    process.exitCode = 1;
  } else {
    const merged = mergeLcov(inputs.map((input) => readFileSync(input, 'utf8')));
    mkdirSync(dirname(resolve(output)), { recursive: true });
    writeFileSync(output, merged);
  }
}
