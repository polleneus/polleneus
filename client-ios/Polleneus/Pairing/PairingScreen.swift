import SwiftUI

/// The security boundary rendered as a ceremony (design brief §5, design system §5).
/// Deliberate rules carried whole: no countdown timer anywhere (time pressure = rushed
/// compares); equal-size match/mismatch; the confirm button carries its own friction line;
/// reject discards keys and persists nothing — serious, not siren; `failed` is a transport
/// hiccup, never an interception alarm.
///
/// Consent semantics: pairing mode broadcasts ONLY while this screen is open — leaving it
/// turns pairing off; requests while off are rejected automatically, before surfacing.
///
/// iOS deltas at I2a (mock-first lab): no BLE permission act — the radio and its
/// Info.plist permission copy arrive at I4 (IQ6 routes those strings through the copy gate).
struct PairingScreen: View {
    let controller: any MeshController
    var onClose: () -> Void

    @State private var ceremony: PairingCeremony
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    init(controller: any MeshController, onClose: @escaping () -> Void) {
        self.controller = controller
        self.onClose = onClose
        #if DEBUG
        _ceremony = State(initialValue: Self.seededFromLaunchEnvironment() ?? PairingCeremony())
        #else
        _ceremony = State(initialValue: PairingCeremony())
        #endif
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                switch ceremony.stage {
                case .searching:
                    searchFound(found: nil)
                case .found(let peerId, let keyChunk):
                    searchFound(found: (peerId, keyChunk))
                case .sas(let code, let peerKey):
                    sasCompare(code: code, peerKey: peerKey)
                case .done(let contact):
                    VerifiedResult(contact: contact) { alias in
                        let trimmed = alias.trimmingCharacters(in: .whitespaces)
                        if !trimmed.isEmpty {
                            controller.setAlias(id: contact.id, alias: trimmed)
                        }
                        onClose()
                    }
                case .rejected:
                    rejectedResult
                case .failed(let reason):
                    failedResult(reason: reason)
                }
            }
            .padding(.horizontal, 16)
        }
        .background(Pn.bg)
        .task {
            controller.setPairingMode(on: true)
            for await event in controller.pairing {
                ceremony.handle(event)
            }
        }
        .onDisappear {
            controller.setPairingMode(on: false)
        }
    }

    private var title: String {
        switch ceremony.stage {
        case .sas: "CONFIRM CODES"
        case .done: "VERIFIED"
        case .rejected: "NOT VERIFIED"
        default: "PAIRING"
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            BackChevron(action: onClose)
            Text(title)
                .font(PnFont.mono(PnFont.Scale.wordmark, .bold))
                .tracking(PnFont.tracking(0.14, at: PnFont.Scale.wordmark))
                .foregroundStyle(Pn.ink)
            Spacer()
        }
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    private func restartCeremony() {
        controller.setPairingMode(on: false)
        controller.setPairingMode(on: true)
        ceremony = PairingCeremony()
    }

    // MARK: act 1 — broadcasting + peer found

    private func searchFound(found: (peerId: PeerId, keyChunk: KeyChunk)?) -> some View {
        // bound to the contract, not hardcoded — this is the IQ10 rationale for pairingMode:
        // the indicator states what the controller reports, never an assumption
        let modeOn = controller.pairingMode
        return VStack(alignment: .leading, spacing: 0) {
            Faceplate {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 10) {
                        ZStack(alignment: modeOn ? .trailing : .leading) {
                            Rectangle().strokeBorder(modeOn ? Pn.data : Pn.inkGhost, lineWidth: 1)
                            Rectangle().fill(modeOn ? Pn.data : Pn.inkGhost)
                                .frame(width: 12, height: 10)
                                .padding(2)
                        }
                        .frame(width: 30, height: 16)
                        TLabel(modeOn ? "Pairing mode — on" : "Pairing mode — off",
                               color: modeOn ? Pn.data : Pn.inkFaint)
                    }
                    TFoot("broadcasting only while this screen is open · requests while off are rejected automatically")
                }
                .padding(14)
            }

            VStack(spacing: 20) {
                Radar(
                    nodes: found != nil ? 1 : 0,
                    sweeping: true,
                    label: found != nil ? "Radar — one device in pairing range"
                                        : "Radar — listening for a nearby device"
                )
                .frame(width: 170, height: 170)
                .padding(.top, 26)
                TLabel(found != nil ? "One device in pairing range" : "Listening for a nearby device…",
                       live: found != nil)
            }
            .frame(maxWidth: .infinity)

            Spacer().frame(height: 18)

            if let found {
                Faceplate {
                    VStack(alignment: .leading, spacing: 0) {
                        TLabel("Device found")
                        Spacer().frame(height: 6)
                        KeyCode(found.keyChunk, color: Pn.ink)
                        Spacer().frame(height: 9)
                        TFoot("stand within a few meters — pairing is a two-person, in-person act")
                    }
                    .padding(14)
                }
                Spacer().frame(height: 14)
                PnButton("Begin key exchange", .primary) {
                    controller.beginExchange(peer: found.peerId)
                }
            }

            Spacer().frame(height: 26)
            TFoot("next: both screens show a code — you'll compare them out loud")
                .frame(maxWidth: .infinity)
                .padding(.bottom, 14)
        }
    }

    // MARK: act 2 — the SAS compare

    private func sasCompare(code: String, peerKey: KeyChunk) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Both screens now show a code. Read it aloud to each other. Confirm only if both codes are exactly the same.")
                .font(PnFont.body(PnFont.Scale.tileProse))
                .foregroundStyle(Pn.inkDim)
                .lineSpacing(6)
                .padding(.top, 4)
                .padding(.bottom, 14)

            Faceplate {
                VStack(spacing: 0) {
                    TLabel("This code · \(peerKey) sees the same one")
                    HStack(spacing: 14) {
                        ForEach(Array(code.split(separator: " ").enumerated()), id: \.offset) { i, group in
                            SasGroup(text: String(group), order: i, reducedMotion: reducedMotion)
                        }
                    }
                    .padding(.top, 22)
                    .padding(.bottom, 16)
                    TFoot("same code on both screens = almost certainly no one in the middle")
                }
                .frame(maxWidth: .infinity)
                .padding(.init(top: 16, leading: 14, bottom: 22, trailing: 14))
            }

            Spacer().frame(height: 22)
            // equal-size match/mismatch is a design-system rule
            HStack(spacing: 10) {
                PnButton("✕ Doesn't match", .outlineDanger, sub: "stop — someone may be interfering") {
                    controller.rejectSasMismatch()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                PnButton("✓ It matches", .primary, sub: "only after reading it aloud") {
                    controller.confirmSasMatch()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .fixedSize(horizontal: false, vertical: true)

            Spacer().frame(height: 20)
            TFoot("no time limit — this check is the whole protection. take your time.")
                .frame(maxWidth: .infinity)
                .padding(.bottom, 14)
        }
    }

    // MARK: act 3b — codes didn't match (serious, not siren)

    private var rejectedResult: some View {
        VStack(alignment: .leading, spacing: 0) {
            Faceplate {
                VStack(spacing: 0) {
                    StateRing(color: Pn.dangerText, cross: true)
                    Spacer().frame(height: 12)
                    StatusWord("Codes didn't match", color: Pn.dangerText, size: PnFont.Scale.statusCompact)
                    Spacer().frame(height: 10)
                    TFoot("the keys were thrown away · nothing was saved", color: Pn.inkFaint)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 30)
                HDivider()
                infoTile(label: "What this can mean",
                         prose: "Sometimes it's a radio glitch. But it is also exactly what an interception looks like — someone standing between your two phones.")
                HDivider()
                infoTile(label: "What to do",
                         prose: "Move somewhere else and try again. If it fails twice, take it seriously — talk in person, not over the mesh.")
            }
            Spacer().frame(height: 16)
            HStack(spacing: 10) {
                PnButton("Done", .plain, action: onClose)
                PnButton("Try again", .outlineData, action: restartCeremony)
            }
            Spacer().frame(height: 14)
        }
    }

    // MARK: transport failure — a hiccup, not an alarm

    private func failedResult(reason: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Faceplate {
                VStack(spacing: 0) {
                    StateRing(color: Pn.inkFaint, cross: true)
                    Spacer().frame(height: 12)
                    StatusWord("Couldn't connect", color: Pn.inkDim, size: PnFont.Scale.statusCompact)
                    Spacer().frame(height: 10)
                    TFoot("a bluetooth hiccup — not a security problem", color: Pn.inkFaint)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 30)
                HDivider()
                infoTile(label: "What happened",
                         prose: reason.prefix(1).uppercased() + String(reason.dropFirst()) + ". Keep both phones close, Bluetooth on, and try again.")
            }
            Spacer().frame(height: 16)
            HStack(spacing: 10) {
                PnButton("Done", .plain, action: onClose)
                PnButton("Try again", .outlineData, action: restartCeremony)
            }
            Spacer().frame(height: 14)
        }
    }

    private func infoTile(label: String, prose: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            TLabel(label)
            Text(prose)
                .font(PnFont.body(PnFont.Scale.tileProse))
                .foregroundStyle(Pn.inkDim)
                .lineSpacing(6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
    }

    #if DEBUG
    /// Screenshot/review harness: PN_PAIRING_STAGE ∈ {found, sas, verified, rejected, failed}.
    private static func seededFromLaunchEnvironment() -> PairingCeremony? {
        switch ProcessInfo.processInfo.environment["PN_PAIRING_STAGE"] {
        case "found":
            PairingCeremony(seededStage: .found(peerId: "p1", keyChunk: "R4TN-88KV-2Q1P"))
        case "sas":
            PairingCeremony(seededStage: .sas(code: "417 902", peerKey: "R4TN-88KV-2Q1P"))
        case "verified":
            PairingCeremony(seededStage: .done(Contact(
                id: "c5", keyChunk: "R4TN-88KV-2Q1P", alias: nil, pq: true,
                state: .verified, verifiedAt: .now)))
        case "rejected":
            PairingCeremony(seededStage: .rejected)
        case "failed":
            PairingCeremony(seededStage: .failed(reason: "link dropped mid-exchange"))
        default:
            nil
        }
    }
    #endif
}

/// One SAS digit group with the §7 stagger: groups reveal 120 ms apart, one ease-out, so both
/// people read in the same grouped rhythm. Reduced motion: everything appears instantly.
private struct SasGroup: View {
    let text: String
    let order: Int
    let reducedMotion: Bool

    @State private var revealed = false

    var body: some View {
        VStack(spacing: 9) {
            Text(text)
                .font(PnFont.mono(PnFont.Scale.sas, .light))
                .tracking(PnFont.tracking(0.06, at: PnFont.Scale.sas))
                .foregroundStyle(Pn.ink)
                .lineLimit(1)
                .fixedSize()
            Rectangle().fill(Pn.data).frame(width: 76, height: 2)
        }
        .opacity(revealed ? 1 : 0)
        .onAppear {
            if reducedMotion {
                revealed = true
            } else {
                withAnimation(.easeOut(duration: PnMotion.reveal).delay(Double(order) * PnMotion.settle)) {
                    revealed = true
                }
            }
        }
    }
}

/// Act 3a as its own view — it owns the alias field state.
private struct VerifiedResult: View {
    let contact: Contact
    var onDone: (String) -> Void

    @State private var alias = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Faceplate {
                VStack(spacing: 0) {
                    StateRing(color: Pn.data, cross: false)
                    Spacer().frame(height: 12)
                    StatusWord("Verified — by you", color: Pn.data, size: PnFont.Scale.statusCompact)
                    Spacer().frame(height: 10)
                    TFoot("\(contact.keyChunk) · \(contact.pq ? "post-quantum exchange" : "classical exchange")",
                          color: Pn.inkFaint)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 30)
                HDivider()
                VStack(alignment: .leading, spacing: 6) {
                    TLabel("What \"verified\" means")
                    Text("You compared the codes in person. The app can't do that check for you — this mark means you did it.")
                        .font(PnFont.body(PnFont.Scale.tileProse))
                        .foregroundStyle(Pn.inkDim)
                        .lineSpacing(6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                HDivider()
                VStack(alignment: .leading, spacing: 0) {
                    TLabel("Name them on this phone")
                    Spacer().frame(height: 8)
                    TextField("", text: $alias)
                        .textFieldStyle(.plain)
                        .font(PnFont.mono(PnFont.Scale.tileProse))
                        .foregroundStyle(Pn.ink)
                        .tint(Pn.data)
                        .padding(12)
                        .background(Pn.panel2)
                        .border(Pn.line, width: 1)
                    Spacer().frame(height: 9)
                    TFoot("only you see this name — it never travels with a message")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
            }
            Spacer().frame(height: 16)
            PnButton("Done — sending unlocked", .primary) { onDone(alias) }
            Spacer().frame(height: 14)
        }
    }
}
