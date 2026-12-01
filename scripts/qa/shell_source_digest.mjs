// The digest of one backend input of the static shell snapshot (scripts/sync_public_shell.mjs). The backend keeps its
// sources with LF line endings in git, but a checkout with core.autocrlf writes CRLF to disk. The digest is taken over
// the LF form, so the snapshot is the same whichever checkout it was regenerated from. A lone CR is left as it is.
import { createHash } from 'node:crypto';

export function sourceDigest(bytes) {
  // latin1 maps every byte to one character, so the replacement touches only the CR of a CRLF pair.
  const lf = Buffer.from(Buffer.from(bytes).toString('latin1').replace(/\r\n/g, '\n'), 'latin1');
  return createHash('sha256').update(lf).digest('hex');
}
