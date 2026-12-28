#!/usr/bin/env node
// Prints the test files of one CI shard, one per line.
//
// `flutter test --total-shards` splits the tests inside every file, so each shard still compiles
// and loads the whole suite. The pull request check splits by whole files instead. The list is
// what `flutter test` discovers by itself (every *_test.dart below test/), sorted and dealt out
// in turn, so every file is in exactly one shard.
import { readdirSync } from 'node:fs';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

export function findTestFiles(root = process.cwd(), directory = 'test') {
  return readdirSync(resolve(root, directory), { withFileTypes: true }).flatMap((entry) => {
    const path = `${directory}/${entry.name}`;
    if (entry.isDirectory()) return findTestFiles(root, path);
    return entry.isFile() && entry.name.endsWith('_test.dart') ? [path] : [];
  }).sort();
}

export function shardFiles(files, total, index) {
  if (!Number.isInteger(total) || total < 1) throw new Error(`Invalid shard total: ${total}`);
  if (!Number.isInteger(index) || index < 0 || index >= total) throw new Error(`Invalid shard index: ${index} of ${total}`);
  return files.filter((_, position) => position % total === index);
}

function main(args) {
  const value = (name) => {
    const at = args.indexOf(name);
    return at >= 0 && /^\d+$/.test(args[at + 1] ?? '') ? Number(args[at + 1]) : NaN;
  };
  const files = shardFiles(findTestFiles(), value('--total'), value('--index'));
  // An empty list would make `flutter test` run the whole suite instead of nothing.
  if (!files.length) throw new Error('This shard has no test files.');
  process.stdout.write(`${files.join('\n')}\n`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  try {
    main(process.argv.slice(2));
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
