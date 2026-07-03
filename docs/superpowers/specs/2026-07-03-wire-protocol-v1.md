# polleneus wire protocol — v1 (normative)

**Status:** v1 DRAFT for the cross-platform freeze · **Date:** 2026-07-03
**Purpose:** the single normative source an independent implementation (e.g. the iOS client) builds to for
**byte-compatible** interop with the Android client. Where this spec and any implementation disagree, **this
spec is authoritative** — file an issue, do not diverge silently. It likewise supersedes byte-level statements
(blob sizes, combiner, labels) in earlier documents — including the Phase-I iOS kickoff spec and pre-freeze
status docs, which carry the old **1525-B** figure from before the Q7/Q10 hardening; the number is now 1513.

**Conformance is proven by fixtures, not by reading code.** The conformance vectors (§12) are the gate: a
fixture failure on either platform blocks merge. Nothing ships before B1 (independent security audit); this
spec defines the wire, not a shipping decision.

**Notation.** `‖` = concatenation. `u64 BE` / `u32 BE` / `u16 BE` = unsigned big-endian integers. All
multi-byte integers on the wire are **big-endian**. Byte ranges are inclusive, 0-indexed. "raw" X25519 =
the 32-byte u-coordinate (RFC 7748); "SPKI" X25519/ML-KEM = the X.509 SubjectPublicKeyInfo DER encoding.
Labels are UTF-8 bytes with **no** length prefix or terminator unless stated. MUST/SHOULD/MAY per RFC 2119.

---

## 1. Invariants this wire enforces

1. **One fixed blob length.** Every sealed wire blob is **exactly 1513 bytes** — size is a fingerprint, so
   all blobs (real, cover, relayed) are byte-length-identical.
2. **No routing/targeting metadata on the wire.** No recipient identifier, no hop list; only content-address
   ids in reconciliation.
3. **Sealed-sender.** The author identity lives **inside** the AEAD, never in cleartext.
4. **Content-addressed + immutable.** `id = SHA-256(wire)`; the TTL header is sender-set and immutable, so
   it is inside the id.

---

## 2. Sealed wire blob — byte layout (1513 B)

| Range | Len | Field | Notes |
|---|---|---|---|
| `[0..7]` | 8 | `creation_ms` u64 BE | sender's wall clock at inject (Unix ms) |
| `[8..11]` | 4 | `ttl_ms` u32 BE | chosen lifetime (validated §7) |
| `[12..1099]` | 1088 | `mlkem_ct` | ML-KEM-768 ciphertext = X-Wing `ct_M` |
| `[1100..1131]` | 32 | `ephX25519_pub` | **raw** X25519 = X-Wing `ct_X` |
| `[1132..1163]` | 32 | `commit` | key commitment (§4) |
| `[1164..1175]` | 12 | `nonce` | ChaCha20-Poly1305 nonce, uniform random |
| `[1176..1480]` | 305 | `aead_ct` | AEAD of the 289 B inner (§3) + 16 B Poly1305 tag |
| `[1481..1512]` | 32 | `sender_tag` | deniable sender-auth tag (§5) |

Define:
- **`ttl_header`** = `[0..11]` (12 B).
- **`sealed_blob`** = `[12..1480]` (1469 B) = `mlkem_ct ‖ ephX25519_pub ‖ commit ‖ nonce ‖ aead_ct`. This is
  the X-Wing/AEAD ciphertext the KEM and sender-auth operate over. It does **not** include the TTL header or
  the sender tag.
- **`wire`** = `ttl_header ‖ sealed_blob ‖ sender_tag` (1513 B).
- **`id`** = `SHA-256(wire)` (32 B). Receivers MUST recompute and reject any blob whose SHA-256 ≠ its
  claimed id (§8).

A receiver MUST drop (never truncate/pad) any received blob whose length ≠ 1513. The drop is silent (no
error frame on the wire).

---

## 3. Inner plaintext (289 B, fixed) + padding

The plaintext sealed by the AEAD is a constant **289 bytes**:

```
inner = sender_contactId(32) ‖ text_len(u16 BE) ‖ text(text_len bytes) ‖ zero_padding
```
- `sender_contactId` (32 B) = the author's contact id (§9.1) — sealed-sender identity.
- `text_len` ≤ **255** (the message cap; `text_len > 255` ⇒ the whole message is discarded post-decrypt).
- `text` = the UTF-8 message bytes. Senders MUST emit valid UTF-8. A receiver MUST decode with **U+FFFD
  replacement** for invalid sequences and MUST NOT discard a message for invalid UTF-8 — identical wire
  bytes must yield a visible message on every platform (note for iOS: Swift's `String(data:encoding:)`
  returns nil on malformed input; use a replacing decode). v1 does not additionally normalize.
- `zero_padding` fills `inner` to exactly 289 B. **The padding MUST be all-zero, and a receiver MUST reject
  a decrypted inner whose padding bytes are not all zero** (canonical form; closes a covert channel inside
  the AEAD). `INNER_LEN = 32 + 2 + 255 = 289`.

---

## 4. KEM — standard X-Wing (draft-connolly-cfrg-xwing-kem-06)

The recipient identity is an X-Wing public key: an ML-KEM-768 public key **and** an X25519 public key. Seal
encapsulates to both; `K` is the 32-byte X-Wing shared secret, used directly as the AEAD key.

**Combiner (draft-06 §5.3), byte-exact:**
```
K = SHA3-256( ss_M ‖ ss_X ‖ ct_X ‖ pk_X ‖ XWingLabel )
    XWingLabel = 5c 2e 2f 2f 5e 5c        (the 6 ASCII bytes "\.//^\", appended LAST)
    ss_M  = ML-KEM-768 shared secret            (32 B)
    ss_X  = X25519 shared secret                (32 B, raw)
    ct_X  = ephemeral X25519 public key          (32 B, raw)   — the wire ephX25519_pub
    pk_X  = recipient's STATIC X25519 public key (32 B, raw)
```
- The ML-KEM ciphertext `ct_M` is **NOT** in the combiner (by design; draft §6).
- The X25519 leg is **ephemeral–static**: the sender draws a fresh ephemeral X25519 keypair, sends `ct_X`
  (its public key) on the wire, and computes `ss_X = X25519(eph_priv, recipient_static_pub)`; the recipient
  computes `ss_X = X25519(recipient_static_priv, ct_X)`.
- No all-zero `ss_X` rejection is required on this envelope leg (X-Wing's hybrid combiner + the IND-CCA
  ML-KEM leg carry security). This is standard-conformant; do not add a non-standard check here.
- This matches Apple CryptoKit's `XWingMLKEM768X25519` (draft-06); an implementation MAY use that native
  type or compose the primitives, provided it matches the combiner KATs (§12).

**Key commitment (`commit`, 32 B):**
```
commit = SHA-256( "polleneus-commit-v1" ‖ K )
```
Used as the AEAD AAD so a wrong key is rejected (key-committing AEAD, Hash-then-Encrypt).

---

## 5. AEAD + sender-auth

**AEAD** = ChaCha20-Poly1305 (RFC 8439):
- key = `K` (the 32-B X-Wing shared secret), used directly (no intermediate KDF).
- nonce = the 12-B `nonce` field, **uniform random per seal**. `K` is single-use (fresh KEM per message),
  so nonce reuse is structurally impossible; a receiver places no structure requirement on the nonce.
- AAD = `commit` (exactly the 32-B commitment, nothing else).
- plaintext = the 289-B `inner` (§3); ciphertext+tag = the 305-B `aead_ct`.

**Open-path discipline:** wrong recipient, bad commitment, and AEAD-reject MUST all yield an
indistinguishable silent null (trial-decrypt). An implementation MUST NOT expose distinguishable
error/timing between "not for me" and "tampered".

**Sender-auth tag (`sender_tag`, 32 B)** — a deniable, authenticated "from":
```
sender_tag = HMAC-SHA256( K_auth, SHA-256(sealed_blob) ‖ "polleneus-senderauth-v0" )
K_auth     = HKDF-SHA256( ikm = K_pair, salt = "" (empty), info = "polleneus-senderauth-v0" )   → 32 B
```
- `sealed_blob` is the 1469-B field from §2 (NOT the whole wire).
- `K_pair` is the pairwise root key from pairing (§10.4). The MAC MUST be HMAC-SHA-256 (committing); never
  Poly1305/GMAC (partitioning-oracle risk).
- **When the sender has no `K_pair` with the recipient** (e.g. an unproven relay path), the field MUST be
  **32 uniform-random bytes** — wire-indistinguishable from a real tag (byte-uniformity).
- **Receiver verification (normative):** verification runs only **after** a successful AEAD open. The
  receiver looks up the **single** `K_pair` keyed by the decrypted `sender_contactId` and verifies the tag
  under that key alone; it MUST NOT trial-verify against other contacts' keys (flood-cost amplification),
  and MUST NOT evaluate the tag before decryption. **No `K_pair` for the claimed sender and a tag that
  fails to verify are the same outcome:** the message is surfaced as **"Unproven"** and is still
  stored/relayed. A failed tag MUST NOT cause a drop — the tag sits outside the AEAD, so treating a
  mismatch as fatal would let a relay suppress otherwise-valid mail by republishing it with a corrupted
  tag under a new id.
- **HONEST LIMIT (DSA-02):** `sender_tag` covers `sealed_blob` **only, not the `ttl_header`**. A relay can
  therefore shift a message's TTL within the validated `[1 min, 7 d]` window while preserving
  sender-authenticity. v1 carries this as a stated limit (the id changes with the TTL, so a tampered blob
  is a *different* id, but the tag alone does not detect header tampering).

---

## 6. GATT service, roles, MTU

One BLE service carries both mesh reconciliation and pairing.

| Role | UUID (16-bit alias in the SIG base `0000xxxx-0000-1000-8000-00805f9b34fb`) |
|---|---|
| Service `SVC` | `0000b2b2-…` |
| `CHR_OFFER` | `0000b2c1-…` (write: OFFER inventory) |
| `CHR_REQUEST` | `0000b2c2-…` (read: want list) |
| `CHR_DATA` | `0000b2c3-…` (write: blob fragments) |
| `CHR_PAIR` | `0000b1c4-…` (write/read: pairing ceremony frames) |
| `PAIR_SVC` | `0000b1b3-…` (**advert-only flag UUID** — see §10.1) |

(These are 16-bit aliases the Bluetooth SIG has not assigned; v1 squats them. Implementations MUST use these
exact UUIDs.)

**Roles.** Every node simultaneously advertises `SVC` (connectable, no device name), scans filtered on
`SVC`, runs the GATT server, and opportunistically connects as a central (one central link at a time).

**MTU / transfer sizes.** Two of the four characteristics are app-layer fragmented; two are **not**:
- `CHR_DATA` and `CHR_PAIR` frames carry their own length/offset headers (a DATA frame is ≤ 220 B, a PAIR
  frame ≤ 189 B — see §10.2/§11) and are MTU-independent *above* the floor: each frame travels as a single
  ATT write, so a usable link needs a negotiated MTU ≥ 223 (220-B frame + 3-B ATT header). A node MUST
  treat a link granting less as unusable (disconnect; no sub-frame splitting is defined in v1).
- **`CHR_OFFER` and `CHR_REQUEST` are headerless.** The OFFER is a **single** characteristic write of up to
  512 B (16 × 32-B ids); the REQUEST is a headerless value of up to 512 B read via standard GATT long-read
  offset continuation. Normatively: a central MUST size its OFFER write to the **negotiated** MTU (payload
  ≤ MTU − 3) and MUST read the REQUEST with offset continuation (CoreBluetooth does this transparently); a
  server MUST accept OFFER writes up to 512 B and MUST serve REQUEST reads at arbitrary offsets.
- A central that can request an explicit ATT MTU SHOULD request 517; centrals that cannot (iOS) use what
  the OS negotiates.

> **Reference-status note (honesty).** The current Android client sizes its OFFER against the *requested*
> 517 rather than the granted MTU (it discards `onMtuChanged`) and does not implement prepared/long-write
> reassembly on `CHR_OFFER`. Every lab-fleet link grants 517, so this has not bitten on hardware, but it
> deviates from the rule above — tracked as pre-freeze client work (§15).

---

## 7. TTL semantics

`creation_ms` and `ttl_ms` are sender-set and immutable. On receipt a node MUST validate against its **local
wall clock** `now` (v1 is explicitly local-clock; the clock-independent design (P3) is deferred and disclosed):

```
accept iff  wire.size == 1513
       and  SHA-256(wire) == id
       and  60_000 ≤ ttl_ms ≤ 604_800_000            (1 minute .. 7 days)
       and  creation_ms ≤ now + 300_000              (≤ 5 min future skew)
       and  now < creation_ms + ttl_ms               (not already expired)
absolute expiry = creation_ms + ttl_ms
```
Any failure ⇒ **drop-and-forget** (§8). A node MUST sweep its store on its local clock, dropping blobs whose
absolute expiry ≤ `now`.

---

## 8. Dedup, anti-replay, and the expired-set

- **Dedup is content-address:** a node MUST NOT re-accept an id it already holds.
- **The "expired-set"** filters ids out of future OFFER want-lists (§11). Its retention is device-local
  policy: the reference client holds it in memory for the process lifetime — it is never pruned by a time
  window while the process lives, and it does **not** survive a restart. An implementation MAY persist it,
  accepting the unbounded-growth trade-off. **Only a genuine TTL sweep** — expiry of inventory the node
  accepted and vouched for — MAY add an id to the expired-set.
- **A receive-path validation failure (bad length, id ≠ SHA-256(wire), ttl out of range, future skew,
  already-expired-in-flight) MUST be drop-and-FORGET — it MUST NOT write the expired-set.** (Blacklisting on
  an attacker-supplied id would let a single malformed frame permanently suppress a target message and grow
  memory without bound. This is normative: a conformant receiver never blacklists on receive.)
- A capacity eviction (§below) MUST NOT add to the expired-set either.
- Duplicate/expired-in-flight receipts are dropped silently (no signal to the sender).

**Store bounds (device-local policy, but shapes what a peer may expect a node to still carry):** the client
caps the store and, on overflow, evicts the **oldest-by-creation** cohort (uniform-random tie-break within
the oldest cohort; accept-then-evict-to-fit, so a forged-old arrival into a full store evicts itself).

---

## 9. Identity, contact id, bundle, device key

### 9.1 Identity & contact id
An identity is an (ML-KEM-768 keypair, X25519 keypair). Public keys are exchanged X.509-SPKI-encoded.
```
contactId = SHA-256( x25519Pub_SPKI ‖ mlkemPub_SPKI )        (32 B)   — x25519 FIRST
token     = contactId[0..7]                                   (8 B)
```
**Ordering trap (normative):** the contact-id hash puts **x25519 first**, but the pairing *bundle* (§9.2)
carries **mlkem first**. Both orders are load-bearing and MUST be implemented exactly; deriving the contact
id from "bundle order" yields a different id and breaks all cross-platform SAS/verification.

### 9.2 Pairing bundle
```
bundle = mlkemPub_SPKI ‖ x25519Pub_SPKI         (mlkem first; x25519 is the TRAILING 44 bytes)
```
The X25519 SPKI is exactly 44 bytes (12-B DER header `30 2a 30 05 06 03 2b 65 6e 03 21 00` ‖ 32-B raw key);
a bundle is split by taking the trailing 44 bytes as x25519 and the remainder as ML-KEM. The exact bundle
length and the ML-KEM SPKI DER prefix are pinned by the fixtures (§12).

### 9.3 Device-key display
The user-visible device key is derived from `contactId` for display only (Crockford base32 of the leading
60 bits, rendered `XXXX-XXXX-XXXX`). Both platforms MUST render the identical string for the same key; the
exact derivation is pinned by a fixture (§12).

---

## 10. Pairing ceremony (commit-before-reveal, PQ)

Pairing establishes a mutually-verified contact and the pairwise root key `K_pair`, over an in-person SAS
compare. The crypto sequence is unchanged from the hardware-validated client; **§10.1 (discovery) is the v1
target that changes how the ceremony is bootstrapped** (see the Phase-B note).

### 10.1 Discovery + who-drives (v1 target)
A pairing node advertises the `PAIR_SVC` **UUID alone** (no advertised service data — an iOS peripheral can
advertise only local-name + service-UUID keys, so a token cannot ride the advert). Both foreground nodes
advertise `PAIR_SVC` and scan; on discovering a peer's `PAIR_SVC`, a node connects as central.

The 8-byte `token` (§9.1) is exchanged over `CHR_PAIR` as a **round-0 frame (`R_TOKEN = 0`) before COMMIT**.
Both sides then compute the role: `iAmInitiator = compareUnsigned(myToken, peerToken) ≤ 0`. The lower-token
side is the initiator `I`; the higher-token side is the responder `R`. The **lower-token side drives as
central** — if the higher-token side connected first, it disconnects and lets the peer drive — so the crypto
sequence below runs unchanged with `central == initiator`.

Two guards are normative on round 0:
- A receiver MUST reject an `R_TOKEN` frame whose `totalLen ≠ 8` (**non-security** failure: abort the
  attempt; token comparison over mismatched lengths is undefined and platform-divergent).
- **Equal tokens** (a 2⁻⁶⁴ accident — or a peer simply echoing back the token it just received) leave no
  higher-token side, so the role rule cannot resolve. Both sides MUST abort as a **non-security** failure
  (retry permitted); an implementation MUST NOT proceed with both sides as initiator. Without this rule a
  token echo ends in a KC mismatch — a false "SECURITY abort" for what is a liveness failure.

> **Phase-B note.** The current Android client instead advertises the token in advertisement *service data*
> and derives the role pre-connect. Migrating Android to the round-0 design above is Phase-B hardware work
> (pure BLE choreography with no unit-testable core, on a hardware-validated ceremony). iOS builds to §10.1;
> Android conforms to it in Phase B. The **crypto** of §10.2–10.5 is settled and fixture-backed now.

### 10.2 Ceremony framing
Each ceremony message is fragmented into frames on `CHR_PAIR`:
```
frame = [round: u8][totalLen: u32 BE][offset: u32 BE] ‖ chunk        (header = 9 B, chunk ≤ 180 B)
rounds:  R_TOKEN=0, R_COMMIT=1, R_REVEAL=2, R_CT=3, R_KC=4
```
`totalLen` ≤ 8192. An empty read response means "not ready, poll again". `CHR_PAIR` reads are stateful
frame-at-a-time (each read returns the next unread frame; the read offset is ignored). Inbound pairing MUST
be rejected unless the human has enabled pairing mode (consent gate).

### 10.3 Sequence (I = initiator/central, R = responder/server)
```
0.  I⇄R   R_TOKEN   : exchange the 8-B tokens; derive roles (§10.1)
1.  I→R   R_COMMIT  : COMMIT_I = commit(bundle_I)                       (32 B, §10.5)
2.  R→I   R_COMMIT  : COMMIT_R = commit(bundle_R)                       (via read)
3.  I→R   R_REVEAL  : bundle_I           — R verifies vs COMMIT_I BEFORE trusting it
4.  R→I   R_REVEAL  : bundle_R           — I verifies vs COMMIT_R BEFORE trusting it
5.  R→I   R_CT      : ct = ML-KEM-768 encapsulate to I's identity ML-KEM key   (1088 B)
                       (R sends CT only AFTER its REVEAL was fully read)
6.  I→R   R_KC      : KC_I = kc(K_pair, "I")                            (32 B)
7.  R→I   R_KC      : KC_R = kc(K_pair, "R")                            (32 B)
```
Both peers derive `K_pair` (§10.4): `I` from `mlkem_ss = decapsulate(ct)`, `R` from the `ss` it produced at
encapsulation. Each verifies the other's KC before accepting. A **commit-mismatch** (a revealed bundle not
matching its commitment) and a **KC-mismatch** are **SECURITY aborts** (surface "codes didn't match; nothing
saved"; persist nothing). Timeout (45 s), disconnect, and GATT errors are non-security failures.

After a successful ceremony the contact is stored PENDING; the human SAS compare (§10.5) upgrades it to
VERIFIED. A node MUST refuse to *send* to a non-VERIFIED contact (fail-closed).

### 10.4 K_pair (post-quantum) and K_auth
```
K_pair = HKDF-SHA256( ikm  = X25519(myX25519_priv, peerX25519_pub) ‖ mlkem_ss,     (X25519 leg FIRST)
                      salt = "polleneus-pair-v0",
                      info = lower(myX25519Pub_SPKI, peerX25519Pub_SPKI) ‖ higher(…) )   → 32 B
```
- `mlkem_ss` is the single shared secret both hold (R encapsulated it to I's ML-KEM key; I decapsulated it).
- The X25519 static-static leg MUST reject an all-zero shared secret (RFC 7748 §6.1 — low-order/identity
  point). `lower`/`higher` order the two 44-B x25519 SPKIs unsigned-lexicographically, so both roles derive
  the identical `K_pair`.
- `K_auth = HKDF-SHA256(ikm = K_pair, salt = "", info = "polleneus-senderauth-v0")` (§5).
- The classical-only `deriveKpair` (X25519 leg alone) is **not** part of v1; a conformant implementation
  does not implement it (a no-ct peer re-pairs to obtain a PQ `K_pair`).

### 10.5 Commit, SAS, KC (byte-exact)
```
commit(bundle) = SHA-256( "polleneus-pair-commit-v1" ‖ bundle )                        (32 B)

SAS = %06d( be_uint( SHA-256("polleneus-pair-sas-v0" ‖ lower ‖ higher)[0..7] ) mod 1_000_000 )
      where lower/higher = the two FULL bundles ordered by their trailing 44-B x25519 SPKI, unsigned-lex.
      6 decimal digits, zero-padded, rendered with a locale-independent formatter, displayed grouped 3+3.

KC(K_pair, role) = HMAC-SHA256( K_pair, "polleneus-pair-kc-v1" ‖ role ),  role ∈ {"I","R"}   (32 B)
```
The SAS is over the two **bundles only** (the ML-KEM ciphertext is not in the SAS). The `be_uint` reduction
is **unsigned** mod 10^6.

---

## 11. Reconciliation (store-carry-forward)

Per central→server connection (brief connect → reconcile → disconnect):
1. Central writes **OFFER** = concatenated 32-B ids of its inventory (bounded — see below).
2. Server computes `want = offered ∧ ¬has ∧ ¬expired-set`.
3. Central reads **REQUEST** = the want list (32-B ids, in the server's want order).
4. Central writes **DATA** for each wanted id, then disconnects.

**DATA framing (mesh blobs):**
```
data_frame = id(32) ‖ totalLen(u32 BE) ‖ offset(u32 BE) ‖ chunk        (chunk ≤ 180 B)
```
Reassembly is keyed by (peer, id); the receiver MUST validate the completed blob per §7/§8 before storing.
**Reassembly memory MUST be bounded:** a receiver MUST reject a DATA stream whose `totalLen ≠ 1513`
**before allocating** (every valid blob is 1513 B), MUST bound the number of concurrent reassembly streams
it holds (the bound is device-local; one in-flight stream per peer suffices, since a central pushes blobs
one at a time), and MUST discard incomplete reassembly state when the peer disconnects.

> **Reference-status note (honesty).** The current Android client enforces the 1513 length only at
> completion (§7): pre-completion it allocates the claimed `totalLen` (capped at 8 MiB) per stream, holds
> no stream-count bound, and frees state only on completion. Closing this is tracked pre-freeze client
> work (§15); the rule above is what both platforms converge on.

This is **one-way push per connection** (the central pushes; it does not pull). Bidirectional sync is a role
swap on a later connection. Per-peer reconnection is rate-limited (the client uses an 8-s cooldown, cleared
when the local node has something new to send). **Open for v1 (to pin before ship):** OFFER inventory is
bounded by MTU and currently selected in hash-map order, so with more held blobs than fit one OFFER,
completeness across repeated connections is not guaranteed — v1 SHOULD define a deterministic/rotating OFFER
selection (tracked; not yet resolved).

---

## 12. Conformance fixtures (the interop gate)

Both platforms' CI MUST pass these; a mismatch on either side blocks merge. Because ML-KEM encapsulation is
randomized-only on some platforms (e.g. CryptoKit exposes no derandomized encapsulation), KEM fixtures are
**decapsulation-direction** (fixed private key + fixed ciphertext → expected output) plus a **live
round-trip** for the encapsulation direction.

Required vectors (to be generated from the Android reference and committed under the fixtures path):
1. **X-Wing combiner KATs** — `(ss_M, ss_X, ct_X, pk_X) → K`, validated against the official X-Wing
   draft-06 vectors (already green in the Android `CryptoTest`).
2. **Sealed-blob decap KATs** — `(recipient identity seed/keys, sealed 1513-B wire) → (plaintext, sender
   contactId)`, plus a live seal→open round-trip.
3. **Identity/keygen-from-seed vectors** — defined in FIPS 203 / RFC 7748 terms (not provider-specific), so
   both platforms import the same private key deterministically. Pin the exact ML-KEM/X25519 SPKI byte
   layouts and the bundle length.
4. **Derivation vectors** — `contactId`, device-key display string, `K_pair` (given ssX, mlkem_ss, both
   x25519 SPKIs), `K_auth`, `commit`, and `sender_tag` over a pinned `sealed_blob`.
5. **SAS vectors** — `(bundleA, bundleB) → 6-digit SAS`, including one pair where the bundle order and the
   x25519-trailing-key order disagree (exercises §9/§10.5 ordering) and one where the top u64 bit is set
   (exercises the unsigned reduction).
6. **Pairing transcript vectors** — full byte transcripts (incl. the 9-B frame headers and the round-0
   `R_TOKEN` frames per §10.1) for one happy path and one commit-mismatch tamper path, with both identities
   pinned; plus `KC(K_pair, role)` vectors, a **token-tie abort** case, and a **wrong-length `R_TOKEN`
   reject** case (both non-security aborts, §10.1).
7. **Negative wire vectors** — wrong length, id mismatch, ttl out of range, future skew,
   expired-in-flight — each with the required verdict (drop; never blacklist per §8) — plus
   **accept-side boundary vectors** exactly ON the valid edge of every §7 comparison (min/max TTL,
   max future skew, last-valid instant), so a strict-vs-non-strict off-by-one fails the gate.
8. **Post-decrypt verdict vectors** — wire-VALID blobs (a receiver admits/stores/relays them; the
   verdict binds the decrypting recipient only): **nonzero inner padding** (AEAD open succeeds, then
   the inner MUST be rejected and the message discarded — §3; the blob itself is not a §7 drop, since
   padding is invisible outside the AEAD), an **invalid-UTF-8 text** (decode with U+FFFD replacement,
   never drop — §3), and a **`sender_tag` mismatch under a known `K_pair`** (surface as Unproven;
   still store/relay — §5).

---

## 13. Versioning & forward-compat

There is no in-blob version byte (it would be a fingerprint unless every node flips atomically). Version is
carried by the `SVC` UUID and the domain-label strings: **a v2 MUST advertise a different `SVC` UUID** —
`0000b2b2-…` is permanently v1; a version bump that kept the UUID would be undetectable pre-connect. **A v2
that changes any sealed-blob byte or the combiner is a flag-day** — the population MUST NOT be mixed (a size
or format difference is a fingerprint).
Unknown service UUIDs / characteristics MUST be ignored silently (forward-compat posture).

**Domain labels (exact bytes, UTF-8, no terminator):** `polleneus-commit-v1`, `polleneus-senderauth-v0`,
`polleneus-pair-v0`, `polleneus-pair-commit-v1`, `polleneus-pair-sas-v0`, `polleneus-pair-kc-v1`, and the
X-Wing label `5c2e2f2f5e5c`. The mismatched `-v0`/`-v1` suffixes are compatibility-bearing and MUST be
reproduced exactly.

---

## 14. Honest limits carried into v1 (for the copy + the audit)

- **A persistent, device-fingerprinted author is not protected.** Sealed-sender (§1) keeps the author out
  of the bytes, but a multi-session adversary who fingerprints a device and intersects observations can pin
  a persistent author — and the content-addressed `id` (§2) is itself a linking tag across hops. Stated
  plainly per `docs/originator-anonymity-limit.md`; no surface may imply sender-unlinkability.
- **Forward secrecy is NOT provided.** The X25519 leg is ephemeral-static to the recipient's *long-term*
  key, so recipient-key compromise exposes past mail. FS is deferred (a future flag-day).
- **TTL is not authenticated** against a malicious relay (DSA-02, §5); it is bounded to `[1 min, 7 d]`.
- **TTL is local-clock**; skewed peers can disagree on expiry (a genuinely-expired blob may be re-requested
  until the holder sweeps it — the honest cost of local-clock TTL, §7/§8).
- **The `ephX25519_pub` and pairing keys are curve points**, not byte-uniform; a future Elligator2 pass on
  the X25519 leg is the planned uniformity fix (independent of this spec).
- **Running the app / advertising `SVC` or `PAIR_SVC` is a detectable membership signal** (unavoidable for
  any radio tool).

---

## 15. Open items to resolve before the freeze is final

- **OFFER selection determinism** (§11) — pin a rotating/deterministic selection.
- **Device-key display derivation** (§9.3) and **bundle/SPKI exact byte layouts** (§9.2) — lock via the
  fixtures (§12) rather than prose.
- **Q28 Android conformance** (§10.1) — Phase-B hardware implementation of the round-0 discovery.
- **Client reassembly bounds** (§11) — pre-completion `totalLen ≠ 1513` reject, stream-count bound, and
  disconnect cleanup in the reference client (tracked as a client issue).
- **OFFER sizing to the granted MTU** (§6) — the reference client sizes against the requested 517; resize
  on `onMtuChanged` (and handle prepared/long writes on `CHR_OFFER`, or document the floor).
- Poll cadence/backoff for `CHR_PAIR` reads (§10.2) — state a bound or declare unthrottled acceptable.
