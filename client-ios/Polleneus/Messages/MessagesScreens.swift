import SwiftUI

/// Resolve a sender to its display label THROUGH the trust store — never a wire-supplied name.
func senderLabel(_ sender: Sender, contacts: [Contact]) -> (who: String, badge: BadgeKind) {
    switch sender {
    case .verifiedContact(let id):
        let contact = contacts.first { $0.id == id }
        return (contact?.alias ?? contact?.keyChunk ?? "verified contact", .verified)
    case .unproven:
        return ("sender unproven", .unverified)
    }
}

/// Inbox + detail (design system §5): rows labeled by trust state, never bare names; unread =
/// orange edge; TTL bar per row; the header states that read receipts do not exist.
struct MessagesScreen: View {
    let controller: any MeshController

    @State private var openMessage: Message?

    init(controller: any MeshController) {
        self.controller = controller
        #if DEBUG
        if ProcessInfo.processInfo.environment["PN_UI"] == "message-detail" {
            _openMessage = State(initialValue: (controller as? MockMeshController)?.inbox.first)
        }
        #endif
    }

    var body: some View {
        if let message = openMessage {
            MessageDetail(
                message: message,
                contacts: controller.contacts,
                onBack: { openMessage = nil },
                onWipe: {
                    controller.wipeMyCopy(id: message.id)
                    openMessage = nil
                }
            )
        } else {
            inbox
        }
    }

    private var inbox: some View {
        let messages = controller.inbox
        let unread = messages.count { !$0.openedLocally }

        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("MESSAGES")
                        .font(PnFont.mono(PnFont.Scale.wordmark, .bold))
                        .tracking(PnFont.tracking(0.14, at: PnFont.Scale.wordmark))
                        .foregroundStyle(Pn.ink)
                    Spacer()
                    if unread > 0 { TLabel("\(unread) new", color: Pn.accent) }
                }
                .padding(.top, 10)
                .padding(.bottom, 12)

                if messages.isEmpty {
                    emptyInbox
                } else {
                    TFoot("sealed for you · no read receipts exist — senders never know")
                        .padding(.init(top: 0, leading: 2, bottom: 10, trailing: 0))
                    Faceplate {
                        ForEach(Array(messages.enumerated()), id: \.element.id) { i, message in
                            if i > 0 { HDivider() }
                            row(message)
                        }
                    }
                    Spacer().frame(height: 16)
                    TFoot("messages fade — nothing is archived here")
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 12)
                }
            }
            .padding(.horizontal, 16)
        }
        .background(Pn.bg)
    }

    private func row(_ message: Message) -> some View {
        let now = Date.now
        let (who, badge) = senderLabel(message.sender, contacts: controller.contacts)
        let unread = !message.openedLocally
        let fraction = Ttl.fadeFraction(receivedAt: message.receivedAt, fadesAt: message.fadesAt, now: now)

        return Button {
            openMessage = message
        } label: {
            HStack(alignment: .top, spacing: 0) {
                if unread {
                    Rectangle().fill(Pn.accent).frame(width: 3, height: 52)
                    Spacer().frame(width: 10)
                }
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        TrustBadge(kind: badge)
                        Spacer().frame(width: 8)
                        Text(who.uppercased())
                            .font(PnFont.mono(PnFont.Scale.button, .medium))
                            .tracking(PnFont.tracking(0.1, at: PnFont.Scale.button))
                            .foregroundStyle(badge == .unverified ? Pn.inkFaint : Pn.ink)
                        Spacer()
                        Text(PnFormat.hhmm(message.receivedAt))
                            .font(PnFont.mono(PnFont.Scale.foot))
                            .tracking(PnFont.tracking(0.08, at: PnFont.Scale.foot))
                            .foregroundStyle(Pn.inkGhost)
                    }
                    Spacer().frame(height: 8)
                    Text(message.body)
                        .font(PnFont.body(PnFont.Scale.tileProse))
                        .foregroundStyle(unread ? Pn.ink : Pn.inkDim)
                        .lineLimit(2)
                        .lineSpacing(4)
                        .multilineTextAlignment(.leading)
                    Spacer().frame(height: 9)
                    TtlBar(
                        fraction: fraction,
                        label: Ttl.fadeLabel(now: now, fadesAt: message.fadesAt),
                        urgent: Ttl.isUrgent(now: now, fadesAt: message.fadesAt)
                    )
                }
            }
            .padding(.init(top: 14, leading: unread ? 13 : 16, bottom: 12, trailing: 14))
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Empty is the system working (§5): nothing is archived, nothing is missing.
    private var emptyInbox: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: 110)
            Text("NOTHING HERE")
                .font(PnFont.mono(PnFont.Scale.emptyTitle, .bold))
                .tracking(PnFont.tracking(0.1, at: PnFont.Scale.emptyTitle))
                .foregroundStyle(Pn.inkDim)
            Spacer().frame(height: 14)
            Text("Sealed messages for you arrive over the mesh and fade after their lifetime. An empty inbox is normal — nothing is archived, nothing is missing.")
                .font(PnFont.body(PnFont.Scale.tileProse))
                .foregroundStyle(Pn.inkFaint)
                .lineSpacing(6)
            Spacer().frame(height: 10)
            Text("No refresh, no sync, no server to check. When something arrives, it's here.")
                .font(PnFont.body(PnFont.Scale.tileProse))
                .foregroundStyle(Pn.inkFaint)
                .lineSpacing(6)
            Spacer().frame(height: 24)
            TFoot("senders are never told when you read — there are no read receipts")
        }
        .frame(maxWidth: .infinity)
    }
}

/* ---------------- message detail ---------------- */

private struct MessageDetail: View {
    let message: Message
    let contacts: [Contact]
    var onBack: () -> Void
    var onWipe: () -> Void

    var body: some View {
        let now = Date.now
        let (who, badge) = senderLabel(message.sender, contacts: contacts)
        let contact: Contact? = {
            if case .verifiedContact(let id) = message.sender {
                return contacts.first { $0.id == id }
            }
            return nil
        }()
        let fraction = Ttl.fadeFraction(receivedAt: message.receivedAt, fadesAt: message.fadesAt, now: now)
        let fadeLabel = Ttl.fadeLabel(now: now, fadesAt: message.fadesAt)

        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    BackChevron(action: onBack)
                    Text("MESSAGE")
                        .font(PnFont.mono(PnFont.Scale.wordmark, .bold))
                        .tracking(PnFont.tracking(0.14, at: PnFont.Scale.wordmark))
                        .foregroundStyle(Pn.ink)
                    Spacer()
                    TrustBadge(kind: badge)
                }
                .padding(.top, 10)
                .padding(.bottom, 12)

                Faceplate {
                    VStack(alignment: .leading, spacing: 0) {
                        TLabel(badge == .verified ? "From · your contact" : "From · unproven sender")
                        Spacer().frame(height: 6)
                        HStack(spacing: 10) {
                            Text(who.uppercased())
                                .font(PnFont.mono(PnFont.Scale.wordmark, .medium))
                                .tracking(PnFont.tracking(0.08, at: PnFont.Scale.wordmark))
                                .foregroundStyle(badge == .unverified ? Pn.inkFaint : Pn.ink)
                            if contact?.pq == true { TrustBadge(kind: .pq) }
                        }
                        Spacer().frame(height: 9)
                        TFoot(
                            badge == .verified
                                ? "signature matched the key you verified in person\(contact?.verifiedAt.map { " on \(PnFormat.mmdd($0))" } ?? "")"
                                : "no key you verified matches — treat with caution"
                        )
                    }
                    .padding(14)
                }

                Text(message.body)
                    .font(PnFont.body(PnFont.Scale.detailBody))
                    .foregroundStyle(Pn.ink)
                    .lineSpacing(8)
                    .padding(.vertical, 20)
                    .padding(.horizontal, 4)

                Faceplate {
                    VStack(alignment: .leading, spacing: 0) {
                        metaRow("Received", "\(PnFormat.hhmm(message.receivedAt)) · this device's clock")
                        HDivider()
                        HStack {
                            TLabel("Fades")
                            Spacer()
                            TtlBar(
                                fraction: fraction,
                                // corrected edge: Android renders "in faded" for an expired
                                // message (its prefix transform misses the edge); flagged, not copied
                                label: fadeLabel == "faded" ? "faded" : "in " + fadeLabel.dropFirst("fades in ".count),
                                urgent: Ttl.isUrgent(now: now, fadesAt: message.fadesAt)
                            )
                        }
                        .padding(.vertical, 9)
                        HDivider()
                        metaRow("Route", "unknown — by design")
                        Spacer().frame(height: 8)
                        TFoot("when it fades, it fades on every phone it reached")
                    }
                    .padding(14)
                }

                Spacer().frame(height: 16)
                // Destructive = hold, anywhere (§4). The Android reference wipes on a tap —
                // spec over reference; raised as CT-13 in the cross-team ledger.
                HoldToConfirm(
                    text: "Wipe my copy — hold 2s",
                    sub: "this phone only · other phones keep what they carry",
                    onComplete: onWipe
                )
                Spacer().frame(height: 14)
            }
            .padding(.horizontal, 16)
        }
        .background(Pn.bg)
    }

    private func metaRow(_ key: String, _ value: String) -> some View {
        HStack {
            TLabel(key)
            Spacer()
            Text(value.uppercased())
                .font(PnFont.mono(PnFont.Scale.label))
                .tracking(PnFont.tracking(0.08, at: PnFont.Scale.label))
                .foregroundStyle(Pn.inkDim)
        }
        .padding(.vertical, 9)
    }
}
