import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import test from 'node:test';

import {
  MAX_ATTEMPTS,
  RETRY_DELAYS_MS,
  runWithBoundedRetry,
  shouldRetryDownloadFailure,
} from './gradle_transient_retry.mjs';

const wrapper503 = 'Exception in thread "main" java.io.IOException: Server returned HTTP response code: 503 for URL: https://services.gradle.org/distributions/gradle-8.14.3-all.zip';
const wrapper429 = 'Exception in thread "main" java.io.IOException: Server returned HTTP response code: 429 for URL: https://services.gradle.org/distributions/gradle-8.14.3-all.zip';

function fakeCommand(output, exitCode) {
  let attempts = 0;
  return {
    get attempts() {
      return attempts;
    },
    run() {
      attempts += 1;
      const source = `process.stdout.write(${JSON.stringify(output)}); process.exitCode = ${exitCode};`;
      return new Promise((resolve) => {
        const child = spawn(process.execPath, ['-e', source], { stdio: ['ignore', 'pipe', 'pipe'] });
        const chunks = [];
        child.stdout.on('data', (chunk) => chunks.push(chunk));
        child.stderr.on('data', (chunk) => chunks.push(chunk));
        child.on('close', (code) => {
          resolve({ exitCode: code ?? 1, output: Buffer.concat(chunks).toString('utf8') });
        });
      });
    },
  };
}

test('retry classifier keeps the review samples tied to one request', () => {
  const retryable = [
    ...[429, 502, 503, 504].map((status) =>
      `> Could not GET 'https://repo.maven.apache.org/maven2/example/thing/1.0/thing-1.0.pom'. Received status code ${status} from server: Service Unavailable`,
    ),
    "> Could not HEAD 'https://repo.maven.apache.org/maven2/example/thing/1.0/thing-1.0.pom'\n    > status code: 503",
    "> Could not download 'https://repo.maven.apache.org/maven2/example/thing/1.0/thing-1.0.pom'\n    > HTTP response code: 504",
    "> Failed to download artifact from https://repo.maven.apache.org/maven2/example/thing/1.0/thing-1.0.pom\n    > Read timed out",
    "> Could not GET 'https://repo.maven.apache.org/maven2/example/thing/1.0/thing-1.0.pom'\n    > Connection reset by peer",
    'java.net.SocketTimeoutException: Read timed out for URL: https://repo.maven.apache.org/maven2/example/thing/1.0/thing-1.0.pom',
    'java.net.ConnectException: Connect to repo.maven.apache.org timed out',
    wrapper503,
    wrapper429,
    wrapper503.replace('response code: 503', 'response code 504'),
  ];

  for (const output of retryable) {
    assert.equal(shouldRetryDownloadFailure(output), true, output);
  }

  const proximityFalsePositives = [
    'Could not resolve foo:bar:1.0\nconnect timeout=429 HTTP 503 test',
    'Downloading dependencies\nstatus code 429 in http test',
    'Failed to download resource; test HTTP 503 handler timed out',
    'Downloading https://services.gradle.org/x.zip\nTimeout waiting to lock build',
    'java.net.SocketException: Connection reset',
    'java.net.SocketTimeoutException: Read timed out',
  ];

  for (const output of proximityFalsePositives) {
    assert.equal(shouldRetryDownloadFailure(output), false, output);
  }

  const terminalWins = [
    "Could not GET 'https://repo.maven.apache.org/maven2/example/thing/1.0/thing-1.0.pom'. Received status code 404 from server",
    "Could not GET 'https://repo.maven.apache.org/maven2/example/thing/1.0/thing-1.0.pom'. Received status code 429 from server\nCompilation failed: unresolved reference",
    'Could not verify checksum: checksum mismatch for artifact example-1.0.jar\n' + wrapper503,
  ];

  for (const output of terminalWins) {
    assert.equal(shouldRetryDownloadFailure(output), false, output);
  }
});

test('fake child commands use an injected zero-wait clock and preserve outcomes', async () => {
  assert.equal(MAX_ATTEMPTS, 4);
  assert.deepEqual(RETRY_DELAYS_MS, [30_000, 60_000, 120_000]);

  const waits = [];
  const transient = fakeCommand(
    "> Could not GET 'https://repo.maven.apache.org/maven2/example/thing/1.0/thing-1.0.pom'\n    > Received status code 503 from server",
    1,
  );
  const transientResult = await runWithBoundedRetry(transient.run, { sleep: async (delay) => waits.push(delay) });
  assert.deepEqual(transientResult, { exitCode: 1, attempts: 4 });
  assert.equal(transient.attempts, 4);
  assert.deepEqual(waits, [30_000, 60_000, 120_000]);

  waits.length = 0;
  const compile = fakeCommand('Compilation failed: unresolved reference to missingSymbol', 1);
  const compileResult = await runWithBoundedRetry(compile.run, { sleep: async (delay) => waits.push(delay) });
  assert.deepEqual(compileResult, { exitCode: 1, attempts: 1 });
  assert.equal(compile.attempts, 1);
  assert.deepEqual(waits, []);

  for (const [output, expectedExitCode] of [
    ['releaseRuntimeClasspath\n\\--- example:dependency:1.0 FAILED\nCould not GET https://repo.maven.apache.org/example.pom. Received status code 429 from server', 0],
    ['Gradle dependency preflight completed successfully', 0],
  ]) {
    waits.length = 0;
    const command = fakeCommand(output, expectedExitCode);
    const result = await runWithBoundedRetry(command.run, { sleep: async (delay) => waits.push(delay) });
    assert.deepEqual(result, { exitCode: expectedExitCode, attempts: 1 }, output);
    assert.equal(command.attempts, 1, output);
    assert.deepEqual(waits, [], output);
  }

  waits.length = 0;
  const terminalCode = fakeCommand('Compilation failed: missingSymbol', 7);
  const terminalResult = await runWithBoundedRetry(terminalCode.run, { sleep: async (delay) => waits.push(delay) });
  assert.deepEqual(terminalResult, { exitCode: 7, attempts: 1 });
  assert.equal(terminalCode.attempts, 1);
  assert.deepEqual(waits, []);
});
