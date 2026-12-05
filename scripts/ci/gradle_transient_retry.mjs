import { spawn } from 'node:child_process';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

export const MAX_ATTEMPTS = 4;
export const RETRY_DELAYS_MS = Object.freeze([30_000, 60_000, 120_000]);

const transientHttpStatus = /\b(?:status code\s+|HTTP(?:\/\d(?:\.\d)?)?\s+|response code\s+)(?:429|502|503|504)\b/i;
const connectionReset = /\b(?:ECONNRESET|connection reset(?: by peer)?)\b/i;
const downloadTimeout = /\b(?:timed? out|timeout|SocketTimeoutException)\b/i;
const downloadContext = /(?:could not|failed to)\s+(?:get|download|resolve)\b|\bdownloading\b|\b(?:GET|HEAD)\s+['"]?https?:\/\/|\b(?:resource|artifact)\s+['"]?https?:\/\//i;

const terminalFailurePatterns = [
  /\b(?:status code\s+404|HTTP(?:\/\d(?:\.\d)?)?\s+404)\b/i,
  /\b(?:checksum|sha(?:-?256|1)?|digest)\b[^\r\n]{0,120}\b(?:mismatch|failed|invalid|does not match|doesn't match|verification failed)\b/i,
  /\b(?:compilation failed|compilation error|compile error|unresolved reference|cannot find symbol)\b/i,
  /^\s*(?:e|error):\s+\S+/mi,
  /\b(?:tests? failed|there (?:was|were) failing tests|failing tests|assertionfailederror|assertionerror)\b/i,
];

function hasTerminalFailure(output) {
  return terminalFailurePatterns.some((pattern) => pattern.test(output));
}

function hasTransientDownloadFault(output) {
  const lines = output.split(/\r?\n/);
  return lines.some((line, index) => {
    const fault = transientHttpStatus.test(line) || connectionReset.test(line) || downloadTimeout.test(line);
    if (!fault) return false;

    const nearbyLines = lines.slice(Math.max(0, index - 3), Math.min(lines.length, index + 4));
    return downloadContext.test(nearbyLines.join('\n'));
  });
}

export function shouldRetryDownloadFailure(output) {
  const text = String(output ?? '');
  return !hasTerminalFailure(text) && hasTransientDownloadFault(text);
}

const sleep = (milliseconds) => new Promise((resolve) => setTimeout(resolve, milliseconds));

export async function runWithBoundedRetry(runAttempt, options = {}) {
  const wait = options.sleep ?? sleep;
  const onRetry = options.onRetry ?? (() => {});

  for (let attempt = 1; attempt <= MAX_ATTEMPTS; attempt += 1) {
    const result = await runAttempt(attempt);
    const exitCode = Number.isInteger(result.exitCode) && result.exitCode !== 0 ? result.exitCode : 1;

    if (result.exitCode === 0) return { exitCode: 0, attempts: attempt };
    if (attempt === MAX_ATTEMPTS || !shouldRetryDownloadFailure(result.output)) {
      return { exitCode, attempts: attempt };
    }

    const delay = RETRY_DELAYS_MS[attempt - 1];
    onRetry({ attempt, nextAttempt: attempt + 1, maxAttempts: MAX_ATTEMPTS, delay });
    await wait(delay);
  }

  return { exitCode: 1, attempts: MAX_ATTEMPTS };
}

function runCommand(command, args) {
  return new Promise((resolve) => {
    const child = spawn(command, args, { stdio: ['inherit', 'pipe', 'pipe'] });
    const output = [];

    child.stdout.on('data', (chunk) => {
      process.stdout.write(chunk);
      output.push(chunk);
    });
    child.stderr.on('data', (chunk) => {
      process.stderr.write(chunk);
      output.push(chunk);
    });
    child.on('error', (error) => {
      const message = `Unable to start Gradle dependency preflight: ${error.message}\n`;
      process.stderr.write(message);
      output.push(Buffer.from(message));
    });
    child.on('close', (code) => {
      resolve({ exitCode: code ?? 1, output: Buffer.concat(output).toString('utf8') });
    });
  });
}

async function main() {
  const args = process.argv.slice(2);
  if (args[0] === '--') args.shift();
  if (args.length === 0) {
    process.stderr.write('Usage: node gradle_transient_retry.mjs -- <command> [args...]\n');
    process.exitCode = 2;
    return;
  }

  const [command, ...commandArgs] = args;
  const result = await runWithBoundedRetry(() => runCommand(command, commandArgs), {
    onRetry: ({ attempt, nextAttempt, maxAttempts, delay }) => {
      process.stderr.write(
        `Transient download fault detected; retrying Gradle dependency preflight after ${delay / 1000}s (attempt ${nextAttempt}/${maxAttempts}, following ${attempt}).\n`,
      );
    },
  });
  process.exitCode = result.exitCode;
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  await main();
}
