package com.polleneus.client.mesh.crypto;

import org.junit.Assume;
import org.junit.Test;

/**
 * Opt-in (re)generation of the wire-v1 conformance fixtures (fixtures/wire-v1/):
 *
 *   ./gradlew :app:testDebugUnitTest --tests "*FixtureRegenerate" -Dpolleneus.regenFixtures=1
 *
 * Skipped in normal runs/CI. Regeneration rewrites the randomized vectors (seal / KEM
 * encapsulation draw real randomness inside the reference code); the deterministic vectors
 * (identities, derivations, SAS) are byte-stable. The COMMITTED fixtures are the contract —
 * regenerate only when the wire spec changes, and review the diff like code.
 */
public class FixtureRegenerate {

    @Test
    public void regenerate() throws Exception {
        Assume.assumeTrue("fixture regen is opt-in: -Dpolleneus.regenFixtures=1",
                "1".equals(System.getProperty("polleneus.regenFixtures")));
        FixtureGen.generateAll();
        System.out.println("wire-v1 fixtures written to " + FixtureGen.fixturesDir());
    }
}
