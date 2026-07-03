package com.polleneus.client.mesh.crypto;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;

import com.google.gson.JsonArray;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import com.polleneus.client.mesh.store.IdentityStore;
import com.polleneus.client.mesh.transport.MeshStoreKt;

import org.junit.BeforeClass;
import org.junit.Test;

import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.KeyFactory;
import java.security.KeyPair;
import java.security.spec.PKCS8EncodedKeySpec;
import java.security.spec.X509EncodedKeySpec;
import java.util.Arrays;
import java.util.HashMap;
import java.util.Map;

/**
 * THE WIRE-v1 CONFORMANCE GATE (spec §12): asserts the committed fixtures under
 * {@code fixtures/wire-v1/} against this client — the Android reference. Runs in CI on every
 * push via {@code testDebugUnitTest}; the iOS client runs the same fixtures in its CI. A
 * failure on either side blocks merge — that is the cross-platform interop contract.
 *
 * If this test fails after an intentional wire change: that change is a FLAG-DAY (spec §13).
 * Regenerate via {@link FixtureRegenerate}, bump the spec, and treat the fixture diff as code.
 */
public class WireFixturesConformanceTest {

    static Path dir;
    static Map<String, Crypto.Identity> ids = new HashMap<>();
    static JsonObject identitiesJson, derivations;

    static byte[] hx(JsonObject o, String field) { return FixtureGen.unhex(o.get(field).getAsString()); }

    static JsonObject load(String name) throws Exception {
        Path f = dir.resolve(name);
        assertTrue("missing fixture " + f + " — run FixtureRegenerate (see fixtures/wire-v1/README.md)",
                Files.isRegularFile(f));
        return JsonParser.parseString(new String(Files.readAllBytes(f), StandardCharsets.UTF_8))
                .getAsJsonObject();
    }

    @BeforeClass
    public static void setup() throws Exception {
        // The gate must never green-validate fixtures regenerated in the SAME run: refuse to run
        // alongside FixtureRegenerate. Regenerate with the --tests filter, then rerun the gate clean.
        assertFalse("-Dpolleneus.regenFixtures is set: the conformance gate refuses to run in a regen "
                        + "invocation. Rerun testDebugUnitTest without the flag to validate the fixtures.",
                "1".equals(System.getProperty("polleneus.regenFixtures")));
        Crypto.init();
        dir = FixtureGen.fixturesDir();
        identitiesJson = load("identities.json");
        derivations = load("derivations.json");
        for (JsonElement e : identitiesJson.getAsJsonArray("identities")) {
            JsonObject o = e.getAsJsonObject();
            KeyFactory mf = KeyFactory.getInstance("ML-KEM", "BC");
            KeyPair mlkem = new KeyPair(
                    mf.generatePublic(new X509EncodedKeySpec(hx(o, "mlkem_pub_spki_hex"))),
                    mf.generatePrivate(new PKCS8EncodedKeySpec(hx(o, "mlkem_priv_pkcs8_hex"))));
            KeyFactory xf = KeyFactory.getInstance("X25519", "BC");
            KeyPair x = new KeyPair(
                    xf.generatePublic(new X509EncodedKeySpec(hx(o, "x25519_pub_spki_hex"))),
                    xf.generatePrivate(new PKCS8EncodedKeySpec(hx(o, "x25519_priv_pkcs8_hex"))));
            ids.put(o.get("name").getAsString(), new Crypto.Identity(mlkem, x));
        }
    }

    // ============================================================ §12.3 identities / key encodings

    @Test
    public void identities_contactId_token_keyChunk_bundle() throws Exception {
        for (JsonElement e : identitiesJson.getAsJsonArray("identities")) {
            JsonObject o = e.getAsJsonObject();
            Crypto.Identity id = ids.get(o.get("name").getAsString());
            byte[] cid = Crypto.contactId(id);
            assertArrayEquals("contactId (x25519 FIRST — the §9.1 ordering trap)", hx(o, "contact_id_hex"), cid);
            assertArrayEquals("token = contactId[0..7]", hx(o, "token_hex"), Arrays.copyOf(cid, 8));
            assertEquals("device-key display string (§9.3)",
                    o.get("key_chunk").getAsString(), IdentityStore.Companion.keyChunk(cid));
            byte[] bundle = Crypto.bundle(id);
            assertEquals("bundle length is pinned (§9.2)", o.get("bundle_len").getAsInt(), bundle.length);
            assertArrayEquals("bundle = mlkem ‖ x25519 (mlkem FIRST)",
                    hx(o, "bundle_sha256_hex"), FixtureGen.sha256(bundle));
        }
    }

    @Test
    public void identities_keyEncodings_arePinned() throws Exception {
        byte[] prefix = hx(identitiesJson, "mlkem_pkcs8_prefix_hex");
        byte[] mlkemSpkiPrefix = hx(identitiesJson, "mlkem_spki_prefix_hex");
        int mlkemSpkiLen = identitiesJson.get("mlkem_spki_len").getAsInt();
        byte[] xSpkiPrefix = hx(identitiesJson, "x25519_spki_prefix_hex");
        for (JsonElement e : identitiesJson.getAsJsonArray("identities")) {
            JsonObject o = e.getAsJsonObject();
            Crypto.Identity id = ids.get(o.get("name").getAsString());
            // The root prefix/len pins (§9.2/§15 "pinned by the fixtures") verified against real keys:
            byte[] mlkemSpki = id.mlkemPubEnc();
            assertEquals("ML-KEM SPKI length pinned", mlkemSpkiLen, mlkemSpki.length);
            assertArrayEquals("ML-KEM SPKI DER prefix pinned", mlkemSpkiPrefix,
                    Arrays.copyOf(mlkemSpki, mlkemSpkiPrefix.length));
            byte[] xSpki = id.x25519PubEnc();
            assertEquals("X25519 SPKI is 44 B", Crypto.X25519_PUB_LEN, xSpki.length);
            assertArrayEquals("X25519 SPKI DER prefix pinned", xSpkiPrefix,
                    Arrays.copyOf(xSpki, xSpkiPrefix.length));
            byte[] p8 = hx(o, "mlkem_priv_pkcs8_hex");
            assertEquals("BC ML-KEM PKCS#8 is the 86-B seed-only form", FixtureGen.MLKEM_PKCS8_LEN, p8.length);
            assertArrayEquals("PKCS#8 DER prefix stable", prefix, Arrays.copyOf(p8, FixtureGen.MLKEM_SEED_OFF));
            assertArrayEquals("FIPS 203 seed (d‖z) at offset 22 — what CryptoKit imports",
                    hx(o, "mlkem_seed_hex"),
                    Arrays.copyOfRange(p8, FixtureGen.MLKEM_SEED_OFF, FixtureGen.MLKEM_SEED_OFF + 64));
            byte[] xp8 = hx(o, "x25519_priv_pkcs8_hex");
            assertArrayEquals("clamped X25519 scalar at PKCS#8 offset 16",
                    hx(o, "x25519_scalar_clamped_hex"),
                    Arrays.copyOfRange(xp8, FixtureGen.X25519_PKCS8_SCALAR_OFF,
                            FixtureGen.X25519_PKCS8_SCALAR_OFF + 32));
            byte[] spki = hx(o, "x25519_pub_spki_hex");
            assertArrayEquals("x25519 SPKI = fixed 12-B DER prefix ‖ raw key",
                    hx(o, "x25519_pub_raw_hex"), Crypto.x25519Raw(spki));
        }
    }

    @Test
    public void identities_keygenFromSeed_reproducesKeys() throws Exception {
        // FIPS 203 / RFC 7748 determinism: replaying (d‖z‖scalar) through the reference keygen
        // MUST reproduce the identical public keys — this is what lets iOS import from the seed.
        for (JsonElement e : identitiesJson.getAsJsonArray("identities")) {
            JsonObject o = e.getAsJsonObject();
            byte[] stream = FixtureGen.unhex(o.get("mlkem_seed_hex").getAsString()
                    + o.get("x25519_scalar_clamped_hex").getAsString());
            Crypto.Identity regen = Crypto.identity(new FixtureGen.ReplayRandom(stream));
            Crypto.Identity id = ids.get(o.get("name").getAsString());
            assertArrayEquals("ML-KEM pub from seed", id.mlkemPubEnc(), regen.mlkemPubEnc());
            assertArrayEquals("X25519 pub from clamped scalar", id.x25519PubEnc(), regen.x25519PubEnc());
        }
    }

    // ============================================================ §12.1 combiner KATs

    @Test
    public void xwingCombiner_matchesOfficialVectors() throws Exception {
        for (JsonElement e : load("xwing-combiner.json").getAsJsonArray("vectors")) {
            JsonObject o = e.getAsJsonObject();
            assertArrayEquals("X-Wing draft-06 combiner", hx(o, "shared_secret_hex"),
                    Crypto.combine(hx(o, "ss_m_hex"), hx(o, "ss_x_hex"), hx(o, "ct_x_hex"), hx(o, "pk_x_hex")));
        }
    }

    // ============================================================ §12.4 derivations

    @Test
    public void derivations_kemDecap_kPair_kAuth_commits_kc_sas() throws Exception {
        Crypto.Identity I = ids.get(derivations.get("initiator").getAsString());
        Crypto.Identity R = ids.get(derivations.get("responder").getAsString());
        // role rule: initiator token <= responder token
        assertTrue("initiator has the lower token (§10.1)",
                Crypto.compareUnsigned(Arrays.copyOf(Crypto.contactId(I), 8),
                        Arrays.copyOf(Crypto.contactId(R), 8)) <= 0);
        // decap-direction KAT
        assertArrayEquals("decapsulate(kem_ct) = mlkem_ss", hx(derivations, "mlkem_ss_hex"),
                Crypto.kemDecapsulate(I, hx(derivations, "kem_ct_hex")));
        // ss_x25519 pinned bytes verified against a real static-static ECDH (both directions):
        java.security.PublicKey rPub = KeyFactory.getInstance("X25519", "BC")
                .generatePublic(new X509EncodedKeySpec(R.x25519PubEnc()));
        java.security.PublicKey iPub = KeyFactory.getInstance("X25519", "BC")
                .generatePublic(new X509EncodedKeySpec(I.x25519PubEnc()));
        assertArrayEquals("ss_x25519 (I side)", hx(derivations, "ss_x25519_hex"),
                Crypto.ecdh(I.x25519Priv(), rPub));
        assertArrayEquals("ss_x25519 (R side)", hx(derivations, "ss_x25519_hex"),
                Crypto.ecdh(R.x25519Priv(), iPub));
        byte[] kPair = Crypto.deriveKpairPq(I, R.x25519PubEnc(), hx(derivations, "mlkem_ss_hex"));
        assertArrayEquals("K_pair (I side)", hx(derivations, "k_pair_hex"), kPair);
        assertArrayEquals("K_pair (R side, role-symmetric)", kPair,
                Crypto.deriveKpairPq(R, I.x25519PubEnc(), hx(derivations, "mlkem_ss_hex")));
        assertArrayEquals("K_auth", hx(derivations, "k_auth_hex"), Crypto.kAuth(kPair));
        assertArrayEquals("commit(alice bundle)", hx(derivations, "commit_alice_hex"),
                Crypto.commit(Crypto.bundle(ids.get("alice"))));
        assertArrayEquals("commit(bob bundle)", hx(derivations, "commit_bob_hex"),
                Crypto.commit(Crypto.bundle(ids.get("bob"))));
        assertArrayEquals("KC(K_pair,'I')", hx(derivations, "kc_i_hex"), Crypto.kc(kPair, "I"));
        assertArrayEquals("KC(K_pair,'R')", hx(derivations, "kc_r_hex"), Crypto.kc(kPair, "R"));
        assertEquals("SAS", derivations.get("sas").getAsString(),
                Crypto.sasOverBundles(Crypto.bundle(ids.get("alice")), Crypto.bundle(ids.get("bob"))));
    }

    // ============================================================ §12.5 SAS vectors

    @Test
    public void sas_vectors_inclOrderingAndUnsignedEdgeCases() throws Exception {
        for (JsonElement e : load("sas.json").getAsJsonArray("vectors")) {
            JsonObject o = e.getAsJsonObject();
            byte[] a = hx(o, "bundle_a_hex"), b = hx(o, "bundle_b_hex");
            String expect = o.get("sas").getAsString();
            assertEquals(o.get("name").getAsString(), expect, Crypto.sasOverBundles(a, b));
            assertEquals(o.get("name").getAsString() + " (swapped args)", expect, Crypto.sasOverBundles(b, a));
            if ("order-disagreement".equals(o.get("name").getAsString())) {
                boolean whole = Crypto.compareUnsigned(a, b) <= 0;
                boolean trailing = Crypto.compareUnsigned(Crypto.splitBundle(a)[1], Crypto.splitBundle(b)[1]) <= 0;
                assertTrue("vector still exercises the §9/§10.5 ordering trap", whole != trailing);
            }
        }
    }

    // ============================================================ §12.2 sealed-blob decap KAT

    @Test
    public void sealedBlob_decapKat_andSenderTag() throws Exception {
        JsonObject o = load("sealed-blob.json");
        byte[] wire = hx(o, "wire_hex");
        assertEquals("wire is exactly 1513 B", 1513, wire.length);
        assertEquals("WIRE_LEN constant matches the spec", 1513, Crypto.WIRE_LEN);
        assertArrayEquals("id = SHA-256(wire)", hx(o, "id_hex"), FixtureGen.sha256(wire));

        byte[] sealed = Arrays.copyOfRange(wire, Crypto.TTL_HDR_LEN, wire.length - Crypto.SENDER_TAG_LEN);
        byte[] tag = Arrays.copyOfRange(wire, wire.length - Crypto.SENDER_TAG_LEN, wire.length);
        assertArrayEquals("sealed_blob = wire[12..1480]", hx(o, "sealed_blob_hex"), sealed);
        assertArrayEquals("sender_tag = wire[1481..1512]", hx(o, "sender_tag_hex"), tag);
        assertEquals("creation_ms", o.get("creation_ms").getAsLong(), Crypto.ttlCreationMs(wire));
        assertEquals("ttl_ms", o.get("ttl_ms").getAsInt(), Crypto.ttlTtlMs(wire));

        byte[] inner = Crypto.open(ids.get(o.get("recipient").getAsString()), sealed);
        assertArrayEquals("recipient opens to the pinned 289-B inner", hx(o, "inner_hex"), inner);
        byte[][] parts = Crypto.unpadInner(inner);
        assertNotNull(parts);
        assertArrayEquals("sealed-sender contactId", Crypto.contactId(ids.get(o.get("sender").getAsString())), parts[0]);
        assertArrayEquals("text bytes", hx(o, "text_utf8_hex"), parts[1]);
        assertEquals("text decodes to the pinned string", o.get("text").getAsString(),
                new String(parts[1], StandardCharsets.UTF_8));

        assertNull("a non-recipient MUST get a silent null", Crypto.open(ids.get("mallory"), sealed));
        assertTrue("sender_tag verifies under the pinned K_auth",
                Crypto.verifySenderTag(hx(o, "k_auth_hex"), sealed, tag));
        assertNotNull("the pinned wire passes receive validation at validate_now_ms",
                MeshStoreKt.validateWire(hx(o, "id_hex"), wire, o.get("validate_now_ms").getAsLong()));
    }

    // ============================================================ §12.2 live round-trip

    @Test
    public void liveRoundTrip_sealAndEncapsulationDirections() throws Exception {
        // §12.2/§12 preamble: encapsulation is randomized, so the encap/seal DIRECTION is gated by a
        // live round-trip with the pinned identities (KATs above cover the decap direction).
        Crypto.Identity alice = ids.get("alice"), bob = ids.get("bob"), mallory = ids.get("mallory");
        byte[] inner = Crypto.padInner(Crypto.contactId(alice),
                "live round-trip".getBytes(StandardCharsets.UTF_8));
        byte[] sealed = Crypto.seal(bob.mlkemPubEnc(), bob.x25519PubEnc(), inner);
        assertEquals("fresh seal has the fixed sealed_blob size", 1469, sealed.length);
        assertArrayEquals("fresh seal opens to the same inner", inner, Crypto.open(bob, sealed));
        assertNull("fresh seal is a silent null for a non-recipient", Crypto.open(mallory, sealed));
        Crypto.KemResult enc = Crypto.kemEncapsulateTo(alice.mlkemPubEnc());
        assertArrayEquals("live encapsulate -> decapsulate round-trip", enc.ss,
                Crypto.kemDecapsulate(alice, enc.ct));
    }

    // ============================================================ §12.7 negative wire vectors

    @Test
    public void negativeWire_everyVectorDrops_andNeverBlacklists() throws Exception {
        for (JsonElement e : load("negative-wire.json").getAsJsonArray("vectors")) {
            JsonObject o = e.getAsJsonObject();
            String name = o.get("name").getAsString();
            byte[] claimedId = hx(o, "claimed_id_hex");
            byte[] w = hx(o, "wire_hex");
            long now = o.get("now_ms").getAsLong();
            assertNull(name + " MUST drop (" + o.get("why").getAsString() + ")",
                    MeshStoreKt.validateWire(claimedId, w, now));
            // §8 drop-and-FORGET, driven through the real admission path against a real store:
            com.polleneus.client.mesh.transport.MeshStore store =
                    new com.polleneus.client.mesh.transport.MeshStore();
            String idHex = com.polleneus.client.mesh.transport.MeshStore.Companion.hex(claimedId);
            assertNull(name + " is dropped by admitReceived",
                    MeshStoreKt.admitReceived(store, idHex, w, now));
            assertFalse(name + " MUST NOT blacklist the claimed id (§8)", store.wasExpired(idHex));
        }
        // Accept-side boundary vectors: exactly ON the valid edge of every §7 comparison.
        for (JsonElement e : load("negative-wire.json").getAsJsonArray("accept_vectors")) {
            JsonObject o = e.getAsJsonObject();
            assertNotNull(o.get("name").getAsString() + " MUST be accepted ("
                            + o.get("why").getAsString() + ")",
                    MeshStoreKt.validateWire(hx(o, "claimed_id_hex"), hx(o, "wire_hex"),
                            o.get("now_ms").getAsLong()));
        }
    }

    // ============================================================ §12.8 post-decrypt verdicts

    @Test
    public void postDecrypt_verdicts() throws Exception {
        Crypto.Identity bob = ids.get("bob");
        for (JsonElement e : load("post-decrypt.json").getAsJsonArray("vectors")) {
            JsonObject o = e.getAsJsonObject();
            String name = o.get("name").getAsString();
            byte[] wire = hx(o, "wire_hex");
            long now = o.get("now_ms").getAsLong();
            // stage 1: all three are WIRE-VALID — a receiver admits/stores/relays them.
            assertNotNull(name + " is wire-valid", MeshStoreKt.validateWire(hx(o, "id_hex"), wire, now));
            byte[] sealed = Arrays.copyOfRange(wire, Crypto.TTL_HDR_LEN, wire.length - Crypto.SENDER_TAG_LEN);
            byte[] tag = Arrays.copyOfRange(wire, wire.length - Crypto.SENDER_TAG_LEN, wire.length);
            byte[] inner = Crypto.open(bob, sealed);
            assertNotNull(name + ": AEAD open MUST succeed", inner);
            assertArrayEquals(name + ": decrypts to the pinned inner (proves the crypto ran, not just "
                    + "that something failed)", hx(o, "inner_hex"), inner);
            switch (o.get("verdict").getAsString()) {
                case "reject-inner":
                    assertNull("nonzero padding MUST reject the inner (§3)", Crypto.unpadInner(inner));
                    break;
                case "display-replaced": {
                    byte[][] parts = Crypto.unpadInner(inner);
                    assertNotNull("invalid UTF-8 MUST NOT reject the inner (§3)", parts);
                    assertArrayEquals(hx(o, "text_utf8_hex"), parts[1]);
                    // the *_utf8_hex bytes are the contract; the string field is documentation
                    assertArrayEquals("MUST decode with U+FFFD replacement (§3)",
                            hx(o, "expected_display_utf8_hex"),
                            new String(parts[1], StandardCharsets.UTF_8).getBytes(StandardCharsets.UTF_8));
                    break;
                }
                case "unproven": {
                    byte[][] parts = Crypto.unpadInner(inner);
                    assertNotNull("inner is fine", parts);
                    assertArrayEquals("claimed sender is pinned",
                            Crypto.contactId(ids.get(o.get("claimed_sender").getAsString())), parts[0]);
                    assertFalse("tag MUST fail under the claimed sender's K_auth -> Unproven, not a drop (§5)",
                            Crypto.verifySenderTag(hx(o, "k_auth_hex"), sealed, tag));
                    break;
                }
                default:
                    throw new AssertionError("unknown post-decrypt verdict in vector: " + name);
            }
        }
    }

    // ============================================================ §12.6 pairing transcripts

    /** Parse a §10.2 frame; assert header fields match the JSON; return {round, totalLen, offset, chunk}. */
    static Object[] parseFrame(JsonObject f) {
        byte[] b = FixtureGen.unhex(f.get("frame_hex").getAsString());
        assertTrue("frame has the 9-B header", b.length >= 9);
        int round = b[0] & 0xff;
        int total = ((b[1]&0xff)<<24) | ((b[2]&0xff)<<16) | ((b[3]&0xff)<<8) | (b[4]&0xff);
        int off   = ((b[5]&0xff)<<24) | ((b[6]&0xff)<<16) | ((b[7]&0xff)<<8) | (b[8]&0xff);
        byte[] chunk = Arrays.copyOfRange(b, 9, b.length);
        assertTrue("chunk <= 180", chunk.length <= 180);
        assertEquals(f.get("round").getAsInt(), round);
        assertEquals(f.get("total_len").getAsInt(), total);
        assertEquals(f.get("offset").getAsInt(), off);
        return new Object[]{ round, total, off, chunk };
    }

    /** Reassemble consecutive frames of one (dir, round) message from the transcript. Offsets MUST
     *  tile [0, total) contiguously — overlaps/gaps would silently zero-fill and mask corruption. */
    static byte[] reassemble(JsonArray frames, int startIdx, String dir, int round) {
        JsonObject first = frames.get(startIdx).getAsJsonObject();
        assertEquals(dir, first.get("dir").getAsString());
        int total = first.get("total_len").getAsInt();
        byte[] out = new byte[total];
        int got = 0, i = startIdx;
        while (got < total) {
            JsonObject f = frames.get(i++).getAsJsonObject();
            assertEquals(dir, f.get("dir").getAsString());
            Object[] p = parseFrame(f);
            assertEquals(round, p[0]);
            assertEquals("frames tile contiguously", got, (int) p[2]);
            byte[] chunk = (byte[]) p[3];
            System.arraycopy(chunk, 0, out, got, chunk.length);
            got += chunk.length;
        }
        assertEquals("reassembled exactly total_len bytes", total, got);
        return out;
    }

    @Test
    public void pairingTranscript_happyPath_isByteExact() throws Exception {
        JsonObject root = load("pairing-transcript.json");
        Crypto.Identity I = ids.get(root.get("initiator").getAsString());
        Crypto.Identity R = ids.get(root.get("responder").getAsString());
        byte[] kPair = hx(derivations, "k_pair_hex");
        JsonArray fr = root.getAsJsonObject("happy_path").getAsJsonArray("frames");

        int i = 0;
        assertArrayEquals("R_TOKEN I->R", Arrays.copyOf(Crypto.contactId(I), 8), reassemble(fr, i, "I->R", 0)); i += framesFor(8);
        assertArrayEquals("R_TOKEN R->I", Arrays.copyOf(Crypto.contactId(R), 8), reassemble(fr, i, "R->I", 0)); i += framesFor(8);
        assertArrayEquals("COMMIT_I", Crypto.commit(Crypto.bundle(I)), reassemble(fr, i, "I->R", 1)); i += framesFor(32);
        assertArrayEquals("COMMIT_R", Crypto.commit(Crypto.bundle(R)), reassemble(fr, i, "R->I", 1)); i += framesFor(32);
        byte[] bundleI = reassemble(fr, i, "I->R", 2); i += framesFor(bundleI.length);
        byte[] bundleR = reassemble(fr, i, "R->I", 2); i += framesFor(bundleR.length);
        assertArrayEquals("REVEAL_I", Crypto.bundle(I), bundleI);
        assertArrayEquals("REVEAL_R", Crypto.bundle(R), bundleR);
        assertTrue(Crypto.verifyCommit(bundleI, Crypto.commit(Crypto.bundle(I))));
        assertTrue(Crypto.verifyCommit(bundleR, Crypto.commit(Crypto.bundle(R))));
        byte[] ct = reassemble(fr, i, "R->I", 3); i += framesFor(ct.length);
        assertArrayEquals("R_CT is the pinned kem_ct", hx(derivations, "kem_ct_hex"), ct);
        assertArrayEquals("KC_I", Crypto.kc(kPair, "I"), reassemble(fr, i, "I->R", 4)); i += framesFor(32);
        assertArrayEquals("KC_R", Crypto.kc(kPair, "R"), reassemble(fr, i, "R->I", 4)); i += framesFor(32);
        assertEquals("transcript has no extra frames", fr.size(), i);
        assertEquals("SAS", derivations.get("sas").getAsString(),
                root.getAsJsonObject("happy_path").get("sas").getAsString());
    }

    static int framesFor(int msgLen) { return Math.max(1, (msgLen + 179) / 180); }

    @Test
    public void pairingTranscript_tamperPath_failsCommit() throws Exception {
        JsonObject root = load("pairing-transcript.json");
        Crypto.Identity R = ids.get(root.get("responder").getAsString());
        JsonObject tamper = root.getAsJsonObject("tamper_path");
        assertEquals("security-abort", tamper.get("verdict").getAsString());
        JsonArray fr = tamper.getAsJsonArray("frames");
        // find the R->I round-2 reveal and check it fails R's commitment
        int idx = -1;
        for (int j = 0; j < fr.size(); j++) {
            JsonObject f = fr.get(j).getAsJsonObject();
            if ("R->I".equals(f.get("dir").getAsString()) && f.get("round").getAsInt() == 2) { idx = j; break; }
        }
        assertTrue("tamper transcript contains R's reveal", idx >= 0);
        byte[] revealed = reassemble(fr, idx, "R->I", 2);
        // Byte-exact first: the reveal IS mallory's well-formed bundle (any garbage would also fail
        // the commitment, so without this the reassembler/transcript is unchecked on this path).
        assertArrayEquals("tamper reveal is exactly mallory's bundle",
                Crypto.bundle(ids.get("mallory")), revealed);
        assertFalse("substituted bundle MUST fail COMMIT_R -> SECURITY abort (§10.3)",
                Crypto.verifyCommit(revealed, Crypto.commit(Crypto.bundle(R))));
    }

    /**
     * HONEST SCOPE: these are fixture-SHAPE checks (the vectors are well-formed and the tie is the
     * comparator-zero case). No round-0 handler exists on Android yet (§10.1 is the v1 target,
     * Android conforms at Q28) — behavioral gating of the tie/length verdicts lands with that code
     * and with the iOS §10.1 implementation. This test does NOT claim round-0 behavior coverage.
     */
    @Test
    public void pairingTranscript_round0VectorsAreWellFormed() throws Exception {
        JsonObject root = load("pairing-transcript.json");
        for (JsonElement e : root.getAsJsonArray("round0_cases")) {
            JsonObject o = e.getAsJsonObject();
            assertEquals("abort-non-security", o.get("verdict").getAsString());
            if ("token-tie".equals(o.get("case").getAsString())) {
                assertEquals("equal tokens are detectable via compareUnsigned == 0", 0,
                        Crypto.compareUnsigned(hx(o, "token_i_hex"), hx(o, "token_r_hex")));
            } else if ("token-wrong-length".equals(o.get("case").getAsString())) {
                byte[] f = hx(o, "frame_hex");
                int total = ((f[1]&0xff)<<24) | ((f[2]&0xff)<<16) | ((f[3]&0xff)<<8) | (f[4]&0xff);
                assertTrue("R_TOKEN totalLen != 8 MUST be rejected (§10.1)", total != 8);
            }
        }
    }
}
