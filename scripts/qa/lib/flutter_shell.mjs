import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

// Match the actual static shell contract. Never count preloads, script text,
// comments, inert markup, or non-executable script types as the entry point.
export function hasFlutterBootstrap(html) {
  const active = html.replace(/<!--[\s\S]*?-->|<(template|noscript|textarea|style)\b[^>]*>[\s\S]*?<\/\1\s*>/gi, '');
  for (const [script] of active.matchAll(/<script\b[^>]*>[\s\S]*?<\/script\s*>/gi)) {
    if (/^<script\s+src=(["'])\/?flutter_bootstrap\.js\1(?:\s+async)?\s*>\s*<\/script\s*>$/.test(script)) return true;
  }
  return false;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  if (!hasFlutterBootstrap(readFileSync(process.argv[2], 'utf8'))) process.exitCode = 1;
}
