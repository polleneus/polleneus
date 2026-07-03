package com.polleneus.client.mesh.crypto;

import com.google.gson.GsonBuilder;
import com.google.gson.JsonArray;
import com.google.gson.JsonObject;
import com.polleneus.client.mesh.store.IdentityStore;

import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

/**
 * Generator for the wire-protocol v1 conformance fixtures (spec §12), written to
 * {@code fixtures/wire-v1/} at the repo root. Run via {@link FixtureRegenerate}.
 *
 * Everything here calls the REAL reference implementation ({@link Crypto}, the same code the
 * Android client ships) — the generator never reimplements a construction. Identities are
 * generated from a deterministic labeled stream so regeneration is reproducible; the seal /
 * KEM-encapsulation vectors consume real randomness inside Crypto, so regenerating rewrites
 * those bytes — THE COMMITTED FIXTURES ARE THE CONTRACT, not the regeneration.
 *
 * Self-checks: the generator asserts every derived value against an independent recomputation
 * where one exists; a generation bug fails loudly rather than writing wrong fixtures.
 */
final class FixtureGen {

    // Pinned constants for the randomized-clock-free vectors.
    static final long CREATION_MS = 1_782_950_400_000L;  // fixed; calendar meaning irrelevant
    static final int  TTL_MS      = 172_800_000;         // 2 days — the design default
    static final long NOW_MS      = CREATION_MS + 60_000;

    // BC 1.79 seed-only ML-KEM PKCS#8: 22-byte DER prefix ‖ 64-byte FIPS 203 seed (d‖z).
    static final int MLKEM_PKCS8_LEN = 86, MLKEM_SEED_OFF = 22, MLKEM_SEED_LEN = 64;
    // BC X25519 PKCS#8 (v2, with public key): clamped 32-byte scalar at offset 16.
    static final int X25519_PKCS8_SCALAR_OFF = 16;

    // ============================================================ deterministic stream

    /** SHA-256(label ‖ be32(block)) counter stream — reproducible identity generation. */
    static final class DetRandom extends SecureRandom {
        private final byte[] label; private int block = 0;
        private byte[] buf = new byte[0]; private int pos = 0;
        DetRandom(String label) { this.label = label.getBytes(StandardCharsets.UTF_8); }
        @Override public void nextBytes(byte[] out) {
            for (int i = 0; i < out.length; i++) {
                if (pos == buf.length) { buf = block(block++); pos = 0; }
                out[i] = buf[pos++];
            }
        }
        private byte[] block(int i) {
            try {
                MessageDigest d = MessageDigest.getInstance("SHA-256");
                d.update(label);
                d.update(new byte[]{ (byte)(i>>>24), (byte)(i>>>16), (byte)(i>>>8), (byte)i });
                return d.digest();
            } catch (Exception e) { throw new RuntimeException(e); }
        }
    }

    /** Replays a fixed byte sequence, then throws — proves keygen consumed exactly these bytes. */
    static final class ReplayRandom extends SecureRandom {
        private final byte[] data; private int pos = 0;
        ReplayRandom(byte[] data) { this.data = data; }
        @Override public void nextBytes(byte[] out) {
            if (pos + out.length > data.length) throw new IllegalStateException("replay exhausted");
            System.arraycopy(data, pos, out, 0, out.length); pos += out.length;
        }
    }

    static Crypto.Identity detIdentity(String label) throws Exception {
        return Crypto.identity(new DetRandom(label));
    }

    // ============================================================ helpers

    static String hex(byte[] b) {
        StringBuilder sb = new StringBuilder(b.length * 2);
        for (byte x : b) sb.append(String.format("%02x", x));
        return sb.toString();
    }

    static byte[] unhex(String s) {
        byte[] out = new byte[s.length() / 2];
        for (int i = 0; i < out.length; i++)
            out[i] = (byte) Integer.parseInt(s.substring(i * 2, i * 2 + 2), 16);
        return out;
    }

    static byte[] sha256(byte[] b) throws Exception { return MessageDigest.getInstance("SHA-256").digest(b); }

    static void check(boolean ok, String what) { if (!ok) throw new IllegalStateException("self-check failed: " + what); }

    static Path fixturesDir() {
        Path p = Paths.get(System.getProperty("user.dir")).toAbsolutePath();
        while (p != null && !Files.isDirectory(p.resolve(".git"))) p = p.getParent();
        check(p != null, "repo root (.git) not found above " + System.getProperty("user.dir"));
        return p.resolve("fixtures").resolve("wire-v1");
    }

    static void writeJson(Path dir, String name, JsonObject o) throws Exception {
        Files.createDirectories(dir);
        String s = new GsonBuilder().setPrettyPrinting().disableHtmlEscaping().create().toJson(o) + "\n";
        Files.write(dir.resolve(name), s.getBytes(StandardCharsets.UTF_8));
    }

    /** §10.2 ceremony frame: [round u8][totalLen u32 BE][offset u32 BE] ‖ chunk (chunk ≤ 180). */
    static List<byte[]> frames(int round, byte[] msg) {
        List<byte[]> out = new ArrayList<>();
        int off = 0;
        do {
            int n = Math.min(180, msg.length - off);
            byte[] f = new byte[9 + n];
            f[0] = (byte) round;
            int t = msg.length;
            f[1]=(byte)(t>>>24); f[2]=(byte)(t>>>16); f[3]=(byte)(t>>>8); f[4]=(byte)t;
            f[5]=(byte)(off>>>24); f[6]=(byte)(off>>>16); f[7]=(byte)(off>>>8); f[8]=(byte)off;
            System.arraycopy(msg, off, f, 9, n);
            out.add(f);
            off += n;
        } while (off < msg.length);
        return out;
    }

    static void addFrames(JsonArray arr, String dir, int round, byte[] msg) {
        int off = 0;
        for (byte[] f : frames(round, msg)) {
            JsonObject o = new JsonObject();
            o.addProperty("dir", dir);
            o.addProperty("round", round);
            o.addProperty("total_len", msg.length);
            o.addProperty("offset", off);
            o.addProperty("frame_hex", hex(f));
            arr.add(o);
            off += f.length - 9;
        }
    }

    // ============================================================ identity JSON

    static JsonObject identityJson(String name, Crypto.Identity id) throws Exception {
        byte[] mlkemP8 = id.mlkem.getPrivate().getEncoded();
        byte[] xP8     = id.x25519.getPrivate().getEncoded();
        check(mlkemP8.length == MLKEM_PKCS8_LEN, "BC ML-KEM PKCS#8 is seed-only 86B (got " + mlkemP8.length + ")");
        byte[] seed   = Arrays.copyOfRange(mlkemP8, MLKEM_SEED_OFF, MLKEM_SEED_OFF + MLKEM_SEED_LEN);
        byte[] scalar = Arrays.copyOfRange(xP8, X25519_PKCS8_SCALAR_OFF, X25519_PKCS8_SCALAR_OFF + 32);

        // HONESTY NOTE: replaying (d‖z‖clamped scalar) through the same BC keygen proves BC
        // consumed exactly these bytes and regenerates deterministically. It does NOT prove BC's
        // (d,z)->key map equals FIPS 203 KeyGen_internal — the first genuinely cross-implementation
        // proof of that is the iOS seed import reproducing mlkem_pub_spki (see README: run that
        // check FIRST at I3). Apple documents seedRepresentation as the FIPS 203 Alg-16 (d‖z).
        byte[] stream = new byte[96];
        System.arraycopy(seed, 0, stream, 0, 64);
        System.arraycopy(scalar, 0, stream, 64, 32);   // clamping is idempotent (RFC 7748)
        Crypto.Identity replayFull = Crypto.identity(new ReplayRandom(stream));
        check(Arrays.equals(replayFull.mlkemPubEnc(), id.mlkemPubEnc()),
                "ML-KEM keygen replay reproduces the public key (" + name + ")");
        check(Arrays.equals(replayFull.x25519PubEnc(), id.x25519PubEnc()),
                "X25519 keygen from clamped scalar reproduces the public key (" + name + ")");

        byte[] cid = Crypto.contactId(id);
        byte[] bundle = Crypto.bundle(id);
        JsonObject o = new JsonObject();
        o.addProperty("name", name);
        o.addProperty("mlkem_seed_hex", hex(seed));                       // FIPS 203 d(32)‖z(32)
        o.addProperty("mlkem_priv_pkcs8_hex", hex(mlkemP8));
        o.addProperty("mlkem_pub_spki_hex", hex(id.mlkemPubEnc()));
        o.addProperty("x25519_scalar_clamped_hex", hex(scalar));          // RFC 7748 clamped
        o.addProperty("x25519_priv_pkcs8_hex", hex(xP8));
        o.addProperty("x25519_pub_spki_hex", hex(id.x25519PubEnc()));
        o.addProperty("x25519_pub_raw_hex", hex(Crypto.x25519Raw(id.x25519PubEnc())));
        o.addProperty("contact_id_hex", hex(cid));
        o.addProperty("token_hex", hex(Arrays.copyOf(cid, 8)));
        o.addProperty("key_chunk", IdentityStore.Companion.keyChunk(cid));
        o.addProperty("bundle_len", bundle.length);
        o.addProperty("bundle_sha256_hex", hex(sha256(bundle)));
        return o;
    }

    // ============================================================ main generation

    static void generateAll() throws Exception {
        Crypto.init();
        Path dir = fixturesDir();

        Crypto.Identity alice = detIdentity("polleneus-fixture-alice");
        Crypto.Identity bob   = detIdentity("polleneus-fixture-bob");
        Crypto.Identity mallory = detIdentity("polleneus-fixture-mallory");

        // ---- identities.json ----
        {
            JsonObject root = meta("Pinned test identities + exact key encodings (spec §9, §12.3). "
                    + "mlkem_seed_hex is the FIPS 203 (d‖z) — CryptoKit imports it via "
                    + "MLKEM768.PrivateKey(seedRepresentation:). x25519_scalar_clamped_hex is the RFC 7748 "
                    + "clamped scalar (clamping is idempotent; raw import reproduces the same public key).");
            byte[] mlkemP8 = alice.mlkem.getPrivate().getEncoded();
            root.addProperty("mlkem_pkcs8_prefix_hex", hex(Arrays.copyOf(mlkemP8, MLKEM_SEED_OFF)));
            root.addProperty("mlkem_spki_len", alice.mlkemPubEnc().length);
            root.addProperty("mlkem_spki_prefix_hex", hex(Arrays.copyOf(alice.mlkemPubEnc(),
                    alice.mlkemPubEnc().length - 1184)));
            root.addProperty("x25519_spki_prefix_hex",
                    hex(Arrays.copyOf(alice.x25519PubEnc(), Crypto.X25519_PUB_LEN - 32)));  // derived, not hardcoded
            root.addProperty("mlkem_priv_pkcs8_note", "BC 1.79-internal storage form — bare nested "
                    + "OCTET STRING, NOT the RFC 9935 [0]-tagged seed CHOICE (bc-java #1969); asserted "
                    + "on Android only. DO NOT PARSE cross-platform: mlkem_seed_hex is the sole "
                    + "cross-platform private-key format.");
            root.addProperty("bundle_len", Crypto.bundle(alice).length);
            root.addProperty("bundle_layout", "mlkem_pub_spki ‖ x25519_pub_spki (x25519 = trailing 44 B)");
            root.addProperty("contact_id_rule", "SHA-256(x25519_pub_spki ‖ mlkem_pub_spki) — x25519 FIRST");
            JsonArray ids = new JsonArray();
            ids.add(identityJson("alice", alice));
            ids.add(identityJson("bob", bob));
            ids.add(identityJson("mallory", mallory));
            root.add("identities", ids);
            writeJson(dir, "identities.json", root);
        }

        // ---- xwing-combiner.json (official draft-06 KATs, the same rows CryptoTest pins) ----
        {
            JsonObject root = meta("Official X-Wing combiner KATs (draft-connolly-cfrg-xwing-kem-06 "
                    + "Appendix C / dconnolly test-vectors.json). K = SHA3-256(ss_M‖ss_X‖ct_X‖pk_X‖'\\.//^\\').");
            String[][] kats = {
                { "7631eaf24bcc7ba2d1656d8f53778f8caa5f1ce33180e8ab405b9247eab76dfc",
                  "1e53cb26910141b4a09b0664deb8ec55376bcdbdfe2bfc8277883939a76d6131",
                  "e56f17576740ce2a32fc5145030145cfb97e63e0e41d354274a079d3e6fb2e15",
                  "859edb06eff389b27dce59844570216223593d4ba32d9abac8cd049040ef6534",
                  "d2df0522128f09dd8e2c92b1e905c793d8f57a54c3da25861f10bf4ca613e384" },
                { "9177e31fee338e5fd415e210c1be872eca3d1e903feae6af84219d380fb8c5cf",
                  "20186d4893a532728e4b680920defab6f98fb8e2281cd66c70c3162b149d8258",
                  "c91bdf6e0e03200693c9651e469aee6f91c98bea4127ae66312f4ae3ea155b67",
                  "9f7ed34bcbb48fd4c562a576549f85b528c953926d96ea8a160b8843f1c89c62",
                  "f2e86241c64d60f6649fbc6c5b7d17180b780a3f34355e64a85749949c45f150" },
                { "b0fed41fbda2f75581406ce86c3ab89cc403fe081165001a5aff5d175a46d626",
                  "9abf1e2692957defb8b66c0aae9fc4e28bba311c05a75a271d6ce209b5ed265f",
                  "fa64de6b6e1c3c8e03db5971a445992227c825590688d203523f527161137334",
                  "d31ae3cbc1c013747dfee80fb35b5299f555dcc2b787ea4f6f16ffdf66952461",
                  "953f7f4e8c5b5049bdc771d1dffada0dd961477d1a2ae0988baa7ea6898d893f" },
            };
            JsonArray arr = new JsonArray();
            for (String[] v : kats) {
                check(Arrays.equals(unhex(v[4]), Crypto.combine(unhex(v[0]), unhex(v[1]), unhex(v[2]), unhex(v[3]))),
                        "reference combine() reproduces the official KAT");
                JsonObject o = new JsonObject();
                o.addProperty("ss_m_hex", v[0]); o.addProperty("ss_x_hex", v[1]);
                o.addProperty("ct_x_hex", v[2]); o.addProperty("pk_x_hex", v[3]);
                o.addProperty("shared_secret_hex", v[4]);
                arr.add(o);
            }
            root.add("vectors", arr);
            writeJson(dir, "xwing-combiner.json", root);
        }

        // ---- pairing roles + K_pair material (alice ⇄ bob) ----
        byte[] tokenA = Arrays.copyOf(Crypto.contactId(alice), 8);
        byte[] tokenB = Arrays.copyOf(Crypto.contactId(bob), 8);
        boolean aliceIsI = Crypto.compareUnsigned(tokenA, tokenB) <= 0;
        Crypto.Identity I = aliceIsI ? alice : bob;
        Crypto.Identity R = aliceIsI ? bob : alice;

        // R encapsulates to I's ML-KEM identity key (real randomized reference path; ct is pinned).
        Crypto.KemResult kem = Crypto.kemEncapsulateTo(I.mlkemPubEnc());
        check(Arrays.equals(Crypto.kemDecapsulate(I, kem.ct), kem.ss), "I decapsulates R's ct to the same ss");
        byte[] kPair = Crypto.deriveKpairPq(I, R.x25519PubEnc(), kem.ss);
        check(Arrays.equals(kPair, Crypto.deriveKpairPq(R, I.x25519PubEnc(), kem.ss)), "K_pair role symmetry");
        byte[] kAuth = Crypto.kAuth(kPair);
        byte[] ssX = Crypto.ecdh(I.x25519Priv(),
                java.security.KeyFactory.getInstance("X25519", "BC")
                        .generatePublic(new java.security.spec.X509EncodedKeySpec(R.x25519PubEnc())));
        String sas = Crypto.sasOverBundles(Crypto.bundle(alice), Crypto.bundle(bob));

        // ---- derivations.json ----
        {
            JsonObject root = meta("Derivation vectors (spec §12.4): K_pair/K_auth from pinned "
                    + "(ss_x25519, mlkem_ss), pairing commits, KCs, SAS. Identities: identities.json. "
                    + "KEM is decap-direction: decapsulate(kem_ct) with the initiator's pinned key MUST "
                    + "yield mlkem_ss (CryptoKit exposes no derandomized encapsulation).");
            root.addProperty("initiator", aliceIsI ? "alice" : "bob");
            root.addProperty("responder", aliceIsI ? "bob" : "alice");
            root.addProperty("role_rule", "iAmInitiator = compareUnsigned(myToken, peerToken) <= 0");
            root.addProperty("kem_ct_hex", hex(kem.ct));
            root.addProperty("mlkem_ss_hex", hex(kem.ss));
            root.addProperty("ss_x25519_hex", hex(ssX));
            root.addProperty("k_pair_hex", hex(kPair));
            root.addProperty("k_auth_hex", hex(kAuth));
            root.addProperty("commit_alice_hex", hex(Crypto.commit(Crypto.bundle(alice))));
            root.addProperty("commit_bob_hex", hex(Crypto.commit(Crypto.bundle(bob))));
            root.addProperty("kc_i_hex", hex(Crypto.kc(kPair, "I")));
            root.addProperty("kc_r_hex", hex(Crypto.kc(kPair, "R")));
            root.addProperty("sas", sas);
            writeJson(dir, "derivations.json", root);
        }

        // ---- sas.json (§12.5: incl. order-disagreement + top-bit-set) ----
        {
            JsonObject root = meta("SAS vectors (spec §12.5): (bundleA, bundleB) -> 6-digit SAS. "
                    + "Includes one pair where whole-bundle order and trailing-x25519 order disagree "
                    + "(exercises §9/§10.5 ordering) and one where the top u64 bit of the digest is set "
                    + "(exercises the UNSIGNED mod-10^6 reduction).");
            JsonArray arr = new JsonArray();
            arr.add(sasVector("alice-bob", Crypto.bundle(alice), Crypto.bundle(bob), null));

            // search deterministically for the two special cases
            byte[] orderA = null, orderB = null, topA = null, topB = null;
            for (int i = 0; i < 4096 && (orderA == null || topA == null); i++) {
                Crypto.Identity x = detIdentity("polleneus-fixture-aux-" + i);
                byte[] bx = Crypto.bundle(x), ba = Crypto.bundle(alice);
                if (orderA == null) {
                    int wholeCmp = Crypto.compareUnsigned(ba, bx);
                    int xCmp = Crypto.compareUnsigned(Crypto.splitBundle(ba)[1], Crypto.splitBundle(bx)[1]);
                    if ((wholeCmp <= 0) != (xCmp <= 0)) { orderA = ba; orderB = bx; }
                }
                if (topA == null) {
                    byte[] lo, hi, ba2 = Crypto.bundle(alice), bx2 = Crypto.bundle(x);
                    if (Crypto.compareUnsigned(Crypto.splitBundle(ba2)[1], Crypto.splitBundle(bx2)[1]) <= 0) { lo = ba2; hi = bx2; }
                    else { lo = bx2; hi = ba2; }
                    MessageDigest d = MessageDigest.getInstance("SHA-256");
                    d.update("polleneus-pair-sas-v0".getBytes(StandardCharsets.UTF_8));
                    d.update(lo); d.update(hi);
                    if ((d.digest()[0] & 0x80) != 0) { topA = ba2; topB = bx2; }
                }
            }
            check(orderA != null, "found an order-disagreement pair");
            check(topA != null, "found a top-bit-set pair");
            arr.add(sasVector("order-disagreement", orderA, orderB,
                    "whole-bundle lexicographic order and trailing-x25519 order DISAGREE for this pair — "
                    + "an implementation ordering by the whole bundle gets a different SAS"));
            arr.add(sasVector("unsigned-top-bit", topA, topB,
                    "SHA-256 digest top bit is 1 — a signed 64-bit reduction gets a different SAS"));
            root.add("vectors", arr);
            writeJson(dir, "sas.json", root);
        }

        // ---- sealed-blob.json (§12.2 decap KAT + §12.4 sender_tag over a pinned sealed_blob) ----
        byte[] wire;
        {
            String text = "Extra batteries and a radio at Mia's. æøå–π";
            byte[] textBytes = text.getBytes(StandardCharsets.UTF_8);
            byte[] inner = Crypto.padInner(Crypto.contactId(alice), textBytes);
            byte[] sealed = Crypto.seal(bob.mlkemPubEnc(), bob.x25519PubEnc(), inner);
            byte[] tag = Crypto.senderTag(kAuth, sealed);
            wire = Crypto.withTtlHeader(CREATION_MS, TTL_MS, Crypto.concat(sealed, tag));
            check(wire.length == Crypto.WIRE_LEN && Crypto.WIRE_LEN == 1513, "wire is exactly 1513 B");
            byte[] opened = Crypto.open(bob, sealed);
            check(Arrays.equals(opened, inner), "recipient opens to the pinned inner");
            check(Crypto.open(mallory, sealed) == null, "non-recipient gets null");

            JsonObject root = meta("Sealed-blob decap KAT (spec §12.2): open the pinned 1513-B wire with "
                    + "bob's pinned identity -> the pinned inner (sender contactId + text). sender_tag is "
                    + "HMAC(K_auth, SHA-256(sealed_blob)‖label) over the 1469-B sealed_blob = wire[12..1480].");
            root.addProperty("sender", "alice");
            root.addProperty("recipient", "bob");
            root.addProperty("text", text);
            root.addProperty("text_utf8_hex", hex(textBytes));
            root.addProperty("creation_ms", CREATION_MS);
            root.addProperty("ttl_ms", TTL_MS);
            root.addProperty("inner_hex", hex(inner));
            root.addProperty("sealed_blob_hex", hex(sealed));
            root.addProperty("sender_tag_hex", hex(tag));
            root.addProperty("wire_hex", hex(wire));
            root.addProperty("id_hex", hex(sha256(wire)));
            root.addProperty("k_pair_hex", hex(kPair));
            root.addProperty("k_auth_hex", hex(kAuth));
            root.addProperty("validate_now_ms", NOW_MS);
            writeJson(dir, "sealed-blob.json", root);
        }

        // ---- negative-wire.json (§12.7 — every verdict: drop + NEVER blacklist) ----
        {
            JsonObject root = meta("Negative wire vectors (spec §12.7). For each: validation at now_ms "
                    + "MUST drop the blob, and MUST NOT write the expired-set (§8 — drop-and-FORGET).");
            JsonArray arr = new JsonArray();
            arr.add(negVector("wrong-length-short", Arrays.copyOf(wire, 1512), null, NOW_MS,
                    "length != 1513 (claimed id is correct for these bytes; ONLY the length check fails)"));
            arr.add(negVector("wrong-length-long", Crypto.concat(wire, new byte[]{0}), null, NOW_MS,
                    "length != 1513"));
            byte[] badId = sha256(wire); badId[31] ^= 1;
            arr.add(negVector("id-mismatch", wire, badId, NOW_MS,
                    "claimed id != SHA-256(wire)"));
            arr.add(negVector("ttl-under-min", rebuildTtl(wire, CREATION_MS, 59_999), null, NOW_MS,
                    "ttl_ms < 60_000"));
            arr.add(negVector("ttl-over-max", rebuildTtl(wire, CREATION_MS, 604_800_001L), null, NOW_MS,
                    "ttl_ms > 604_800_000"));
            arr.add(negVector("future-skew", rebuildTtl(wire, NOW_MS + 300_001, TTL_MS), null, NOW_MS,
                    "creation_ms > now + 300_000"));
            arr.add(negVector("expired-in-flight", wire, null, CREATION_MS + TTL_MS,
                    "now >= creation_ms + ttl_ms (expiry instant counts as expired)"));
            root.add("vectors", arr);

            // Accept-side boundary vectors: exactly ON the valid side of every §7 comparison, so a
            // strict-vs-non-strict off-by-one on either platform fails the gate instead of shipping.
            JsonArray acc = new JsonArray();
            acc.add(accVector("ttl-min-valid", rebuildTtl(wire, CREATION_MS, 60_000),
                    CREATION_MS + 1_000, "ttl_ms == 60_000 is the smallest valid TTL"));
            acc.add(accVector("ttl-max-valid", rebuildTtl(wire, CREATION_MS, 604_800_000L),
                    NOW_MS, "ttl_ms == 604_800_000 is the largest valid TTL"));
            acc.add(accVector("skew-max-valid", rebuildTtl(wire, NOW_MS + 300_000, TTL_MS),
                    NOW_MS, "creation_ms == now + 300_000 is the largest valid future skew"));
            acc.add(accVector("last-valid-instant", wire, CREATION_MS + TTL_MS - 1,
                    "now == expiry - 1 is the last instant the blob is alive"));
            root.add("accept_vectors", acc);
            writeJson(dir, "negative-wire.json", root);
        }

        // ---- post-decrypt.json (§12.8 + the §12.7 nonzero-padding item, stated two-stage) ----
        {
            JsonObject root = meta("Post-decrypt verdict vectors (spec §12.8, plus §12.7's nonzero-padding "
                    + "item stated precisely as two-stage). All three wires are WIRE-VALID: a receiver "
                    + "MUST admit/store/relay them; the verdict applies to the decrypting recipient only.");
            JsonArray arr = new JsonArray();

            // nonzero padding: hand-build a dirty inner, seal it for real.
            byte[] dirty = Crypto.padInner(Crypto.contactId(alice), "hi".getBytes(StandardCharsets.UTF_8));
            dirty[Crypto.INNER_LEN - 1] = 0x7f;
            byte[] sealedDirty = Crypto.seal(bob.mlkemPubEnc(), bob.x25519PubEnc(), dirty);
            byte[] wireDirty = Crypto.withTtlHeader(CREATION_MS, TTL_MS,
                    Crypto.concat(sealedDirty, Crypto.senderTag(kAuth, sealedDirty)));
            check(Crypto.unpadInner(Crypto.open(bob, sealedDirty)) == null, "dirty padding rejects on unpad");
            arr.add(pdVector("nonzero-padding", wireDirty, dirty, NOW_MS, "reject-inner",
                    "wire: accept/store/relay; recipient: AEAD open MUST succeed (inner_hex), then the "
                    + "non-all-zero padding MUST reject the inner and discard the message (spec §3); "
                    + "never blacklist"));

            // invalid UTF-8: 0xC3 0x28 is an invalid 2-byte sequence.
            byte[] badUtf8 = new byte[]{ (byte)0xc3, 0x28, 'o', 'k' };
            byte[] innerBad = Crypto.padInner(Crypto.contactId(alice), badUtf8);
            byte[] sealedBad = Crypto.seal(bob.mlkemPubEnc(), bob.x25519PubEnc(), innerBad);
            byte[] wireBad = Crypto.withTtlHeader(CREATION_MS, TTL_MS,
                    Crypto.concat(sealedBad, Crypto.senderTag(kAuth, sealedBad)));
            String display = new String(badUtf8, StandardCharsets.UTF_8);
            check(display.equals("�(ok"), "replacement decode is U+FFFD then '(ok'");
            JsonObject utf8 = pdVector("invalid-utf8-text", wireBad, innerBad, NOW_MS, "display-replaced",
                    "wire: accept/store/relay; recipient MUST decode with U+FFFD replacement and MUST NOT "
                    + "discard the message (spec §3). expected_display_utf8_hex is the contract; the "
                    + "string field is documentation.");
            utf8.addProperty("text_utf8_hex", hex(badUtf8));
            utf8.addProperty("expected_display", display);
            utf8.addProperty("expected_display_utf8_hex", hex(display.getBytes(StandardCharsets.UTF_8)));
            arr.add(utf8);

            // sender_tag mismatch under a KNOWN K_pair.
            byte[] innerOk = Crypto.padInner(Crypto.contactId(alice), "tag test".getBytes(StandardCharsets.UTF_8));
            byte[] sealedOk = Crypto.seal(bob.mlkemPubEnc(), bob.x25519PubEnc(), innerOk);
            byte[] tagBad = Crypto.senderTag(kAuth, sealedOk); tagBad[0] ^= 1;
            byte[] wireTagBad = Crypto.withTtlHeader(CREATION_MS, TTL_MS, Crypto.concat(sealedOk, tagBad));
            check(!Crypto.verifySenderTag(kAuth, sealedOk, tagBad), "corrupted tag fails verification");
            JsonObject tm = pdVector("sender-tag-mismatch", wireTagBad, innerOk, NOW_MS, "unproven",
                    "wire: accept/store/relay; recipient decrypts (inner_hex), looks up the single K_pair "
                    + "for the claimed sender, tag FAILS -> surface as Unproven, still store/relay — "
                    + "MUST NOT drop (spec §5)");
            tm.addProperty("k_auth_hex", hex(kAuth));
            arr.add(tm);

            root.add("vectors", arr);
            writeJson(dir, "post-decrypt.json", root);
        }

        // ---- pairing-transcript.json (§12.6) ----
        {
            JsonObject root = meta("Pairing ceremony transcripts (spec §10, §12.6): full frame bytes "
                    + "(9-B header ‖ chunk, chunk <= 180) incl. the §10.1 round-0 R_TOKEN frames. "
                    + "Happy path + commit-mismatch tamper path + round-0 verdict cases. "
                    + "I = lower token, drives as central. K_pair/KC/SAS values: derivations.json.");
            root.addProperty("initiator", aliceIsI ? "alice" : "bob");
            root.addProperty("responder", aliceIsI ? "bob" : "alice");
            root.addProperty("rounds", "R_TOKEN=0, R_COMMIT=1, R_REVEAL=2, R_CT=3, R_KC=4");

            byte[] tokenI = aliceIsI ? tokenA : tokenB;
            byte[] tokenR = aliceIsI ? tokenB : tokenA;

            JsonArray happy = new JsonArray();
            addFrames(happy, "I->R", 0, tokenI);
            addFrames(happy, "R->I", 0, tokenR);
            addFrames(happy, "I->R", 1, Crypto.commit(Crypto.bundle(I)));
            addFrames(happy, "R->I", 1, Crypto.commit(Crypto.bundle(R)));
            addFrames(happy, "I->R", 2, Crypto.bundle(I));
            addFrames(happy, "R->I", 2, Crypto.bundle(R));
            addFrames(happy, "R->I", 3, kem.ct);
            addFrames(happy, "I->R", 4, Crypto.kc(kPair, "I"));
            addFrames(happy, "R->I", 4, Crypto.kc(kPair, "R"));
            JsonObject happyO = new JsonObject();
            happyO.addProperty("case", "happy-path");
            happyO.addProperty("verdict", "paired-pending-sas");
            happyO.addProperty("sas", sas);
            happyO.add("frames", happy);
            root.add("happy_path", happyO);

            // tamper: R commits to its real bundle but REVEALS mallory's.
            JsonArray tamper = new JsonArray();
            addFrames(tamper, "I->R", 0, tokenI);
            addFrames(tamper, "R->I", 0, tokenR);
            addFrames(tamper, "I->R", 1, Crypto.commit(Crypto.bundle(I)));
            addFrames(tamper, "R->I", 1, Crypto.commit(Crypto.bundle(R)));
            addFrames(tamper, "I->R", 2, Crypto.bundle(I));
            addFrames(tamper, "R->I", 2, Crypto.bundle(mallory));
            check(!Crypto.verifyCommit(Crypto.bundle(mallory), Crypto.commit(Crypto.bundle(R))),
                    "substituted bundle fails the commitment");
            JsonObject tamperO = new JsonObject();
            tamperO.addProperty("case", "commit-mismatch");
            tamperO.addProperty("verdict", "security-abort");
            tamperO.addProperty("note", "R revealed a bundle not matching COMMIT_R; I MUST abort as a "
                    + "SECURITY failure before trusting the bundle (persist nothing)");
            tamperO.add("frames", tamper);
            root.add("tamper_path", tamperO);

            // §10.1 round-0 verdict cases (non-security aborts; fixture-level, v1 target).
            JsonArray r0 = new JsonArray();
            JsonObject tie = new JsonObject();
            tie.addProperty("case", "token-tie");
            tie.addProperty("token_i_hex", hex(tokenI));
            tie.addProperty("token_r_hex", hex(tokenI)); // echoed/equal
            tie.addProperty("verdict", "abort-non-security");
            tie.addProperty("note", "equal tokens (collision or echo): no higher-token side exists; both "
                    + "sides MUST abort (retry permitted); MUST NOT proceed dual-initiator (spec §10.1)");
            r0.add(tie);
            JsonObject badLen = new JsonObject();
            badLen.addProperty("case", "token-wrong-length");
            byte[] fourByteToken = frames(0, Arrays.copyOf(tokenI, 4)).get(0);
            badLen.addProperty("frame_hex", hex(fourByteToken));
            badLen.addProperty("verdict", "abort-non-security");
            badLen.addProperty("note", "R_TOKEN totalLen != 8 MUST be rejected (spec §10.1)");
            r0.add(badLen);
            root.add("round0_cases", r0);

            writeJson(dir, "pairing-transcript.json", root);
        }
    }

    static JsonObject meta(String note) {
        JsonObject o = new JsonObject();
        o.addProperty("spec", "wire-protocol-v1 (docs/superpowers/specs/2026-07-03-wire-protocol-v1.md)");
        o.addProperty("generator", "client FixtureGen (Android reference, BC 1.79) — regen: "
                + "./gradlew :app:testDebugUnitTest --tests \"*FixtureRegenerate\" -Dpolleneus.regenFixtures=1");
        o.addProperty("note", note);
        return o;
    }

    static JsonObject sasVector(String name, byte[] a, byte[] b, String note) {
        String s = Crypto.sasOverBundles(a, b);
        check(s.equals(Crypto.sasOverBundles(b, a)), "SAS symmetric for " + name);
        JsonObject o = new JsonObject();
        o.addProperty("name", name);
        o.addProperty("bundle_a_hex", hex(a));
        o.addProperty("bundle_b_hex", hex(b));
        o.addProperty("sas", s);
        if (note != null) o.addProperty("note", note);
        return o;
    }

    static JsonObject negVector(String name, byte[] w, byte[] claimedId, long nowMs, String why) throws Exception {
        JsonObject o = new JsonObject();
        o.addProperty("name", name);
        o.addProperty("wire_hex", hex(w));
        o.addProperty("claimed_id_hex", hex(claimedId != null ? claimedId : sha256(w)));
        o.addProperty("now_ms", nowMs);
        o.addProperty("verdict", "drop");
        o.addProperty("never_blacklist", true);
        o.addProperty("why", why);
        return o;
    }

    static JsonObject accVector(String name, byte[] w, long nowMs, String why) throws Exception {
        check(com.polleneus.client.mesh.transport.MeshStoreKt.validateWire(sha256(w), w, nowMs) != null,
                "boundary accept vector really is accepted: " + name);
        JsonObject o = new JsonObject();
        o.addProperty("name", name);
        o.addProperty("wire_hex", hex(w));
        o.addProperty("claimed_id_hex", hex(sha256(w)));
        o.addProperty("now_ms", nowMs);
        o.addProperty("verdict", "accept");
        o.addProperty("why", why);
        return o;
    }

    /** Post-decrypt vector: machine-readable verdict enum + prose note; inner_hex pins the plaintext
     *  so "recipient rejected the inner" is distinguishable from "recipient failed to decrypt". */
    static JsonObject pdVector(String name, byte[] w, byte[] inner, long nowMs, String verdictCode,
                               String note) throws Exception {
        JsonObject o = new JsonObject();
        o.addProperty("name", name);
        o.addProperty("wire_hex", hex(w));
        o.addProperty("id_hex", hex(sha256(w)));
        o.addProperty("inner_hex", hex(inner));
        o.addProperty("now_ms", nowMs);
        o.addProperty("recipient", "bob");
        o.addProperty("claimed_sender", "alice");
        o.addProperty("verdict", verdictCode);   // reject-inner | display-replaced | unproven
        o.addProperty("note", note);
        return o;
    }

    /** Rebuild a wire blob with a different TTL header (body unchanged); id changes accordingly. */
    static byte[] rebuildTtl(byte[] w, long creationMs, long ttlMsUnsigned) {
        byte[] body = Arrays.copyOfRange(w, Crypto.TTL_HDR_LEN, w.length);
        return Crypto.withTtlHeader(creationMs, (int) ttlMsUnsigned, body);
    }

    private FixtureGen() {}
}
