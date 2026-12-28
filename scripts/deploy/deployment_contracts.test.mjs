import assert from 'node:assert/strict';
import { hasFlutterBootstrap } from '../qa/lib/flutter_shell.mjs';
import { spawn } from 'node:child_process';
import { mkdtemp, mkdir, readFile, writeFile } from 'node:fs/promises';
import http from 'node:http';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

const scriptDir = path.dirname(fileURLToPath(import.meta.url));
const rootDir = path.resolve(scriptDir, '..', '..');
const bashCandidates = process.platform === 'win32'
  ? [process.env.BASH_BIN, 'C:\\Program Files\\Git\\bin\\bash.exe', 'C:\\Program Files\\Git\\usr\\bin\\bash.exe']
  : [process.env.BASH_BIN, 'bash'];
const bash = bashCandidates.find(Boolean);

function run(command, args, env = {}) {
  return new Promise((resolve, reject) => {
    const child = spawn(command, args, {
      cwd: rootDir,
      env: { ...process.env, ...env },
      windowsHide: true,
      stdio: ['ignore', 'pipe', 'pipe'],
    });
    let stdout = '';
    let stderr = '';
    child.stdout.on('data', (chunk) => { stdout += chunk; });
    child.stderr.on('data', (chunk) => { stderr += chunk; });
    child.on('error', reject);
    child.on('close', (code) => {
      if (code === 0) resolve({ stdout, stderr });
      else reject(new Error(`${command} exited ${code}\n${stdout}\n${stderr}`));
    });
  });
}

test('artifact preparation isolates staging indexing policy from production', async () => {
  const temp = await mkdtemp(path.join(os.tmpdir(), 'kubus-artifact-'));
  const sha = '0123456789abcdef0123456789abcdef01234567';
  for (const environment of ['development', 'production']) {
    const directory = path.join(temp, environment);
    await mkdir(directory);
    // The real root document: artifact preparation derives the /en and /sl homepages from it and fails when the head changed shape.
    await writeFile(path.join(directory, 'index.html'), await readFile(path.join(scriptDir, '..', '..', 'web', 'index.html'), 'utf8'));
    await writeFile(path.join(directory, '.htaccess'), '<IfModule mod_rewrite.c>\nRewriteEngine On\n</IfModule>\n');
    await run(process.execPath, [path.join(scriptDir, 'prepare_web_artifact.mjs'), '--environment', environment, '--source-sha', sha, '--directory', directory]);
    assert.equal((await readFile(path.join(directory, 'kubus-web-revision.txt'), 'utf8')).trim(), sha);
    for (const name of ['index.html', 'index.en.html', 'index.sl.html']) {
      assert.ok(hasFlutterBootstrap(await readFile(path.join(directory, name), 'utf8')), name);
    }
    const htaccess = await readFile(path.join(directory, '.htaccess'), 'utf8');
    if (environment === 'development') {
      assert.match(htaccess, /X-Robots-Tag "noindex, nofollow, noarchive"/);
      assert.equal(await readFile(path.join(directory, 'robots.txt'), 'utf8'), 'User-agent: *\nDisallow: /\n');
    } else {
      assert.doesNotMatch(htaccess, /X-Robots-Tag/);
    }
    assert.doesNotMatch(htaccess, /AuthType|AuthUserFile|KUBUS HOST DEVELOPMENT AUTH/);
  }
});

test('public artifact preparation rejects host-local authentication policy', async () => {
  const temp = await mkdtemp(path.join(os.tmpdir(), 'kubus-artifact-auth-'));
  const sha = '0123456789abcdef0123456789abcdef01234567';
  await writeFile(path.join(temp, 'index.html'), '<html></html>');
  await writeFile(
    path.join(temp, '.htaccess'),
    'AuthType Basic\nAuthUserFile "/account-local/private/passwd"\nRequire valid-user\n',
  );
  for (const environment of ['development', 'production']) {
    await assert.rejects(
      run(process.execPath, [
        path.join(scriptDir, 'prepare_web_artifact.mjs'),
        '--environment',
        environment,
        '--source-sha',
        sha,
        '--directory',
        temp,
      ]),
      /source artifact must not contain host-local HTTP authentication policy/,
    );
  }
});

test('deployment target validation rejects host confusion and emits safe SHA paths', async () => {
  const temp = await mkdtemp(path.join(os.tmpdir(), 'kubus-target-'));
  const output = path.join(temp, 'output');
  const common = {
    DEPLOYMENT_ENVIRONMENT: 'development',
    ENVIRONMENT_NAME: 'development',
    DEPLOY_ATTEMPT: '123-2',
    SOURCE_SHA: '0123456789abcdef0123456789abcdef01234567',
    SFTP_SERVER: '89.58.21.59',
    SFTP_USERNAME: 'hosting249437',
    SFTP_PRIVATE_KEY: 'test-only-key',
    SFTP_HOST_FINGERPRINT: 'SHA256:test-only',
    SFTP_PORT: '22',
    WEB_SERVER_DIR: '/dev.kubus.site/httpdocs',
    WEB_RELEASES_DIR: '/deploy/dev.kubus.site',
    WEB_SMOKE_URL: 'https://dev.kubus.site/',
    EXPECTED_DEPLOYMENT_HOST: '89.58.21.59',
    RETAIN_RELEASE_COUNT: '3',
    GITHUB_OUTPUT: output,
  };
  await run(bash, [path.join(scriptDir, 'validate_deployment_target.sh')], common);
  const emitted = await readFile(output, 'utf8');
  assert.match(emitted, /incoming-0123456789abcdef0123456789abcdef01234567-123-2/);
  await assert.rejects(run(bash, [path.join(scriptDir, 'validate_deployment_target.sh')], { ...common, DEPLOY_ATTEMPT: '../123-2' }));
  await assert.rejects(run(bash, [path.join(scriptDir, 'validate_deployment_target.sh')], { ...common, EXPECTED_DEPLOYMENT_HOST: 'production-upload.example.net', GITHUB_OUTPUT: path.join(temp, 'bad-output') }));
  await assert.rejects(run(bash, [path.join(scriptDir, 'validate_deployment_target.sh')], { ...common, WEB_SERVER_DIR: '/tmp/unsafe', GITHUB_OUTPUT: path.join(temp, 'bad-path-output') }));
});

test('development smoke validates Basic Auth, revision, routes, and noindex without credentials in URLs', async () => {
  const username = 'stage-user';
  const password = 'fake staging password';
  const sha = '89abcdef0123456789abcdef0123456789abcdef';
  const expectedAuth = `Basic ${Buffer.from(`${username}:${password}`).toString('base64')}`;
  const bypassToken = 'ci-waf-bypass-token';
  const bypassHeaderSeen = new Set();
  const server = http.createServer((request, response) => {
    bypassHeaderSeen.add(request.headers['x-deploy-smoke'] ?? '(none)');
    if (request.headers.authorization !== expectedAuth) {
      response.writeHead(401, { 'WWW-Authenticate': 'Basic realm="staging"' });
      response.end('protected');
      return;
    }
    const headers = { 'X-Robots-Tag': 'noindex, nofollow, noarchive' };
    if (request.url === '/app') {
      response.writeHead(200, { ...headers, 'Content-Type': 'text/html' });
      response.end('<html><script src="flutter_bootstrap.js"></script></html>');
    } else if (request.url === '/kubus-web-revision.txt') {
      response.writeHead(200, headers);
      response.end(`${sha}\n`);
    } else if (request.url === '/robots.txt') {
      response.writeHead(200, headers);
      response.end('User-agent: *\nDisallow: /\n');
    } else if (request.url === '/en' || request.url === '/sl') {
      response.writeHead(200, { ...headers, 'Content-Type': 'text/html' });
      response.end('<html><link rel="canonical" href="https://app.kubus.site/en"><script src="flutter_bootstrap.js" async></script></html>');
    } else {
      response.writeHead(404, headers);
      response.end('missing');
    }
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  try {
    const { port } = server.address();
    const result = await run(bash, [path.join(scriptDir, 'smoke_development_web.sh')], {
      WEB_SMOKE_URL: `http://127.0.0.1:${port}`,
      SOURCE_SHA: sha,
      HTTP_BASIC_USERNAME: username,
      HTTP_BASIC_PASSWORD: password,
      SMOKE_BYPASS_TOKEN: bypassToken,
    });
    assert.doesNotMatch(result.stdout + result.stderr, new RegExp(`${username}|${password}|${bypassToken}`));
    assert.ok(bypassHeaderSeen.has(bypassToken), 'smoke must send the X-Deploy-Smoke bypass header when the token is set');
    assert.ok(!bypassHeaderSeen.has('(none)'), 'every smoke request (incl. the unauthenticated probe) must carry the bypass header');
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
});

test('development Basic Auth remains mandatory with and without the WAF bypass header', async () => {
  const username = 'contract-user';
  const password = 'contract-password';
  const expectedAuth = `Basic ${Buffer.from(`${username}:${password}`).toString('base64')}`;
  const server = http.createServer((request, response) => {
    if (request.headers.authorization !== expectedAuth) {
      response.writeHead(401, { 'WWW-Authenticate': 'Basic realm="development"' });
      response.end('protected');
      return;
    }
    response.writeHead(200);
    response.end('ok');
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  try {
    const { port } = server.address();
    const url = `http://127.0.0.1:${port}/app`;
    const cases = [
      { bypass: false, authenticated: false, status: 401 },
      { bypass: false, authenticated: true, status: 200 },
      { bypass: true, authenticated: false, status: 401 },
      { bypass: true, authenticated: true, status: 200 },
    ];
    for (const item of cases) {
      const headers = {};
      if (item.bypass) headers['X-Deploy-Smoke'] = 'test-bypass-only';
      if (item.authenticated) headers.Authorization = expectedAuth;
      const response = await fetch(url, { headers });
      assert.equal(response.status, item.status);
      if (!item.authenticated) assert.match(response.headers.get('www-authenticate') ?? '', /^Basic /);
    }
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
});

test('web tools are verified before publication and rediscovered by every release mode', async () => {
  const release = await readFile(path.join(scriptDir, 'atomic_web_release.sh'), 'utf8');
  const pack = await readFile(path.join(scriptDir, 'package_web_tools.sh'), 'utf8');
  assert.match(pack, /docker\.io\/library\/busybox@sha256:\$manifest/);
  assert.match(pack, /--platform linux\/amd64[\s\S]*docker cp[\s\S]*sha256sum -c -[\s\S]*readelf/);
  assert.match(pack, /\^busybox_sha256=/);
  assert.match(release, /verify_busybox "\$upload"[\s\S]*--list[\s\S]*web_tools_path "\$upload"[\s\S]*mv -Tn/);
  assert.match(release, /PATH="\$PATH:\$tools\/bin"/);
  assert.match(release, /validate_contract\r?\nweb_tools_path[\s\S]*if \[ "\$mode" = watch \]/);
  assert.match(release, /deadline=\$\(\(start \+ 120\)\)[\s\S]*sleep 1[\s\S]*flock -n 9/);
  assert.doesNotMatch(release, /flock -w/);
  assert.match(release, /flock -sn 8[\s\S]*flock -n 7 \|\| exit 0/);
  assert.doesNotMatch(release.slice(release.indexOf('discard_upload()'), release.indexOf('mode="${1:-}"')), /prune_web_tools|rm .*\/tools/);
});

test('host-local policy is applied remotely without changing original artifact provenance', async () => {
  const release = await readFile(path.join(scriptDir, 'atomic_web_release.sh'), 'utf8');
  const action = await readFile(
    path.join(rootDir, '.github', 'actions', 'deploy-web-artifact', 'action.yml'),
    'utf8',
  );
  const artifactWorkflow = await readFile(
    path.join(rootDir, '.github', 'workflows', 'web-artifact.yml'),
    'utf8',
  );

  assert.match(release, /\/deploy\/dev\.kubus\.site\/auth\/passwd/);
  assert.doesNotMatch(release, /\.htpasswds|cPanel-managed/);
  assert.match(release, /write_host_policy_manifest/);
  assert.match(release, /application_htaccess_sha256/);
  assert.doesNotMatch(release, /DEV_HTPASSWD_FILE|\/home\//);
  assert.doesNotMatch(action + artifactWorkflow, /DEV_HTPASSWD_FILE|\/home\//);
  assert.match(
    action,
    /Apply and verify host-local development protection[\s\S]*?atomic_web_release\.sh" prepare[\s\S]*?Promote prepared physical release with guarded rollback[\s\S]*?atomic_web_release\.sh" promote/,
  );
  assert.match(release, /verify_artifact_release "\$candidate"[\s\S]*?apply_development_policy "\$candidate"/);
  assert.doesNotMatch(release, /(?:mv|cp).+SHA256SUMS|sha256sum.+>\s*["']?\$[^ \n]*SHA256SUMS/);
});

test('production smoke contract preserves routing, SEO, revision, takeover, and unknown-route checks', async () => {
  const source = await readFile(path.join(scriptDir, 'smoke_production_web.sh'), 'utf8');
  for (const required of [
    'root did not boot the Flutter application',
    'for route in app onboarding register support en sl',
    'does not serve the Flutter application',
    'kubus-web-revision.txt',
    'production robots.txt lacks the production sitemap',
    'unknown production route is not a real 404',
    'qa:public-takeover',
    'production_seo_contract.mjs',
  ]) assert.match(source, new RegExp(required.replaceAll('.', '\\.')));
  assert.doesNotMatch(source, /--user\s+https?:\/\/[^\s]*@/);
});

// --- Production WAF-bypass smoke contract -----------------------------------
//
// A deterministic origin that reproduces the production failure: the LiteSpeed/
// Imunify360 filter answers a "blocked" request with 415 and only lets a request
// through when it carries the exact X-Deploy-Smoke token.
//
//   mode 'exception-active'  -> correct token: real responses; else 415
//   mode 'exception-missing' -> always 415 (host rule not installed)
//   mode 'open'              -> always the real responses (no WAF)
function startWafOrigin({ token, mode, appBodyOverride }) {
  const seen = [];
  const server = http.createServer((request, response) => {
    const header = request.headers['x-deploy-smoke'];
    seen.push({ url: request.url, method: request.method, header: header ?? null });

    const authorized = header === token && token !== undefined && token !== '';
    const blocked = mode === 'exception-missing'
      || (mode === 'exception-active' && !authorized);
    if (blocked) {
      response.writeHead(415, { 'Content-Type': 'text/plain' });
      response.end('blocked by waf');
      return;
    }

    // Authorized (or open): production-like responses. Only the root probe and
    // /app are exercised by these tests; later assertions are covered elsewhere.
    // Root now boots the Flutter application directly (no 308 to /en), so the
    // root probe expects 200 with the Flutter bootstrap in the body.
    if (request.url === '/') {
      response.writeHead(200, { 'Content-Type': 'text/html' });
      response.end('<html><script src="flutter_bootstrap.js"></script></html>');
      return;
    }
    if (request.url === '/app' || request.url === '/onboarding' || request.url === '/register') {
      response.writeHead(200, { 'Content-Type': 'text/html' });
      response.end(
        request.url === '/app' && appBodyOverride
          ? appBodyOverride
          : '<html><script src="flutter_bootstrap.js"></script></html>',
      );
      return;
    }
    response.writeHead(404, { 'Content-Type': 'text/plain' });
    response.end('missing');
  });
  return new Promise((resolve) => {
    server.listen(0, '127.0.0.1', () => {
      resolve({ server, seen, port: server.address().port });
    });
  });
}

const sha40 = 'abcdef0123456789abcdef0123456789abcdef01';
const fastRoot = { SMOKE_ROOT_ATTEMPTS: '2', SMOKE_ROOT_DELAY_SECONDS: '0' };

// Minimal SOCKS5 CONNECT proxy (no auth) so a test can prove the smoke actually
// egresses through SMOKE_SOCKS_PROXY. Records every CONNECT target.
function startSocks5Proxy() {
  const connects = [];
  const server = net.createServer((socket) => {
    socket.once('data', (greeting) => {
      if (greeting[0] !== 0x05) { socket.end(); return; }
      socket.write(Buffer.from([0x05, 0x00])); // no-auth
      socket.once('data', (req) => {
        if (req[0] !== 0x05 || req[1] !== 0x01) { socket.end(); return; } // CONNECT only
        const atyp = req[3];
        let host;
        let offset;
        if (atyp === 0x01) { host = `${req[4]}.${req[5]}.${req[6]}.${req[7]}`; offset = 8; }
        else if (atyp === 0x03) { const len = req[4]; host = req.slice(5, 5 + len).toString(); offset = 5 + len; }
        else { socket.end(); return; }
        const port = req.readUInt16BE(offset);
        connects.push({ host, port });
        const target = host === '0.0.0.0' ? '127.0.0.1' : host;
        const upstream = net.connect(port, target, () => {
          socket.write(Buffer.from([0x05, 0x00, 0x00, 0x01, 0, 0, 0, 0, 0, 0]));
          socket.pipe(upstream);
          upstream.pipe(socket);
        });
        upstream.on('error', () => {
          socket.write(Buffer.from([0x05, 0x01, 0x00, 0x01, 0, 0, 0, 0, 0, 0]));
          socket.end();
        });
      });
    });
    socket.on('error', () => {});
  });
  return new Promise((resolve) => {
    server.listen(0, '127.0.0.1', () => resolve({ server, connects, port: server.address().port }));
  });
}

test('production smoke fails closed on a persistent WAF 415 and names the missing host rule', async () => {
  const token = 'prod-waf-token-DO-NOT-LEAK';
  const { server, seen, port } = await startWafOrigin({ token, mode: 'exception-missing' });
  try {
    const error = await run(bash, [path.join(scriptDir, 'smoke_production_web.sh')], {
      ...fastRoot,
      WEB_SMOKE_URL: `http://127.0.0.1:${port}/`,
      SOURCE_SHA: sha40,
      EXPECT_PUBLIC_FLUTTER_TAKEOVER: 'false',
      PUBLIC_CONTRACT_ARTWORK_ID: '00000000-0000-4000-8000-000000000000',
      SMOKE_BYPASS_TOKEN: token,
    }).then(() => null, (e) => e);

    assert.ok(error, 'smoke must fail closed when the origin persistently returns 415');
    // The failure is classified as a WAF block with the exception not installed,
    // never mistaken for an application regression.
    assert.match(error.message, /root did not boot the Flutter application/);
    assert.match(error.message, /host WAF exception for X-Deploy-Smoke is NOT active/);
    // A 415 is never converted into a pass.
    assert.doesNotMatch(error.message, /Production web smoke passed/);
    // The token value never appears in any output.
    assert.doesNotMatch(error.message, new RegExp(token));
    // The runner still sent the bypass header on the root probe (plumbing works).
    assert.ok(
      seen.some((r) => r.url === '/' && r.header === token),
      'the root probe must carry the X-Deploy-Smoke header when the token is set',
    );
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
});

test('production smoke sends the bypass header on every request and clears the WAF when the host honors it', async () => {
  const token = 'prod-waf-token-ANOTHER-SECRET';
  // Break /app so the smoke fails *after* the root probe: this proves the header
  // cleared the WAF on the root request and was resent on /app.
  const { server, seen, port } = await startWafOrigin({
    token,
    mode: 'exception-active',
    appBodyOverride: '<html>no bundle here</html>',
  });
  try {
    const error = await run(bash, [path.join(scriptDir, 'smoke_production_web.sh')], {
      ...fastRoot,
      WEB_SMOKE_URL: `http://127.0.0.1:${port}/`,
      SOURCE_SHA: sha40,
      EXPECT_PUBLIC_FLUTTER_TAKEOVER: 'false',
      PUBLIC_CONTRACT_ARTWORK_ID: '00000000-0000-4000-8000-000000000000',
      SMOKE_BYPASS_TOKEN: token,
    }).then(() => null, (e) => e);

    assert.ok(error, 'smoke must still fail on the broken /app response');
    // Root boot passed (the WAF was cleared); the failure is the app.
    assert.doesNotMatch(error.message, /root did not boot the Flutter application/);
    assert.match(error.message, /\/app does not serve the Flutter application/);
    assert.doesNotMatch(error.message, new RegExp(token));
    // Both the root probe and the /app request carried the header.
    assert.ok(seen.some((r) => r.url === '/' && r.header === token));
    assert.ok(seen.some((r) => r.url === '/app' && r.header === token));
    // No request was ever made without the header while the token was set.
    assert.ok(
      !seen.some((r) => r.header === null),
      'no smoke request may omit the bypass header when the token is configured',
    );
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
});

test('production smoke sends no bypass header when the token is absent', async () => {
  // No token: every request must be header-free, and the failure must say so.
  const { server, seen, port } = await startWafOrigin({ token: undefined, mode: 'exception-active' });
  try {
    const error = await run(bash, [path.join(scriptDir, 'smoke_production_web.sh')], {
      ...fastRoot,
      WEB_SMOKE_URL: `http://127.0.0.1:${port}/`,
      SOURCE_SHA: sha40,
      EXPECT_PUBLIC_FLUTTER_TAKEOVER: 'false',
      PUBLIC_CONTRACT_ARTWORK_ID: '00000000-0000-4000-8000-000000000000',
      // SMOKE_BYPASS_TOKEN intentionally unset.
    }).then(() => null, (e) => e);

    assert.ok(error, 'smoke fails when the origin blocks a header-free runner');
    assert.match(error.message, /SMOKE_BYPASS_TOKEN is empty/);
    assert.ok(
      seen.every((r) => r.header === null),
      'no request may carry the bypass header when the token is unset',
    );
  } finally {
    await new Promise((resolve) => server.close(resolve));
  }
});

test('waf smoke probe classifies each host state without leaking the token', async () => {
  const token = 'probe-token-STRICTLY-SECRET';
  const probe = path.join(scriptDir, 'waf_smoke_probe.sh');

  // 1. Host exception active + correct token -> reachable, exit 0.
  {
    const { server, port } = await startWafOrigin({ token, mode: 'exception-active' });
    try {
      const { stdout, stderr } = await run(bash, [probe], {
        WEB_SMOKE_URL: `http://127.0.0.1:${port}/`,
        SMOKE_BYPASS_TOKEN: token,
      });
      assert.match(stdout + stderr, /origin is reachable/);
      assert.doesNotMatch(stdout + stderr, new RegExp(token));
    } finally {
      await new Promise((resolve) => server.close(resolve));
    }
  }

  // 2. Host exception missing + token set -> not active, exit 1.
  {
    const { server, port } = await startWafOrigin({ token, mode: 'exception-missing' });
    try {
      const error = await run(bash, [probe], {
        WEB_SMOKE_URL: `http://127.0.0.1:${port}/`,
        SMOKE_BYPASS_TOKEN: token,
      }).then(() => null, (e) => e);
      assert.ok(error, 'probe must exit non-zero when the exception is not active');
      assert.match(error.message, /host WAF exception for X-Deploy-Smoke is NOT active/);
      assert.doesNotMatch(error.message, new RegExp(token));
    } finally {
      await new Promise((resolve) => server.close(resolve));
    }
  }

  // 3. Token unset -> reports the empty token, exit 1.
  {
    const { server, seen, port } = await startWafOrigin({ token: undefined, mode: 'exception-active' });
    try {
      const error = await run(bash, [probe], {
        WEB_SMOKE_URL: `http://127.0.0.1:${port}/`,
      }).then(() => null, (e) => e);
      assert.ok(error, 'probe must exit non-zero when the token is unset and the WAF blocks');
      assert.match(error.message, /SMOKE_BYPASS_TOKEN is empty/);
      assert.ok(seen.every((r) => r.header === null));
    } finally {
      await new Promise((resolve) => server.close(resolve));
    }
  }

  // 4. No WAF at all -> reachable and explicitly not a WAF block, exit 0.
  {
    const { server, port } = await startWafOrigin({ token: undefined, mode: 'open' });
    try {
      const { stdout, stderr } = await run(bash, [probe], {
        WEB_SMOKE_URL: `http://127.0.0.1:${port}/`,
      });
      assert.match(stdout + stderr, /not a WAF IP block/);
    } finally {
      await new Promise((resolve) => server.close(resolve));
    }
  }
});

// --- SSH SOCKS egress transport ---------------------------------------------

test('production smoke routes every request through SMOKE_SOCKS_PROXY when set', async () => {
  const origin = await startWafOrigin({ token: undefined, mode: 'open', appBodyOverride: '<html>no bundle</html>' });
  const socks = await startSocks5Proxy();
  try {
    const error = await run(bash, [path.join(scriptDir, 'smoke_production_web.sh')], {
      ...fastRoot,
      WEB_SMOKE_URL: `http://127.0.0.1:${origin.port}/`,
      SOURCE_SHA: sha40,
      EXPECT_PUBLIC_FLUTTER_TAKEOVER: 'false',
      PUBLIC_CONTRACT_ARTWORK_ID: '00000000-0000-4000-8000-000000000000',
      SMOKE_SOCKS_PROXY: `socks5h://127.0.0.1:${socks.port}`,
    }).then(() => null, (e) => e);

    assert.ok(error, 'smoke still fails on the broken /app response');
    // Root boot passed *through the tunnel*; failure is the app.
    assert.doesNotMatch(error.message, /root did not boot the Flutter application/);
    assert.match(error.message, /\/app does not serve the Flutter application/);
    // Proof the curl requests egressed through the SOCKS proxy to the origin.
    assert.ok(
      socks.connects.some((c) => c.port === origin.port),
      'the smoke must connect to the origin through the SOCKS proxy',
    );
  } finally {
    await new Promise((resolve) => origin.server.close(resolve));
    await new Promise((resolve) => socks.server.close(resolve));
  }
});

test('smoke fails closed when the SOCKS egress proxy is unreachable (never silently direct)', async () => {
  // Point at a closed proxy port: curl cannot tunnel, so the root probe cannot
  // reach the origin and the deploy fails rather than bypassing the tunnel.
  const origin = await startWafOrigin({ token: undefined, mode: 'open' });
  const deadPort = 1; // nothing listens here
  try {
    const error = await run(bash, [path.join(scriptDir, 'smoke_production_web.sh')], {
      ...fastRoot,
      WEB_SMOKE_URL: `http://127.0.0.1:${origin.port}/`,
      SOURCE_SHA: sha40,
      EXPECT_PUBLIC_FLUTTER_TAKEOVER: 'false',
      PUBLIC_CONTRACT_ARTWORK_ID: '00000000-0000-4000-8000-000000000000',
      SMOKE_SOCKS_PROXY: `socks5h://127.0.0.1:${deadPort}`,
    }).then(() => null, (e) => e);
    assert.ok(error, 'smoke must fail when it cannot tunnel to the origin');
    assert.match(error.message, /root did not boot the Flutter application/);
  } finally {
    await new Promise((resolve) => origin.server.close(resolve));
  }
});

test('SSH egress opener fails closed on missing config and on an unreachable host', async () => {
  const opener = path.join(scriptDir, 'open_smoke_ssh_egress.sh');
  const temp = await mkdtemp(path.join(os.tmpdir(), 'kubus-egress-'));

  // Missing required configuration -> refuses.
  const missing = await run(bash, [opener], {
    GITHUB_ENV: path.join(temp, 'env1'),
  }).then(() => null, (e) => e);
  assert.ok(missing, 'opener must refuse without SSH configuration');
  assert.match(missing.message, /is required/);

  // Fully configured but the host has no SSH endpoint -> fails closed before any
  // tunnel is advertised (no host key can be verified).
  const unreachable = await run(bash, [opener], {
    GITHUB_ENV: path.join(temp, 'env2'),
    SMOKE_EGRESS_STATE_DIR: path.join(temp, 'state'),
    SFTP_SERVER: '127.0.0.1',
    SFTP_USERNAME: 'nobody',
    SFTP_PORT: '1',
    SFTP_PRIVATE_KEY: 'not-a-real-key',
    SFTP_HOST_FINGERPRINT: 'SHA256:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
    WEB_SMOKE_URL: 'https://app.example.test/',
  }).then(() => null, (e) => e);
  assert.ok(unreachable, 'opener must fail closed when the host is unreachable');
  assert.doesNotMatch(unreachable.message ?? '', /SMOKE_SOCKS_PROXY=/);
});
