import SwiftUI

/// Compose (design system §5): verified-recipient-only picker (fail-closed with the reason
/// inline — §4), byte counter read from the contract (never hardcoded), lifetime chips with
/// the honest caption, release button that promises nothing beyond release.
struct ComposeScreen: View {
    let controller: any MeshController
    let prefs: Prefs
    var onClose: () -> Void

    @State private var recipientId: ContactId?
    @State private var body_: String = ""
    @State private var ttlIndex: Int
    @State private var released: ReleaseResult?
    @State private var refusal: String?

    init(controller: any MeshController, prefs: Prefs, onClose: @escaping () -> Void) {
        self.controller = controller
        self.prefs = prefs
        self.onClose = onClose
        let verified = controller.contacts.filter { $0.state == .verified }
        _recipientId = State(initialValue: verified.first?.id)
        _ttlIndex = State(initialValue: prefs.defaultTtlIndex)   // the settings-set default
        #if DEBUG
        // review harness: PN_COMPOSE_STATE ∈ {overcap, released}
        switch ProcessInfo.processInfo.environment["PN_COMPOSE_STATE"] {
        case "overcap":
            _body_ = State(initialValue: String(repeating: "over the cap. ", count: 25))
        case "released":
            _released = State(initialValue: .released(at: .now))
        default:
            break
        }
        #endif
    }

    var body: some View {
        if released != nil {
            ReleasedScreen(
                recipient: controller.contacts.first { $0.id == recipientId },
                ttlLabel: Ttl.choices[ttlIndex].label,
                onDone: onClose
            )
        } else {
            composer
        }
    }

    private var composer: some View {
        let verified = controller.contacts.filter { $0.state == .verified }
        let maxBytes = controller.maxPlaintextBytes
        let bytes = body_.utf8.count
        let canSend = recipientId != nil && !body_.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && bytes <= maxBytes

        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    BackChevron(action: onClose)
                    Text("NEW MESSAGE")
                        .font(PnFont.mono(PnFont.Scale.wordmark, .bold))
                        .tracking(PnFont.tracking(0.14, at: PnFont.Scale.wordmark))
                        .foregroundStyle(Pn.ink)
                    Spacer()
                }
                .padding(.top, 10)
                .padding(.bottom, 12)

                Faceplate {
                    // recipient — fail-closed: only verified contacts are selectable
                    VStack(alignment: .leading, spacing: 0) {
                        TLabel("To")
                        Spacer().frame(height: 8)
                        if verified.isEmpty {
                            Text("No verified contacts yet.")
                                .font(PnFont.mono(PnFont.Scale.holdTitle))
                                .foregroundStyle(Pn.inkFaint)
                        } else {
                            ForEach(verified) { contact in
                                recipientChip(contact, selected: contact.id == recipientId)
                            }
                        }
                        Spacer().frame(height: 3)
                        TFoot("only contacts you verified in person can be chosen")
                    }
                    .padding(14)
                    HDivider()
                    // body
                    VStack(alignment: .leading, spacing: 0) {
                        TLabel("Message")
                        Spacer().frame(height: 8)
                        ZStack(alignment: .topLeading) {
                            if body_.isEmpty {
                                Text("Write your message…")
                                    .font(PnFont.body(PnFont.Scale.body))
                                    .foregroundStyle(Pn.inkGhost)
                                    .padding(12)
                            }
                            TextEditor(text: $body_)
                                .font(PnFont.body(PnFont.Scale.body))
                                .foregroundStyle(Pn.ink)
                                .tint(Pn.data)
                                .scrollContentBackground(.hidden)
                                .frame(minHeight: 120)
                                .padding(4)
                        }
                        .background(Pn.panel2)
                        .border(Pn.line, width: 1)
                        .onChange(of: body_) { refusal = nil }
                        Spacer().frame(height: 8)
                        TFoot("\(bytes) / \(maxBytes) bytes", color: bytes > maxBytes ? Pn.accent : Pn.inkGhost)
                    }
                    .padding(14)
                    HDivider()
                    // lifetime
                    VStack(alignment: .leading, spacing: 0) {
                        TLabel("Lifetime — how long it exists, anywhere")
                        Spacer().frame(height: 10)
                        HStack(spacing: 0) {
                            ForEach(Array(Ttl.choices.enumerated()), id: \.offset) { i, choice in
                                let selected = i == ttlIndex
                                Button {
                                    ttlIndex = i
                                } label: {
                                    Text(choice.label.uppercased())
                                        .font(PnFont.mono(PnFont.Scale.stripLabel))
                                        .tracking(PnFont.tracking(0.1, at: PnFont.Scale.stripLabel))
                                        .foregroundStyle(selected ? Pn.data : Pn.inkFaint)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 9)
                                        .background(selected ? Pn.dataDim : .clear)
                                        .border(selected ? Pn.data.opacity(0.55) : Pn.line, width: 1)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        Spacer().frame(height: 9)
                        TFoot("after this it fades on every phone it reached — yours and theirs")
                    }
                    .padding(14)
                }

                if let refusal {
                    Spacer().frame(height: 12)
                    Text(refusal)
                        .font(PnFont.mono(PnFont.Scale.unit))
                        .tracking(PnFont.tracking(0.05, at: PnFont.Scale.unit))
                        .foregroundStyle(Pn.accent)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Pn.accentDim)
                        .border(Pn.accent.opacity(0.4), width: 1)
                }

                Spacer().frame(height: 16)
                if canSend {
                    PnButton("Seal & release to mesh", .primary,
                             sub: "no delivery promise — it spreads phone to phone") {
                        release()
                    }
                } else {
                    // fail-closed rendering (§4): disabled + the reason inline, never silently missing
                    VStack(spacing: 5) {
                        Text("SEAL & RELEASE")
                            .font(PnFont.mono(PnFont.Scale.button, .bold))
                            .tracking(PnFont.tracking(0.14, at: PnFont.Scale.button))
                            .foregroundStyle(Pn.inkGhost)
                        TFoot(
                            recipientId == nil
                                ? "verify a contact in person first — pairing"
                                : body_.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                    ? "write a message"
                                    : "message is larger than the mesh can carry",
                            color: Pn.inkFaint
                        )
                    }
                    .frame(maxWidth: .infinity)
                    .padding(14)
                    .background(Hatch(lineColor: Pn.panel))
                    .border(Pn.line, width: 1)
                }
                Spacer().frame(height: 14)
            }
            .padding(.horizontal, 16)
        }
        .background(Pn.bg)
    }

    private func release() {
        guard let recipientId else { return }
        let body = Data(body_.utf8)
        let ttl = Ttl.choices[ttlIndex].duration
        Task {
            switch await controller.send(to: recipientId, body: body, ttl: ttl) {
            case .released(let at):
                released = .released(at: at)
            case .refused(let reason):
                refusal = reason
            }
        }
    }

    private func recipientChip(_ contact: Contact, selected: Bool) -> some View {
        VStack(spacing: 6) {
            Button {
                recipientId = contact.id
            } label: {
                HStack {
                    Text((contact.alias ?? contact.keyChunk).uppercased())
                        .font(PnFont.mono(PnFont.Scale.holdTitle, .medium))
                        .tracking(PnFont.tracking(0.08, at: PnFont.Scale.holdTitle))
                        .foregroundStyle(Pn.ink)
                    Spacer()
                    TrustBadge(kind: .verified)
                    if contact.pq {
                        Spacer().frame(width: 6)
                        TrustBadge(kind: .pq)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(selected ? Pn.dataDim : .clear)
                .border(selected ? Pn.data.opacity(0.55) : Pn.line, width: 1)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Spacer().frame(height: 0)
        }
        .padding(.bottom, 6)
    }
}

/* ---------------- released state (§5 post-send: released, never sent/delivered) ---------------- */

private struct ReleasedScreen: View {
    let recipient: Contact?
    let ttlLabel: String
    var onDone: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("RELEASED")
                    .font(PnFont.mono(PnFont.Scale.wordmark, .bold))
                    .tracking(PnFont.tracking(0.14, at: PnFont.Scale.wordmark))
                    .foregroundStyle(Pn.ink)
                    .padding(.top, 10)
                    .padding(.bottom, 12)

                Faceplate {
                    VStack(spacing: 0) {
                        Radar(nodes: 0, sweeping: true, label: "Radar — the mesh around this phone")
                            .frame(width: 130, height: 130)
                        Spacer().frame(height: 20)
                        StatusWord("Released to mesh", color: Pn.data, size: PnFont.Scale.statusCompact)
                        Spacer().frame(height: 10)
                        TFoot("sealed for \(recipient?.alias ?? recipient?.keyChunk ?? "your contact") · fades in \(ttlLabel)",
                              color: Pn.inkFaint)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 30)
                    HDivider()
                    VStack(alignment: .leading, spacing: 6) {
                        TLabel("What happens now")
                        Text("It spreads phone to phone toward your contact. You won't be told when — or if — it arrives. Nobody is. That's the design, not a failure.")
                            .font(PnFont.body(PnFont.Scale.tileProse))
                            .foregroundStyle(Pn.inkDim)
                            .lineSpacing(6)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                }
                Spacer().frame(height: 16)
                PnButton("Done", .outlineData, action: onDone)
                Spacer().frame(height: 14)
            }
            .padding(.horizontal, 16)
        }
        .background(Pn.bg)
    }
}
