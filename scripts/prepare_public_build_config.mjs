import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const rootDir = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const required = [
  'KUBUS_BACKEND_URL',
  'KUBUS_GOOGLE_CLIENT_ID',
  'KUBUS_GOOGLE_WEB_CLIENT_ID',
  'KUBUS_GOOGLE_IOS_CLIENT_ID',
];
const optional = ['KUBUS_WALLETCONNECT_PROJECT_ID'];
const buildProfile = (process.env.KUBUS_BUILD_PROFILE || '').trim();
if (!['store', 'web'].includes(buildProfile)) {
  console.error('KUBUS_BUILD_PROFILE is required and must be store or web.');
  process.exit(1);
}
if (buildProfile === 'store') {
  if (process.env.KUBUS_WEB3_ENABLED !== 'false') {
    console.error(
      'KUBUS_WEB3_ENABLED must be exactly false for the store build profile.',
    );
    process.exit(1);
  }
  if ((process.env.KUBUS_WALLETCONNECT_PROJECT_ID || '').trim()) {
    console.error(
      'KUBUS_WALLETCONNECT_PROJECT_ID must be absent for the store build profile.',
    );
    process.exit(1);
  }
}
const analyticsBuildEnabled = (process.env.KUBUS_ANALYTICS_APP_ENABLED || 'true')
  .trim()
  .toLowerCase();
if (!['true', 'false'].includes(analyticsBuildEnabled)) {
  console.error('KUBUS_ANALYTICS_APP_ENABLED must be true or false when set.');
  process.exit(1);
}
const communityMultiMediaEnabled = (process.env.KUBUS_COMMUNITY_MULTI_MEDIA_ENABLED || 'true')
  .trim().toLowerCase();
if (!['true', 'false'].includes(communityMultiMediaEnabled)) {
  console.error('KUBUS_COMMUNITY_MULTI_MEDIA_ENABLED must be true or false when set.');
  process.exit(1);
}
const communityVideoAutoplayEnabled = (process.env.KUBUS_COMMUNITY_VIDEO_AUTOPLAY_ENABLED || 'true')
  .trim().toLowerCase();
if (!['true', 'false'].includes(communityVideoAutoplayEnabled)) {
  console.error('KUBUS_COMMUNITY_VIDEO_AUTOPLAY_ENABLED must be true or false when set.');
  process.exit(1);
}
const communityVideoPostersEnabled = (process.env.KUBUS_COMMUNITY_VIDEO_POSTERS_ENABLED || 'true')
  .trim().toLowerCase();
if (!['true', 'false'].includes(communityVideoPostersEnabled)) {
  console.error('KUBUS_COMMUNITY_VIDEO_POSTERS_ENABLED must be true or false when set.');
  process.exit(1);
}
// Support Center ticket features need backend 0.8.2 (migration 105). CI builds
// fail closed: they stay off until the repository variable
// KUBUS_SUPPORT_TICKETS_ENABLED is set to true after that backend is deployed.
const supportTicketsEnabled = (process.env.KUBUS_SUPPORT_TICKETS_ENABLED || 'false')
  .trim().toLowerCase();
if (!['true', 'false'].includes(supportTicketsEnabled)) {
  console.error('KUBUS_SUPPORT_TICKETS_ENABLED must be true or false when set.');
  process.exit(1);
}
const buildMetadata = [
  'KUBUS_APP_VERSION',
  'KUBUS_BUILD_NUMBER',
  'KUBUS_BUILD_DATE',
];

const missing = required.filter((name) => !(process.env[name] || '').trim());
if (missing.length > 0) {
  console.error(`Missing required public build configuration: ${missing.join(', ')}`);
  process.exit(1);
}

let backendUrl;
try {
  backendUrl = new URL(process.env.KUBUS_BACKEND_URL);
} catch {
  console.error('KUBUS_BACKEND_URL must be an absolute URL.');
  process.exit(1);
}
if (!['https:', 'http:'].includes(backendUrl.protocol)) {
  console.error('KUBUS_BACKEND_URL must use HTTP or HTTPS.');
  process.exit(1);
}

// The client reads its API origin from BACKEND_BASE_URL (and fails over to
// BACKEND_STANDBY_BASE_URL), not from KUBUS_BACKEND_URL, and both default to
// production. A build that will be deployed to development therefore must name
// its own backend, and must not fail over to production: it never falls back
// silently. Validation builds (not deployed) do not set the switch.
let developmentBackend = null;
if ((process.env.KUBUS_REQUIRE_STAGING_BACKEND || '').trim() === 'true') {
  const raw = (process.env.KUBUS_DEVELOPMENT_BACKEND_URL || '').trim();
  if (!raw) {
    console.error(
      'A development build needs KUBUS_DEVELOPMENT_BACKEND_URL (the public HTTPS origin of the staging backend); ' +
        'it refuses to build against the production API.',
    );
    process.exit(1);
  }
  let origin;
  try {
    origin = new URL(raw);
  } catch {
    console.error('KUBUS_DEVELOPMENT_BACKEND_URL must be an absolute URL.');
    process.exit(1);
  }
  const host = origin.hostname.toLowerCase();
  const isPrivateHost =
    host === 'localhost' || host.endsWith('.localhost') || host.endsWith('.local') ||
    host.endsWith('.internal') || !host.includes('.') || host.includes(':') ||
    /^\d+(\.\d+){3}$/.test(host);
  if (origin.protocol !== 'https:' || isPrivateHost) {
    console.error('KUBUS_DEVELOPMENT_BACKEND_URL must be a public HTTPS origin, not a local or private address.');
    process.exit(1);
  }
  if (origin.username || origin.password || (origin.pathname !== '/' && origin.pathname !== '') ||
      origin.search || origin.hash) {
    console.error('KUBUS_DEVELOPMENT_BACKEND_URL must be a bare origin (no credentials, path, query or fragment).');
    process.exit(1);
  }
  const productionHosts = new Set(['api.kubus.site', 'bapi.kubus.site']);
  const productionBase = new URL(process.env.KUBUS_BACKEND_URL).hostname.toLowerCase();
  if (productionHosts.has(host) || host === productionBase) {
    console.error('KUBUS_DEVELOPMENT_BACKEND_URL points at a production backend; a development build must use staging.');
    process.exit(1);
  }
  developmentBackend = origin.origin;
}

const values = Object.fromEntries([
  ...required.map((name) => [name, process.env[name].trim()]),
  ...(buildProfile === 'web'
    ? optional.map((name) => [name, (process.env[name] || '').trim()])
    : []),
]);
// Store builds must disable every Web3 feature. Web builds explicitly preserve
// today's real-facade/devnet behavior even when the variable is unset.
values.KUBUS_WEB3_ENABLED = buildProfile === 'store' ? false : true;
const suppliedBuildMetadata = Object.fromEntries(
  buildMetadata.map((name) => [name, (process.env[name] || '').trim()]),
);
const suppliedBuildMetadataCount = Object.values(suppliedBuildMetadata).filter(Boolean).length;
if (suppliedBuildMetadataCount > 0 && suppliedBuildMetadataCount !== buildMetadata.length) {
  console.error('CI build metadata must provide version, build number, and build date together.');
  process.exit(1);
}
if (suppliedBuildMetadataCount === buildMetadata.length) {
  if (!/^\d+\.\d+\.\d+$/.test(suppliedBuildMetadata.KUBUS_APP_VERSION)) {
    console.error('KUBUS_APP_VERSION must use X.Y.Z.');
    process.exit(1);
  }
  if (!/^\d+$/.test(suppliedBuildMetadata.KUBUS_BUILD_NUMBER)) {
    console.error('KUBUS_BUILD_NUMBER must be an integer.');
    process.exit(1);
  }
  if (!/^\d{4}-\d{2}-\d{2}$/.test(suppliedBuildMetadata.KUBUS_BUILD_DATE)) {
    console.error('KUBUS_BUILD_DATE must use YYYY-MM-DD.');
    process.exit(1);
  }
  Object.assign(values, suppliedBuildMetadata);
}
if (developmentBackend) {
  values.KUBUS_BACKEND_URL = developmentBackend;
  values.BACKEND_BASE_URL = developmentBackend;
  // Same origin as the primary, so failover can never reach production.
  values.BACKEND_STANDBY_BASE_URL = developmentBackend;
}
values.KUBUS_ENABLE_WEB_SEMANTICS = false;
// This is build capability, never consent. ConfigProvider owns the persisted
// user preference and TelemetryService requires both layers to be enabled.
values.ANALYTICS_APP_ENABLED = analyticsBuildEnabled === 'true';
values.COMMUNITY_MULTI_MEDIA_ENABLED = communityMultiMediaEnabled === 'true';
values.COMMUNITY_VIDEO_AUTOPLAY_ENABLED = communityVideoAutoplayEnabled === 'true';
values.COMMUNITY_VIDEO_POSTERS_ENABLED = communityVideoPostersEnabled === 'true';
values.SUPPORT_TICKETS_ENABLED = supportTicketsEnabled === 'true';

const outputPath = resolve(rootDir, '.dart_tool', 'public-build-defines.json');
mkdirSync(dirname(outputPath), { recursive: true });
writeFileSync(outputPath, `${JSON.stringify(values, null, 2)}\n`, 'utf8');

const iosClientId = values.KUBUS_GOOGLE_IOS_CLIENT_ID;
const iosClientIdMatch = iosClientId.match(/^([A-Za-z0-9_-]+)\.apps\.googleusercontent\.com$/);
if (!iosClientIdMatch) {
  console.error('KUBUS_GOOGLE_IOS_CLIENT_ID must be a Google iOS OAuth client ID.');
  process.exit(1);
}
const iosConfigPath = resolve(rootDir, 'ios', 'Flutter', 'Google-CI.xcconfig');
writeFileSync(
  iosConfigPath,
  [
    `KUBUS_GOOGLE_IOS_CLIENT_ID=${iosClientId}`,
    `KUBUS_GOOGLE_REVERSED_IOS_CLIENT_ID=com.googleusercontent.apps.${iosClientIdMatch[1]}`,
    '',
  ].join('\n'),
  'utf8',
);

if (process.argv.includes('--web')) {
  const indexPath = resolve(rootDir, 'web', 'index.html');
  const original = readFileSync(indexPath, 'utf8');
  const pattern = /(<meta name="google-signin-client_id" content=")[^"]*(">)/;
  if (!pattern.test(original)) {
    console.error('google-signin-client_id meta tag not found in web/index.html.');
    process.exit(1);
  }
  writeFileSync(
    indexPath,
    original.replace(
      pattern,
      (_match, prefix, suffix) => `${prefix}${values.KUBUS_GOOGLE_WEB_CLIENT_ID}${suffix}`,
    ),
    'utf8',
  );
}

console.log(`Public build configuration written to ${outputPath}.`);
