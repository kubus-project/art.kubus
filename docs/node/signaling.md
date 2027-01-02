# Signaling

How two already-paired peers find each other.

## Scope

Signaling is **control-plane metadata used to establish a connection**. Three
things are kept apart:

- **control plane** (this document): the backend, which authenticates, signals
  and issues short-lived TURN credentials
- **data plane**: the Node, which holds private content
- **relay**: a separate service that forwards encrypted packets when direct
  connectivity fails; see [TURN and relay](turn-and-relay.md)

Captures, processed scenes and other private content travel on the established
connection, not through signaling.

## Why a central component is acceptable here

Two peers behind NAT cannot find each other unaided; something both can reach has
to introduce them. The introducer sees **that** a device wants to reach a Node,
and when, not **what** they exchange. It is a hybrid, not a fully decentralised
system: a small, short-lived control plane and a private data plane.

## Who may connect

- A person signs in with their account and can reach only Nodes registered to
  that account.
- A Node signs in with its operator token and can speak only for a Node that
  belongs to the token's wallet.
- Messages of a session pass only between the two connections in it.

## Messages

| Event | Sent by | Purpose |
| ----- | ------- | ------- |
| `session:request` | device | Asks to reach a Node, by `nodeId` |
| `session:accept` / `session:reject` | Node | Decides; the device waits for this before the offer |
| `signal:offer` | device | Session description, with the short-lived ICE settings |
| `signal:answer` | Node | The Node's session description |
| `signal:candidate` | either | One transport candidate |
| `session:ice-restart` | either | Asks to negotiate the route again |
| `session:close` | either | Ends the session; the app does so once connected |

Every `signal:*` message carries the `sessionId` and a `messageId`. The backend
checks the envelope: the sender belongs to the session, the session is accepted
and still open, the message is within the size limits, and its id is not among
those recently delivered. It then passes the message on.

**Transport success is not Node trust.** What the app demands before it trusts
the peer is in the [threat model](threat-model.md#node-identity-substitution).

## Retention and logging

The backend ends a request that the Node has neither accepted nor rejected after
30 seconds; the app stops waiting after 20. An accepted session ends after 120
seconds without a message, and at the latest 30 minutes after it was created.
These are the defaults.

Sessions are held in memory. Neither the backend nor the app writes SDP or ICE
candidates to its logs: they contain network addresses and session credentials.

## Node presence

While a Node is connected, the backend keeps a small record of it in memory. The
owner's client can ask with `presence:query`, and for an online Node the
`presence` field of the **backend's answer** looks like this (made-up values):

```json
{
  "nodeId": "node-example",
  "protocolVersion": 1,
  "fingerprint": "example-fingerprint",
  "online": true,
  "lastSeenAt": "2030-01-01T12:00:00.000Z",
  "capabilities": { "relay": false, "directConnect": true, "resumable": false }
}
```

**No address is in it**, and no endpoint, credential or capture count. Private
LAN addresses belong in candidate exchange between the two peers, not in a record
the control plane holds.

## Without signaling

Only the WebRTC routes, direct and relayed, need it. The local network and an
operator's own HTTPS address are reached directly, without the backend. See the
[transport ladder](transport-ladder.md).

## Files

- `lib/services/node/rtc/node_signaling_client.dart`: the app's side of
  signaling
- `lib/services/node/rtc/node_rtc_connector.dart`: proves the peer is the
  paired Node
