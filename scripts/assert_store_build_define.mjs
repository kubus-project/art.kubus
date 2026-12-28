import { readFileSync } from 'node:fs';

const switchName = 'KUBUS_WEB3_ENABLED';
const web3Enabled = process.env[switchName];
const args = process.argv.slice(2);
const switchDefines = [];
const defineFiles = [];

function fail(message) {
  console.error(message);
  process.exit(1);
}

function parseDefineFile(contents) {
  if (contents.trim().startsWith('{')) {
    const definitions = JSON.parse(contents);
    if (definitions === null || typeof definitions !== 'object' || Array.isArray(definitions)) {
      throw new Error('Expected a JSON object of build definitions.');
    }
    return definitions;
  }

  const definitions = {};
  for (const rawLine of contents.split('\n')) {
    const line = rawLine.trim();
    if (!line || line.startsWith('#')) continue;
    if (/^[A-Za-z_]+[A-Za-z0-9_]*\s*=\s*"""/.test(line)) {
      throw new Error('Multi-line dotenv definitions are unsupported.');
    }
    const property = /^([A-Za-z_]+[A-Za-z0-9_]*)\s*=\s*(.*)$/.exec(line);
    if (!property) throw new Error('Invalid dotenv definition line.');
    const [, name] = property;
    let value = property[2];
    const quoted = [
      /^"(.*)"\s*(?:#\s*.*)?$/,
      /^'(.*)'\s*(?:#\s*.*)?$/,
      /^`(.*)`\s*(?:#\s*.*)?$/,
    ].map((pattern) => pattern.exec(value)).find(Boolean);
    if (quoted) {
      value = quoted[1];
    } else {
      const unquoted = /^([^#\n\s]*)\s*(?:\s*#\s*.*)?$/.exec(value);
      if (unquoted) value = unquoted[1];
    }
    definitions[name] = value;
  }
  return definitions;
}

if (web3Enabled !== 'false') {
  fail(`Store build requires ${switchName} to be exactly false in the environment; refusing to build.`);
}

for (let index = 0; index < args.length; index += 1) {
  const argument = args[index];
  if (argument === '--dart-define') {
    const value = args[index + 1];
    if (value === undefined) fail('--dart-define is missing its value.');
    index += 1;
    const separator = value.indexOf('=');
    const name = separator < 0 ? value : value.slice(0, separator);
    if (name === switchName) {
      switchDefines.push(separator < 0 ? '' : value.slice(separator + 1));
    }
  } else if (argument.startsWith('--dart-define=')) {
    const value = argument.slice('--dart-define='.length);
    const separator = value.indexOf('=');
    const name = separator < 0 ? value : value.slice(0, separator);
    if (name === switchName) {
      switchDefines.push(separator < 0 ? '' : value.slice(separator + 1));
    }
  } else if (argument === '--dart-define-from-file' ||
      argument.startsWith('--dart-define-from-file=')) {
    const path = argument === '--dart-define-from-file'
      ? args[++index]
      : argument.slice('--dart-define-from-file='.length);
    if (!path) fail('--dart-define-from-file is missing its path.');
    defineFiles.push(path);
  }
}

if (switchDefines.length > 1) {
  fail(`${switchName} is defined more than once in the build arguments.`);
}
if (switchDefines.length !== 1) {
  fail(`The exact build arguments must contain one --dart-define=${switchName}=false.`);
}
if (switchDefines[0] !== 'false') {
  fail(`${switchName} must be false in the build arguments; refusing conflicting definitions.`);
}

for (const path of defineFiles) {
  let contents;
  let definitions;
  try {
    contents = readFileSync(path, 'utf8');
    definitions = parseDefineFile(contents);
  } catch (error) {
    fail(`Cannot validate --dart-define-from-file ${path}: ${error.message}`);
  }
  if (definitions !== null && typeof definitions === 'object' &&
      !Array.isArray(definitions) && Object.hasOwn(definitions, switchName)) {
    const value = definitions[switchName];
    if (value !== false && value !== 'false') {
      fail(`${switchName} in --dart-define-from-file ${path} must be boolean false or the string "false"; found ${JSON.stringify(value)}.`);
    }
  }
}

console.log('Store build environment and all define sources set Web3 to false.');
