const web3Enabled = process.env.KUBUS_WEB3_ENABLED;

if (web3Enabled !== 'false') {
  console.error(
    'Store build requires KUBUS_WEB3_ENABLED to be exactly false; refusing to build.',
  );
  process.exit(1);
}

console.log('Store build define is exactly false.');
