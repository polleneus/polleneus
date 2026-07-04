package com.polleneus.client.mesh

import android.content.Context
import android.util.Log
import com.polleneus.client.mesh.crypto.Crypto
import com.polleneus.client.mesh.store.ContactStore
import com.polleneus.client.mesh.store.IdentityStore
import com.polleneus.client.mesh.store.Vault
import com.polleneus.client.mesh.transport.MeshStore
import com.polleneus.client.mesh.transport.MeshTransport
import com.polleneus.client.mesh.transport.admitReceived
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import java.security.MessageDigest
import java.time.Duration
import java.time.Instant
import java.util.concurrent.ConcurrentHashMap

/**
 * The real controller: real identity (H4-wrapped, restart-stable), real trust store, real
 * commit-before-reveal pairing, real BLE flooding transport (X3b) — send() seals & floods,
 * the inbox receives & trial-opens, carrying counts relayed-blind blobs — now running POCKETED
 * (V2): MeshService keeps it alive and the transport's duty cycler keeps discovery working
 * screen-off within the OS's measured scan constraints. Honest limit: dark-mode discovery is
 * windowed (10s scan / 50–60s gap), so all-dark convergence takes up to ~a minute — and under
 * true deep Doze degrades to ~9-min windows via the alarm backstop.
 */
class RealMeshController(
    private val ctx: Context,
    private val scope: CoroutineScope,
) : MeshController {

    private val vault = Vault(ctx)
    private val identityStore = IdentityStore(ctx, vault)
    private val contactStore = ContactStore(ctx, vault)

    private val _meshState = MutableStateFlow(MeshState.PAUSED)
    override val meshState: StateFlow<MeshState> = _meshState.asStateFlow()

    private val _degradedReason = MutableStateFlow<DegradedReason?>(null)
    override val degradedReason: StateFlow<DegradedReason?> = _degradedReason.asStateFlow()

    private val _nearby = MutableStateFlow(0)          // real mesh discovery lands in X3
    override val nearbyDevices: StateFlow<Int> = _nearby.asStateFlow()

    private val _carrying = MutableStateFlow(0)        // real store-and-relay lands in X3
    override val carryingCount: StateFlow<Int> = _carrying.asStateFlow()

    private val _activity = MutableSharedFlow<LocalEvent>(replay = 8)
    override val activity: SharedFlow<LocalEvent> = _activity.asSharedFlow()

    private val _deviceKey = MutableStateFlow("")
    override val deviceKey: StateFlow<String> = _deviceKey.asStateFlow()

    private val _contacts = MutableStateFlow<List<Contact>>(emptyList())
    override val contacts: StateFlow<List<Contact>> = _contacts.asStateFlow()

    private val _pairingMode = MutableStateFlow(false)
    override val pairingMode: StateFlow<Boolean> = _pairingMode.asStateFlow()

    private val _pairing = MutableSharedFlow<PairingEvent>(extraBufferCapacity = 8)
    override val pairing: SharedFlow<PairingEvent> = _pairing.asSharedFlow()

    private val _inbox = MutableStateFlow<List<Message>>(emptyList())
    override val inbox: StateFlow<List<Message>> = _inbox.asStateFlow()

    // V5: the real cap — 255 UTF-8 bytes (design §2 non-goal beyond), padded inside the seal so
    // every wire blob is exactly Crypto.WIRE_LEN. The transport owns this value (kickoff Q2).
    private val _maxPlaintext = MutableStateFlow(Crypto.PLAINTEXT_CAP)
    override val maxPlaintextBytes: StateFlow<Int> = _maxPlaintext.asStateFlow()

    @Volatile private var pendingIdHex: String? = null
    // CT-12: set the instant panic is triggered so an in-flight ceremony coroutine (a terminal
    // Verified/Rejected, or onCeremonyEvent) cannot surface an event AFTER the NOTHING STORED state
    // — the exact CT-4 lie. Reset only when a fresh identity is (re-)established.
    @Volatile private var wiped = false

    private val meshStore = MeshStore()
    @Volatile private var transport: MeshTransport? = null
    private val lifecycleLock = Any()   // serializes transport start/stop across IO coroutines + the BT receiver
    private val ID_LEN = 32   // contactId / content-address length
    // ids I decrypted (mine) vs ids I only relay (blind) — carrying = relayed-blind count (design §4)
    private val openedIds = ConcurrentHashMap.newKeySet<String>()
    private val relayedIds = ConcurrentHashMap.newKeySet<String>()
    private val messages = ConcurrentHashMap<String, Message>()

    /**
     * V3: live radio-path transitions. ACTION_STATE_CHANGED is a protected system broadcast
     * (like the SCREEN_* actions MeshService listens for), so the plain 2-arg register is correct
     * and exempt from the API-34 exported-flag requirement.
     */
    private val btStateRx = object : android.content.BroadcastReceiver() {
        override fun onReceive(c: Context, i: android.content.Intent) {
            // Radio lifecycle touches the keystore + BLE stack, so run it off the main thread
            // (avoids an ANR when Bluetooth flips) and under lifecycleLock (serialize with
            // start/pause). MutableStateFlow writes are thread-safe from any thread.
            when (i.getIntExtra(android.bluetooth.BluetoothAdapter.EXTRA_STATE, -1)) {
                android.bluetooth.BluetoothAdapter.STATE_OFF -> scope.launch(Dispatchers.IO) {
                    synchronized(lifecycleLock) {
                        if (transport != null) {                       // running → radio yanked
                            transport?.stop(); transport = null
                            _nearby.value = 0
                            _degradedReason.value = DegradedReason.BLUETOOTH_OFF
                            _meshState.value = MeshState.DEGRADED
                        }
                    }
                }
                android.bluetooth.BluetoothAdapter.STATE_ON -> scope.launch(Dispatchers.IO) {
                    if (_meshState.value == MeshState.DEGRADED) startTransport()   // auto-recover (self-locks)
                }
            }
        }
    }

    init {
        ctx.applicationContext.registerReceiver(
            btStateRx,
            android.content.IntentFilter(android.bluetooth.BluetoothAdapter.ACTION_STATE_CHANGED),
        )
    }

    // ---------------- lifecycle ----------------

    override fun start() {
        scope.launch(Dispatchers.IO) {
            val id = identityStore.load()               // mint-once; ML-KEM keygen is ms-scale
            wiped = false; contactStore.reinit()        // CT-12: a fresh identity re-arms the controller + store
            _deviceKey.value = IdentityStore.keyChunk(Crypto.contactId(id))
            publishContacts()
            startTransport()
        }
    }

    /**
     * X4 (outside the contract, wired by the activity): onboarding step 1 shows the freshly
     * minted key, but the radio must not come up before the honest-deal gate — mint only.
     */
    fun ensureIdentity() {
        scope.launch(Dispatchers.IO) {
            val id = identityStore.load()
            wiped = false; contactStore.reinit()        // CT-12: re-onboarding after panic re-arms + unseals
            _deviceKey.value = IdentityStore.keyChunk(Crypto.contactId(id))
            publishContacts()
        }
    }

    private fun startTransport() {
        synchronized(lifecycleLock) {
            if (transport != null) return
            if (!com.polleneus.client.system.Perms.ble(ctx)) {
                // Fresh install pre-grant, or the human revoked at the OS level. The human's intent
                // is ON — this is DEGRADED, not PAUSED (V3 contract amendment).
                Log.w("PN-CTRL", "transport not started — BLE permissions not granted")
                _degradedReason.value = DegradedReason.PERMISSION_MISSING
                _meshState.value = MeshState.DEGRADED
                return
            }
            val adapter = (ctx.getSystemService(Context.BLUETOOTH_SERVICE) as android.bluetooth.BluetoothManager).adapter
            if (adapter == null || !adapter.isEnabled) {
                // Bluetooth is off: the human wants the mesh on but the radio path is unavailable.
                // DEGRADED names the reason; the btStateRx receiver auto-recovers when it returns.
                Log.w("PN-CTRL", "transport not started — bluetooth is off")
                _degradedReason.value = DegradedReason.BLUETOOTH_OFF
                _meshState.value = MeshState.DEGRADED
                return
            }
            val me = identityStore.load()
            val t = MeshTransport(
                ctx, meshStore, me, Crypto.contactId(me),
                onBlob = { idHex, wire -> onBlobReceived(idHex, wire) },
                onPeers = { n ->
                    _nearby.value = n
                    // Don't let a late peer-count callback resurrect RELAYING/LISTENING over a
                    // deliberate PAUSED or an involuntary DEGRADED (radio actually down) — V3 honesty.
                    if (_meshState.value != MeshState.PAUSED && _meshState.value != MeshState.DEGRADED) {
                        _meshState.value = if (n > 0) MeshState.RELAYING else MeshState.LISTENING
                    }
                },
                onPairing = { e -> onCeremonyEvent(e) },   // V1: ceremony now rides the mesh transport
            )
            t.debugTamperReveal = debugTamper   // debug-only; false in every shipping path
            t.debugMitmSwap = debugMitm         // debug-only; false in every shipping path
            transport = t
            t.start()
            _degradedReason.value = null        // radio path is up — clear any prior DEGRADED reason
            _meshState.value = MeshState.LISTENING
            // periodic TTL sweep — faded blobs leave the store and tick the activity log
            scope.launch(Dispatchers.IO) {
                while (transport != null) {
                    kotlinx.coroutines.delay(30_000)
                    val dead = meshStore.sweep(System.currentTimeMillis())
                    if (dead.isNotEmpty()) {
                        dead.forEach { relayedIds.remove(it); openedIds.remove(it); messages.remove(it) }
                        refreshCounts(); republishInbox()
                        _activity.emit(LocalEvent.Faded(Instant.now(), dead.size))
                    }
                }
            }
        }
    }

    override fun pause() {
        setPairingMode(false)
        synchronized(lifecycleLock) { transport?.stop(); transport = null }
        _nearby.value = 0
        _degradedReason.value = null        // PAUSED = human intent; carries no reason
        _meshState.value = MeshState.PAUSED
    }


    override fun resume() {
        if (_deviceKey.value.isEmpty()) start() else startTransport()
    }

    /** MeshService's ~9-min alarm backstop lands here (V2 duty cycler dead-man kick). */
    fun dutyBackstop() {
        transport?.backstopKick()
    }

    /**
     * DEBUG-ONLY: arm the pairing tamper hook (commit honestly, reveal a mismatched bundle) so a
     * lab attacker phone can prove the honest peer SECURITY-ABORTS. MainActivity only calls this
     * under a debuggable build + a private intent extra. Applied to the live transport and stored
     * so a later-created transport inherits it.
     */
    @Volatile private var debugTamper = false
    fun setDebugTamper(on: Boolean) {
        debugTamper = on
        transport?.debugTamperReveal = on
    }

    /**
     * DEBUG-ONLY: arm the commit-CONSISTENT MITM identity-swap harness (decoy bundle for the whole
     * ceremony → clean completion, divergent SAS). MainActivity only calls this under a debuggable
     * build + a private intent extra. Stored so a later-created transport inherits it.
     */
    @Volatile private var debugMitm = false
    fun setDebugMitmSwap(on: Boolean) {
        debugMitm = on
        transport?.debugMitmSwap = on
    }

    // ---------------- pairing ----------------

    override fun setPairingMode(on: Boolean) {
        if (on == _pairingMode.value) return
        _pairingMode.value = on
        // V1: pairing rides the ONE mesh transport now — no teardown, no serialization. The mesh
        // keeps relaying through the ceremony; the transport flips its advert flag + duty policy.
        if (on && transport == null) startTransport()   // fresh install / paused → bring it up first
        transport?.setPairingMode(on)
    }

    override fun beginExchange(peerId: String) {
        transport?.beginExchange()
    }

    private fun onCeremonyEvent(e: MeshTransport.PairEvent) {
        scope.launch {
            if (wiped) return@launch                    // CT-12: no ceremony event after panic
            when (e) {
                is MeshTransport.PairEvent.PeerFound -> {
                    val tokenBytes = e.peerToken.chunked(2).map { it.toInt(16).toByte() }.toByteArray()
                    _pairing.emit(
                        PairingEvent.PeerFound(e.peerToken, IdentityStore.keyChunk(tokenBytes)),
                    )
                }
                is MeshTransport.PairEvent.KcVerified -> {
                    // pairing design doc step 6: kc persists PENDING; the human SAS-match authorizes use
                    contactStore.putPending(e.idHex, e.peerBundle, e.kPair, e.pq)
                    pendingIdHex = e.idHex
                    publishContacts()
                    // ensure the SAS header names the peer even on the responder, which may not have
                    // discovered the initiator via scan yet (BLE discovery is directionally asymmetric).
                    val peerIdBytes = e.idHex.chunked(2).map { it.toInt(16).toByte() }.toByteArray()
                    _pairing.emit(PairingEvent.PeerFound(e.idHex, IdentityStore.keyChunk(peerIdBytes)))
                    _pairing.emit(PairingEvent.SasReady(e.sas.substring(0, 3) + " " + e.sas.substring(3)))
                }
                is MeshTransport.PairEvent.Failed ->
                    // a failed commitment/key-confirmation = the reject screen (possible interception);
                    // a transport hiccup = the calm "couldn't connect" screen. Never conflate them.
                    if (e.security) _pairing.emit(PairingEvent.Rejected)
                    else _pairing.emit(PairingEvent.Failed(e.reason))
            }
        }
    }

    override fun confirmSasMatch() {
        scope.launch(Dispatchers.IO) {
            if (wiped) return@launch                        // CT-12
            val id = pendingIdHex ?: return@launch
            val rec = contactStore.verify(id) ?: return@launch
            if (wiped) return@launch                        // panic may have raced in during verify()
            pendingIdHex = null
            publishContacts()
            _pairing.emit(PairingEvent.Verified(toContact(rec)))
        }
    }

    override fun rejectSasMismatch() {
        scope.launch(Dispatchers.IO) {
            if (wiped) return@launch                        // CT-12
            pendingIdHex?.let { contactStore.forget(it) }   // discard — nothing about the attempt persists
            pendingIdHex = null
            publishContacts()
            _pairing.emit(PairingEvent.Rejected)
        }
    }

    override fun setAlias(contactId: String, alias: String) {
        scope.launch(Dispatchers.IO) {
            contactStore.setAlias(contactId, alias)
            publishContacts()
        }
    }

    override fun forget(contactId: String) {
        scope.launch(Dispatchers.IO) {
            contactStore.forget(contactId)
            publishContacts()
        }
    }

    private fun publishContacts() {
        _contacts.value = contactStore.all().map { toContact(it) }
    }

    private fun toContact(r: ContactStore.Record): Contact {
        val idBytes = r.idHex.chunked(2).map { it.toInt(16).toByte() }.toByteArray()
        return Contact(
            id = r.idHex,
            keyChunk = IdentityStore.keyChunk(idBytes),
            alias = r.alias,
            pq = r.pq,
            state = if (r.verified) TrustState.VERIFIED else TrustState.PENDING,
            verifiedAt = r.verifiedAt,
        )
    }

    // ---------------- messages: seal & release ----------------

    override fun send(toContactId: String, body: String, ttl: Duration): ReleaseResult {
        val rec = contactStore.all().find { it.idHex == toContactId }
            ?: return ReleaseResult.Refused("recipient is not a contact")
        if (!rec.verified) return ReleaseResult.Refused("recipient is not verified — pairing comes first")
        val bytes = body.toByteArray()
        if (bytes.size > _maxPlaintext.value) return ReleaseResult.Refused("message is larger than the mesh can carry")

        val me = identityStore.load()
        val myId = Crypto.contactId(me)                       // 32B
        val split = Crypto.splitBundle(rec.peerBundle)         // [mlkemPub, x25519Pub]

        // inner plaintext = sender_contact_id(32) ‖ len ‖ text ‖ zeros — fixed-size (V5): no
        // message-length signal on the wire; recipient learns the claimed sender on open.
        val inner = Crypto.padInner(myId, bytes)
        val sealed = Crypto.seal(split[0], split[1], inner)
        val tag = Crypto.senderTag(Crypto.kAuth(rec.kPair), sealed)  // outer EtM sender-auth
        val bodyWire = sealed + tag
        val creationMs = System.currentTimeMillis()
        val ttlMs = ttl.toMillis().toInt()
        val wire = Crypto.withTtlHeader(creationMs, ttlMs, bodyWire)
        val id = MeshStore.hex(MeshStore.sha256(wire))

        if (!meshStore.add(id, wire, creationMs + ttl.toMillis())) {
            // Accept-then-evict bounced our own release: the buffer is full of younger traffic.
            // Honest refusal beats claiming "Released" for a blob no radio will ever see.
            return ReleaseResult.Refused("the mesh buffer is full — try again in a moment")
        }
        openedIds.add(id)   // I authored it; it is not a relayed-blind carry
        refreshCounts()
        transport?.kick()
        Log.i("PN-CTRL", "SEALED+RELEASED id=${id.take(12)} to=${toContactId.take(12)} len=${wire.size}")
        scope.launch { _activity.emit(LocalEvent.Relayed(Instant.now())) }
        return ReleaseResult.Released(Instant.now())
    }

    /** A complete wire blob arrived from a peer: validate, store, trial-open. Returns true if fresh. */
    private fun onBlobReceived(idHex: String, wire: ByteArray): Boolean {
        val now = System.currentTimeMillis()
        // Validate + store. A validation failure (bad length, id mismatch, ttl out of range, future
        // skew, expired in flight) or a dup/evicted-on-arrival is drop-and-FORGET — the receive path
        // never blacklists (security finding 1 / wire-spec Q44; only a genuine sweep may remember).
        val expiry = admitReceived(meshStore, idHex, wire, now) ?: return false

        // strip TTL header, split the outer tag, trial-open
        val bodyW = wire.copyOfRange(Crypto.TTL_HDR_LEN, wire.size)
        var sealed = bodyW
        var tag: ByteArray? = null
        if (bodyW.size >= Crypto.SENDER_TAG_LEN + Crypto.HEADER_LEN) {
            sealed = bodyW.copyOfRange(0, bodyW.size - Crypto.SENDER_TAG_LEN)
            tag = bodyW.copyOfRange(bodyW.size - Crypto.SENDER_TAG_LEN, bodyW.size)
        }
        val me = identityStore.load()
        val pt = Crypto.open(me, sealed)
        val parts = if (pt != null) Crypto.unpadInner(pt) else null
        if (parts != null) {
            val sid = parts[0]
            val claimedHex = MeshStore.hex(sid)
            val text = String(parts[1], Charsets.UTF_8)
            val rec = contactStore.all().find { it.idHex == claimedHex }
            val verified = rec != null && tag != null &&
                runCatching { Crypto.verifySenderTag(Crypto.kAuth(rec.kPair), sealed, tag) }.getOrDefault(false)
            openedIds.add(idHex)
            val creationMs = Crypto.ttlCreationMs(wire)
            messages[idHex] = Message(
                id = idHex,
                sender = if (verified) Sender.VerifiedContact(claimedHex) else Sender.Unproven,
                body = text,
                receivedAt = Instant.ofEpochMilli(now),
                fadesAt = Instant.ofEpochMilli(expiry),
                openedLocally = false,
            )
            republishInbox()
            Log.i("PN-CTRL", "DECRYPTED id=${idHex.take(12)} verified=$verified")
            scope.launch { _activity.emit(LocalEvent.PickedUp(Instant.now())) }
        } else {
            relayedIds.add(idHex)   // carried, can't read — relayed-blind
            scope.launch { _activity.emit(LocalEvent.Relayed(Instant.now())) }
        }
        refreshCounts()
        return true
    }

    private fun refreshCounts() {
        _carrying.value = relayedIds.size
    }

    private fun republishInbox() {
        _inbox.value = messages.values.sortedByDescending { it.receivedAt }
    }

    override fun wipeMyCopy(messageId: String) {
        messages.remove(messageId)
        openedIds.remove(messageId)
        republishInbox()
    }

    // ---------------- panic ----------------

    override fun panicWipe() {
        wiped = true            // CT-12: set SYNCHRONOUSLY (before the launch) so a racing ceremony
                                // coroutine sees it at once — no Verified/Rejected after NOTHING STORED
        scope.launch(Dispatchers.IO) {
            setPairingMode(false)
            synchronized(lifecycleLock) { transport?.stop(); transport = null }
            meshStore.wipe(); openedIds.clear(); relayedIds.clear(); messages.clear()
            identityStore.panicWipe()      // wrap-key first (H4 contract), then file overwrite+delete
            contactStore.panicWipe()
            pendingIdHex = null
            _contacts.value = emptyList()
            _inbox.value = emptyList()
            _carrying.value = 0
            _nearby.value = 0
            _deviceKey.value = ""          // NOTHING STORED
            _degradedReason.value = null
            _meshState.value = MeshState.PAUSED
            // The order above is the X4 DoD evidence: VAULT wrap-key deleted → identity
            // wiped → contacts wiped → this line. Verified in logcat on hardware.
            Log.w("PN-CTRL", "PANIC COMPLETE — nothing stored (local erase only)")
        }
    }
}
