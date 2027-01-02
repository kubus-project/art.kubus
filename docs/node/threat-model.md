# Node connectivity threat model

Scope: how the app protects its connection to a paired Node across the
[transport ladder](transport-ladder.md), WebRTC framing and
[signaling](signaling.md). Pairing and the Node's own local API are not covered
here.

## Central invariant

> **Transport success is not Node trust.**

Reaching *a* peer proves that packets flow, not *whose* Node it is. An IP address,
a DNS name, a WebRTC peer id and a TURN allocation are not identity. A Node has
one cryptographic identity on every route.

## Who is responsible for what

- **The app** checks the Node's identity and what it receives from it.
- **The backend** authenticates people and Nodes, introduces them and issues
  relay credentials.
- **Whoever runs the relay** is responsible for its quotas, what it keeps and
  what it logs. The app is not the point that enforces them.
- **Whoever runs a Node** is responsible for the machine and for keeping its
  Kubo RPC local.

## Threats and protections

### Node identity substitution

*Something else answers instead of the user's Node.*

On every WebRTC channel the app sends a fresh challenge, and the peer must sign
it with the key recorded at pairing before anything else is sent. The direct HTTP
routes ask for the same proof. There a proof is reused for up to five minutes for
ordinary requests, dropped when the network changes, and asked again before
capture, content, spatial and compute transfers.

The permanent Node credential is never placed in SDP and is sent only after this
proof.

### Someone else's session

*A third party asks for a Node, injects messages or repeats old ones.*

Only the account a Node is registered to can ask for it, only the two
connections of a session can send in it, recently delivered messages are refused,
and sessions end early: see [signaling](signaling.md#who-may-connect). What is
negotiated still has to pass the identity proof.

### ICE candidates

*Candidates used to probe a network.*

They pass only between the two connections of an accepted session, their size and
number are limited, they are not logged, and the app hands them to WebRTC's
standard ICE processing.

### Oversized, endless or mixed-up data

*A peer tries to exhaust memory or to slip data into another request.*

A frame carries at most 64 KiB of payload and 16 KiB of metadata, and its
declared lengths must match its actual size. The app holds at most 4 MiB of one
API response and tells the peer to stop beyond that. A stream refuses frames of
another request and frames after its final one. The sender writes the total
length and a CRC-32 into the [final frame](webrtc-protocol.md#integrity), and the
receiver checks the values stated there.

### Request duplication on failover

*A change of route repeats a write.*

A read that fails on one route may be tried on another. A write is tried again
only when it carries an idempotency key.

### Network topology disclosure

*An observer learns the operator's internal network.*

The [presence record](signaling.md#node-presence) holds no address, and SDP and
candidates are not logged.

### Relay credential theft

*A credential is copied and used for other traffic.*

The backend issues relay credentials only to signed-in people, for a limited time
and at a limited rate. The app never holds the relay's shared secret. It discards
a credential that would live longer than one hour and then connects without a
relay. It does not offer an expired one and does not log it.

### Relay abuse and privacy

*The relay is used as free bandwidth, or reads what it carries.*

The relay is a [separate service](turn-and-relay.md). WebRTC encrypts the data
channel between the app and the Node, so the relay sees addresses, sizes and
ciphertext. The app ranks the relay last, and far lower still for bulk uploads,
transfers of 8 MiB or more and metered networks.

### Public Kubo RPC

*IPFS RPC reachable from the internet.*

Over these routes the app asks only for the Node's `/local/v1/` API, never for
Kubo RPC.
