// Regenerates test/fixtures/backend-takeover-markup.json: the backend's takeover status panel and header control for one id,
// in English and Slovene, rendered by the backend's own code at a named commit (rulings 64 and 67). The app's tests compare the
// PHP gateway's writer and the script with these bytes. The commit the bytes came from is written inside the file.
//
//   node scripts/sync_takeover_markup.mjs <path to art.kubus-backend> [commit]
//
// The backend checkout is only read. Its src tree at the commit is exported with git archive into a scratch folder, and the
// one function the backend does not export (renderTakeoverStatus) is exported in that scratch copy only. Packages resolve from
// the checkout's node_modules, as the backend's own tests do.
import { spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import Module, { createRequire } from 'node:module';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const ID = "a'b(1)!*";

if (!process.argv[2]) {
  console.error('usage: node scripts/sync_takeover_markup.mjs <path to art.kubus-backend> [commit]');
  process.exit(2);
}

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const backend = resolve(process.argv[2]);

function git(args) {
  const result = spawnSync('git', ['-C', backend, ...args], { maxBuffer: 512 * 1024 * 1024 });
  if (result.status !== 0) throw new Error(`git ${args.join(' ')} failed: ${result.stderr}`);
  return result.stdout;
}

const commit = git(['rev-parse', '--verify', `${process.argv[3] || 'HEAD'}^{commit}`]).toString('utf8').trim();
const scratch = mkdtempSync(join(tmpdir(), 'kubus-takeover-markup-'));

try {
  const untar = spawnSync('tar', ['-x', '-f', '-', '-C', scratch], { input: git(['archive', '--format=tar', commit, 'src']) });
  if (untar.status !== 0) throw new Error(`tar failed: ${untar.stderr}`);

  // The header reads its app address from the environment; the snapshot is made with the production default.
  delete process.env.SEO_PUBLIC_BASE_URL;
  const services = join(scratch, 'src', 'services', 'seoPublicPagesService.js');
  writeFileSync(services, `${readFileSync(services, 'utf8')}\nmodule.exports.renderTakeoverStatus = renderTakeoverStatus;\n`);
  process.env.NODE_PATH = join(backend, 'node_modules');
  Module._initPaths();
  const require = createRequire(services);
  const service = require(services);
  const header = require(join(scratch, 'src', 'services', 'publicSiteHeader.js'));

  const render = (locale) => {
    const appHref = service.appEntityHref(locale, 'artwork', ID);
    const panel = service.renderTakeoverStatus(locale, appHref);
    const control = header.renderSiteHeader(locale, { openHref: appHref, appEntry: true });
    const headerControl = control.match(/<a class="kubus-open"[\s\S]*?<\/a>/)?.[0];
    if (!panel.includes('data-kubus-takeover-status') || !headerControl?.includes('data-kubus-open')) {
      throw new Error(`the backend at ${commit} does not write the takeover markup for ${locale}`);
    }
    return { appHref, panel, headerControl };
  };

  const snapshot = {
    source: `Rendered by scripts/sync_takeover_markup.mjs from backend commit ${commit}: renderTakeoverStatus (src/services/seoPublicPagesService.js, exported in a scratch copy only), renderSiteHeader (src/services/publicSiteHeader.js) and appEntityHref for the entity address. Never edited by hand. Id used: ${ID}`,
    generatedBy: 'scripts/sync_takeover_markup.mjs',
    commit,
    id: ID,
    en: render('en'),
    sl: render('sl'),
  };
  writeFileSync(resolve(root, 'test', 'fixtures', 'backend-takeover-markup.json'), `${JSON.stringify(snapshot, null, 2)}\n`);
  console.log(`wrote test/fixtures/backend-takeover-markup.json from backend commit ${commit}`);
} finally {
  rmSync(scratch, { recursive: true, force: true });
}
