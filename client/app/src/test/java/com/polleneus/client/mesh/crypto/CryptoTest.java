package com.polleneus.client.mesh.crypto;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;
import static org.junit.Assert.fail;

import org.junit.BeforeClass;
import org.junit.Test;

import java.nio.charset.StandardCharsets;

/**
 * JVM verification of the ported crypto — the point of Crypto.java being pure Java (spike design).
 * These tests exercise the exact properties the pairing ceremony and sealed envelope depend on;
 * they run in CI on every push. The port is verbatim from the hardware-validated spike (package
 * rename only), so green here = the client carries the same primitives the mission test used.
 */
public class CryptoTest {

    static Crypto.Identity alice;
    static Crypto.Identity bob;

    @BeforeClass
    public static void keys() {
        alice = Crypto.randomIdentity();
        bob = Crypto.randomIdentity();
    }

    // ---- identity persistence ----

    @Test
    public void identityEncodeDecodeRoundTrip() throws Exception {
        byte[] enc = Crypto.encodeIdentity(alice);
        Crypto.Identity back = Crypto.decodeIdentity(enc);
        assertArrayEquals(Crypto.contactId(alice), Crypto.contactId(back));
        assertArrayEquals(alice.x25519PubEnc(), back.x25519PubEnc());
        assertArrayEquals(alice.mlkemPubEnc(), back.mlkemPubEnc());
    }

    @Test(expected = Exception.class)
    public void identityDecodeRejectsCorruption() throws Exception {
        byte[] enc = Crypto.encodeIdentity(alice);
        byte[] cut = java.util.Arrays.copyOf(enc, enc.length / 2);
        Crypto.decodeIdentity(cut);
    }

    // ---- contact id + bundle ----

    @Test
    public void contactIdIsStableAndBundleDerivedMatches() {
        byte[] direct = Crypto.contactId(alice);
        byte[] viaBundle = Crypto.contactIdFromBundle(Crypto.bundle(alice));
        assertArrayEquals(direct, viaBundle);
        assertEquals(32, direct.length);
    }

    @Test
    public void bundleSplitsIntoMlkemAndX25519() {
        byte[] bundle = Crypto.bundle(alice);
        byte[][] parts = Crypto.splitBundle(bundle);
        assertArrayEquals(alice.mlkemPubEnc(), parts[0]);
        assertArrayEquals(alice.x25519PubEnc(), parts[1]);
        assertEquals(Crypto.X25519_PUB_LEN, parts[1].length);
    }

    // ---- commit-before-reveal ----

    @Test
    public void commitVerifiesOwnBundleAndRejectsSubstitution() {
        byte[] bundleA = Crypto.bundle(alice);
        byte[] c = Crypto.commit(bundleA);
        assertTrue(Crypto.verifyCommit(bundleA, c));
        assertFalse("a substituted bundle must not match the commitment",
                Crypto.verifyCommit(Crypto.bundle(bob), c));
    }

    // ---- SAS ----

    @Test
    public void sasOverBundlesIsSymmetricAndSixDigits() {
        byte[] a = Crypto.bundle(alice);
        byte[] b = Crypto.bundle(bob);
        String s1 = Crypto.sasOverBundles(a, b);
        String s2 = Crypto.sasOverBundles(b, a);   // responder computes with args swapped
        assertEquals("both roles must display the identical SAS", s1, s2);
        assertTrue("SAS is exactly 6 decimal digits", s1.matches("\\d{6}"));
    }

    @Test
    public void sasChangesWhenABundleIsSubstituted() {
        String honest = Crypto.sasOverBundles(Crypto.bundle(alice), Crypto.bundle(bob));
        Crypto.Identity mitm = Crypto.randomIdentity();
        String attacked = Crypto.sasOverBundles(Crypto.bundle(alice), Crypto.bundle(mitm));
        assertFalse("substitution must (overwhelmingly) change the SAS", honest.equals(attacked));
    }

    // ---- PQ pairwise key: both roles derive the identical K_pair ----

    @Test
    public void deriveKpairPqIsRoleSymmetric() {
        // responder (bob) encapsulates to the initiator's (alice's) ML-KEM identity key
        Crypto.KemResult enc = Crypto.kemEncapsulateTo(alice.mlkemPubEnc());
        // initiator decapsulates the returned ct -> same ss
        byte[] ssAlice = Crypto.kemDecapsulate(alice, enc.ct);
        assertArrayEquals(enc.ss, ssAlice);

        byte[] kAlice = Crypto.deriveKpairPq(alice, bob.x25519PubEnc(), ssAlice);
        byte[] kBob = Crypto.deriveKpairPq(bob, alice.x25519PubEnc(), enc.ss);
        assertArrayEquals("initiator and responder must hold byte-identical K_pair", kAlice, kBob);
        assertEquals(32, kAlice.length);
    }

    @Test
    public void keyConfirmationVerifiesPerRoleAndRejectsWrongKey() {
        Crypto.KemResult enc = Crypto.kemEncapsulateTo(alice.mlkemPubEnc());
        byte[] k = Crypto.deriveKpairPq(alice, bob.x25519PubEnc(), Crypto.kemDecapsulate(alice, enc.ct));
        byte[] tagI = Crypto.kc(k, "I");
        assertTrue(Crypto.verifyKc(k, "I", tagI));
        assertFalse("role mixup must fail", Crypto.verifyKc(k, "R", tagI));
        byte[] wrong = Crypto.deriveKpair(alice, bob.x25519PubEnc()); // classical-only ≠ PQ K_pair
        assertFalse(Crypto.verifyKc(wrong, "I", tagI));
    }

    // ---- deniable sender auth ----

    @Test
    public void senderTagVerifiesAndRejectsTamper() {
        Crypto.KemResult enc = Crypto.kemEncapsulateTo(alice.mlkemPubEnc());
        byte[] kPair = Crypto.deriveKpairPq(alice, bob.x25519PubEnc(), Crypto.kemDecapsulate(alice, enc.ct));
        byte[] kAuth = Crypto.kAuth(kPair);

        byte[] blob = "sealed-bytes-stand-in".getBytes(StandardCharsets.UTF_8);
        byte[] tag = Crypto.senderTag(kAuth, blob);
        assertTrue(Crypto.verifySenderTag(kAuth, blob, tag));

        byte[] tampered = blob.clone();
        tampered[0] ^= 1;
        assertFalse(Crypto.verifySenderTag(kAuth, tampered, tag));
    }

    // ---- sealed envelope ----

    @Test
    public void sealOpenRoundTripAndWrongRecipientGetsNull() {
        byte[] msg = "Extra batteries and a radio at Mia's.".getBytes(StandardCharsets.UTF_8);
        byte[] sealed = Crypto.seal(bob.mlkemPubEnc(), bob.x25519PubEnc(), msg);

        assertTrue(sealed.length >= Crypto.HEADER_LEN + 16);
        assertArrayEquals(msg, Crypto.open(bob, sealed));
        assertNull("a non-recipient must get null, never an exception", Crypto.open(alice, sealed));

        byte[] flipped = sealed.clone();
        flipped[sealed.length - 1] ^= 1;   // corrupt the AEAD tag
        assertNull(Crypto.open(bob, flipped));
    }

    // ---- X-Wing draft-06 combiner (Q10) ----

    private static byte[] fillBytes(int n, int b) {
        byte[] a = new byte[n];
        java.util.Arrays.fill(a, (byte) b);
        return a;
    }

    @Test
    public void combinerMatchesXWingDraft06() throws Exception {
        // X-Wing draft-connolly-cfrg-xwing-kem-06 §5.3:
        //   SS = SHA3-256( ss_M ‖ ss_X ‖ ct_X ‖ pk_X ‖ XWingLabel ),  XWingLabel = 5c2e2f2f5e5c ("\.//^\").
        // All X25519 values are raw 32-byte (RFC 7748); the ML-KEM ciphertext ct_M is NOT in the combiner.
        byte[] ssM = fillBytes(32, 0x11);
        byte[] ssX = fillBytes(32, 0x22);
        byte[] ctX = fillBytes(32, 0x33);   // ephemeral X25519 public key (raw)
        byte[] pkX = fillBytes(32, 0x44);   // recipient static X25519 public key (raw)
        byte[] label = { 0x5c, 0x2e, 0x2f, 0x2f, 0x5e, 0x5c };
        java.security.MessageDigest d = java.security.MessageDigest.getInstance("SHA3-256", "BC");
        d.update(ssM); d.update(ssX); d.update(ctX); d.update(pkX); d.update(label);
        byte[] expected = d.digest();
        assertArrayEquals("combiner must implement X-Wing draft-06 §5.3 exactly",
                expected, Crypto.combine(ssM, ssX, ctX, pkX));
    }

    private static byte[] hex(String s) {
        byte[] out = new byte[s.length() / 2];
        for (int i = 0; i < out.length; i++)
            out[i] = (byte) Integer.parseInt(s.substring(i * 2, i * 2 + 2), 16);
        return out;
    }

    @Test
    public void combinerMatchesOfficialXWingKATs() throws Exception {
        // Official X-Wing KATs (dconnolly/draft-connolly-cfrg-xwing-kem spec/test-vectors.json ==
        // draft Appendix C; stable draft-06..10; the construction Apple CryptoKit implements).
        // Each row is combiner-isolated: {ss_M, ss_X, ct_X, pk_X} -> official X-Wing shared secret.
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
        for (String[] v : kats) {
            assertArrayEquals("combine() must reproduce the official X-Wing shared secret",
                    hex(v[4]), Crypto.combine(hex(v[0]), hex(v[1]), hex(v[2]), hex(v[3])));
        }
    }

    @Test
    public void keyCommitUsesDomainSeparatedLabel() throws Exception {
        // Q16: the key-committing AEAD commitment uses a domain-separated label, not the bare "commit".
        byte[] K = new byte[32];
        java.util.Arrays.fill(K, (byte) 9);
        byte[] label = "polleneus-commit-v1".getBytes(StandardCharsets.UTF_8);
        byte[] preimage = new byte[label.length + K.length];
        System.arraycopy(label, 0, preimage, 0, label.length);
        System.arraycopy(K, 0, preimage, label.length, K.length);
        byte[] expected = java.security.MessageDigest.getInstance("SHA-256").digest(preimage);
        assertArrayEquals("key commitment must use the domain-separated label", expected, Crypto.keyCommit(K));
    }

    @Test
    public void envelopeCarriesRaw32EphemeralNotSpki() {
        // X-Wing draft-06: ct_X is a raw 32-byte X25519 key on the wire, not the 44B SPKI encoding.
        assertEquals("envelope ephemeral is raw 32B", 32, Crypto.EPHX_PUB_LEN);
        assertEquals("header = mlkem_ct(1088)+ephX(32)+commit(32)+nonce(12)", 1164, Crypto.HEADER_LEN);
        byte[] sealed = Crypto.seal(bob.mlkemPubEnc(), bob.x25519PubEnc(), new byte[0]);
        assertEquals("sealed empty-plaintext blob = header + 16B Poly1305 tag",
                Crypto.HEADER_LEN + 16, sealed.length);
        assertArrayEquals("still round-trips with the raw encoding", new byte[0], Crypto.open(bob, sealed));
    }

    // ---- TTL header ----

    @Test
    public void ttlHeaderPacksAndReadsBack() {
        long creation = 1_751_450_000_000L;
        int ttl = 172_800_000; // 2 days — the design default
        byte[] wire = Crypto.withTtlHeader(creation, ttl, new byte[] {1, 2, 3});
        assertEquals(creation, Crypto.ttlCreationMs(wire));
        assertEquals(ttl, Crypto.ttlTtlMs(wire));
        assertEquals(Crypto.TTL_HDR_LEN + 3, wire.length);
    }

    @Test
    public void randomTagHasSenderTagLength() {
        assertEquals(Crypto.SENDER_TAG_LEN, Crypto.randomTag().length);
        assertNotNull(Crypto.randomTag());
    }

    // ---- fixed-size inner plaintext (V5) ----

    @Test
    public void padInner_roundTrips_and_isFixedLength() {
        byte[] sid = new byte[32]; java.util.Arrays.fill(sid, (byte) 7);
        byte[] text = "hei polleneus — æøå".getBytes(StandardCharsets.UTF_8);
        byte[] inner = Crypto.padInner(sid, text);
        assertEquals(Crypto.INNER_LEN, inner.length);
        byte[][] out = Crypto.unpadInner(inner);
        assertArrayEquals(sid, out[0]);
        assertArrayEquals(text, out[1]);
    }

    @Test
    public void padInner_rejectsOverCap() {
        byte[] sid = new byte[32];
        byte[] big = new byte[Crypto.PLAINTEXT_CAP + 1];
        try { Crypto.padInner(sid, big); fail("over-cap text must be rejected"); }
        catch (IllegalArgumentException expected) { }
    }

    @Test
    public void unpadInner_rejectsMalformed() {
        assertNull(Crypto.unpadInner(new byte[Crypto.INNER_LEN - 1]));      // wrong length
        byte[] lenLies = new byte[Crypto.INNER_LEN];
        lenLies[32] = (byte) 0x7f; lenLies[33] = (byte) 0xff;               // len 32767 > cap
        assertNull(Crypto.unpadInner(lenLies));
    }

    @Test
    public void unpadInner_rejectsNonzeroPadding() {
        // Q7: the fixed-size padding inside the AEAD must be canonical zeros; nonzero padding
        // (a covert channel / non-canonical decode) is rejected on decode, not silently ignored.
        byte[] sid = new byte[32];
        java.util.Arrays.fill(sid, (byte) 3);
        byte[] inner = Crypto.padInner(sid, "hi".getBytes(StandardCharsets.UTF_8));  // valid, zero-padded
        assertNotNull("sanity: a clean inner still decodes", Crypto.unpadInner(inner));
        inner[Crypto.INNER_LEN - 1] = 0x7f;                                          // dirty a padding byte
        assertNull("nonzero padding must be rejected", Crypto.unpadInner(inner));
    }

    @Test
    public void wireLength_isConstantRegardlessOfTextLength() throws Exception {
        byte[] sid = new byte[32];
        for (String s : new String[] {"", "x", new String(new char[255]).replace('\0', 'q')}) {
            byte[] inner = Crypto.padInner(sid, s.getBytes(StandardCharsets.UTF_8));
            byte[] sealed = Crypto.seal(bob.mlkemPubEnc(), bob.x25519PubEnc(), inner);
            byte[] wire = Crypto.withTtlHeader(1000L, 3_600_000, Crypto.concat(sealed, Crypto.randomTag()));
            assertEquals(Crypto.WIRE_LEN, wire.length);
        }
    }
}
