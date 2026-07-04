import SwiftUI

/// Contacts are made in person, never found in a list (design system §5): Verified /
/// Pending sections, pending "cannot be sent to", and NO presence indicators anywhere.
struct ContactsScreen: View {
    let controller: any MeshController
    var onOpenPairing: () -> Void

    @State private var openContactId: ContactId?

    var body: some View {
        if let id = openContactId {
            ContactDetailScreen(controller: controller, contactId: id, onBack: { openContactId = nil })
        } else {
            list
                #if DEBUG
                // review harness: PN_UI=contact-detail opens the first contact's detail
                .onAppear {
                    if openContactId == nil,
                       ProcessInfo.processInfo.environment["PN_UI"] == "contact-detail" {
                        openContactId = controller.contacts.first?.id
                    }
                }
                #endif
        }
    }

    private var list: some View {
        let verified = controller.contacts.filter { $0.state == .verified }
        let pending = controller.contacts.filter { $0.state == .pending }

        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                if controller.contacts.isEmpty {
                    emptyState
                } else {
                    if !verified.isEmpty {
                        TLabel("Verified — \(verified.count)")
                            .padding(.init(top: 4, leading: 2, bottom: 8, trailing: 0))
                        Faceplate {
                            ForEach(Array(verified.enumerated()), id: \.element.id) { i, contact in
                                if i > 0 { HDivider() }
                                row(contact)
                            }
                        }
                    }
                    if !pending.isEmpty {
                        Spacer().frame(height: 16)
                        TLabel("Pending — \(pending.count) · cannot be sent to", color: Pn.accent)
                            .padding(.init(top: 0, leading: 2, bottom: 8, trailing: 0))
                        Faceplate(borderColor: Pn.accent.opacity(0.25)) {
                            ForEach(Array(pending.enumerated()), id: \.element.id) { i, contact in
                                if i > 0 { HDivider() }
                                row(contact)
                            }
                        }
                    }
                    Spacer().frame(height: 12)
                    TFoot("no online/offline dots — presence doesn't exist here", color: Pn.inkGhost)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
            }
            .padding(.horizontal, 16)
        }
        .background(Pn.bg)
    }

    private var header: some View {
        HStack {
            Text("CONTACTS")
                .font(PnFont.mono(PnFont.Scale.wordmark, .bold))
                .tracking(PnFont.tracking(0.14, at: PnFont.Scale.wordmark))
                .foregroundStyle(Pn.ink)
            Spacer()
            Button(action: onOpenPairing) {
                Text("+ PAIR NEW")
                    .font(PnFont.mono(PnFont.Scale.foot, .medium))
                    .tracking(PnFont.tracking(0.14, at: PnFont.Scale.foot))
                    .foregroundStyle(Pn.accent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .border(Pn.accent.opacity(0.45), width: 1)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    private func row(_ contact: Contact) -> some View {
        // tappable → contact detail (§5); the chevron leads there (CT-10, no longer a dead affordance)
        Button { openContactId = contact.id } label: {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 5) {
                    Text((contact.alias ?? contact.keyChunk).uppercased())
                        .font(PnFont.mono(PnFont.Scale.rowTitle, .medium))
                        .tracking(PnFont.tracking(0.08, at: PnFont.Scale.rowTitle))
                        .foregroundStyle(contact.alias != nil ? Pn.ink : Pn.inkFaint)
                    if contact.state == .verified {
                        TFoot("\(contact.keyChunk) · verified \(contact.verifiedAt.map(PnFormat.mmdd) ?? "—")")
                    } else {
                        TFoot("compare codes in person to finish", color: Pn.accent)
                    }
                }
                Spacer(minLength: 10)
                switch (contact.state, contact.pq) {
                case (.pending, _): TrustBadge(kind: .pending)
                case (.verified, true): TrustBadge(kind: .pq)
                case (.verified, false): TrustBadge(kind: .classical)
                }
                Spacer().frame(width: 12)
                Chevron()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 15)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var emptyState: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: 110)
            Text("NO CONTACTS YET")
                .font(PnFont.mono(PnFont.Scale.emptyTitle, .bold))
                .tracking(PnFont.tracking(0.1, at: PnFont.Scale.emptyTitle))
                .foregroundStyle(Pn.inkDim)
            Spacer().frame(height: 14)
            Text("Contacts aren't found in a list — they're made in person. Meet, both turn on pairing, and compare a short code out loud.")
                .font(PnFont.body(PnFont.Scale.tileProse))
                .foregroundStyle(Pn.inkFaint)
                .lineSpacing(6)
            Spacer().frame(height: 10)
            Text("Nobody can add you remotely. While pairing is off, requests are rejected before you ever see them.")
                .font(PnFont.body(PnFont.Scale.tileProse))
                .foregroundStyle(Pn.inkFaint)
                .lineSpacing(6)
            Spacer().frame(height: 26)
            PnButton("Open pairing", .primary, action: onOpenPairing)
            Spacer().frame(height: 30)
            TFoot("sending stays locked until a contact is verified — by you")
        }
        .frame(maxWidth: .infinity)
    }

}
