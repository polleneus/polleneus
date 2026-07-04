import SwiftUI

/// Contact detail (design system §5, CT-10 shared design) — reached by tapping a contacts row;
/// the row chevron leads here. The ONLY surface that reaches `setAlias` (rename, local-only) and
/// `forget` (destructive hold, never a tap). No presence/online state — none exists.
///
/// Takes a `contactId` and reads live from the controller (mirrors the Android reference): if the
/// contact vanishes — just forgotten, or a panic wipe — it falls back to the list.
struct ContactDetailScreen: View {
    let controller: any MeshController
    let contactId: ContactId
    var onBack: () -> Void

    @State private var alias: String = ""
    @State private var loadedFor: ContactId?

    private var contact: Contact? { controller.contacts.first { $0.id == contactId } }

    var body: some View {
        Group {
            if let contact {
                detail(contact)
            } else {
                // contact gone (forgotten / wiped) — bounce back to the list
                Color.clear.onAppear { onBack() }
            }
        }
        .background(Pn.bg)
    }

    private func detail(_ contact: Contact) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    BackChevron(action: onBack)
                    Text("CONTACT")
                        .font(PnFont.mono(PnFont.Scale.wordmark, .bold))
                        .tracking(PnFont.tracking(0.14, at: PnFont.Scale.wordmark))
                        .foregroundStyle(Pn.ink)
                    Spacer()
                    TrustBadge(kind: contact.state == .pending ? .pending : (contact.pq ? .pq : .classical))
                }
                .padding(.top, 10)
                .padding(.bottom, 14)

                // identity faceplate: name · key chunk · trust line
                Faceplate {
                    VStack(alignment: .leading, spacing: 0) {
                        Text((contact.alias ?? contact.keyChunk).uppercased())
                            .font(PnFont.mono(PnFont.Scale.emptyTitle, .bold))
                            .tracking(PnFont.tracking(0.08, at: PnFont.Scale.emptyTitle))
                            .foregroundStyle(contact.alias != nil ? Pn.ink : Pn.inkFaint)
                        Spacer().frame(height: 10)
                        TLabel("Key")
                        Spacer().frame(height: 4)
                        KeyCode(contact.keyChunk, color: Pn.ink)
                        Spacer().frame(height: 10)
                        if contact.state == .verified {
                            TFoot("you compared codes in person on \(contact.verifiedAt.map(PnFormat.mmdd) ?? "—")")
                        } else {
                            TFoot("compare codes in person to finish — cannot be sent to", color: Pn.accent)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                }

                Spacer().frame(height: 20)

                // rename (local-only)
                TLabel("Alias — this phone only")
                Spacer().frame(height: 8)
                TextField("name this contact…", text: $alias)
                    .textFieldStyle(.plain)
                    .font(PnFont.mono(PnFont.Scale.tileProse))
                    .foregroundStyle(Pn.ink)
                    .tint(Pn.accent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .border(Pn.line, width: 1)
                Spacer().frame(height: 8)
                HStack {
                    TFoot("an alias never travels with a message")
                    Spacer()
                    let dirty = alias.trimmingCharacters(in: .whitespaces) != (contact.alias ?? "")
                    Button {
                        controller.setAlias(id: contactId, alias: alias.trimmingCharacters(in: .whitespaces))
                    } label: {
                        Text("SAVE")
                            .font(PnFont.mono(PnFont.Scale.label, .medium))
                            .tracking(PnFont.tracking(0.16, at: PnFont.Scale.label))
                            .foregroundStyle(dirty ? Pn.accent : Pn.inkGhost)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .border(dirty ? Pn.accent.opacity(0.5) : Pn.line, width: 1)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!dirty)
                }

                Spacer().frame(height: 28)
                HDivider()
                Spacer().frame(height: 20)

                // forget (destructive: hold, never a tap)
                HoldToConfirm(text: "Forget this contact — hold 2s",
                              sub: "copies other phones already carry fade on their own timers — forgetting is this device only") {
                    controller.forget(id: contactId)
                    onBack()
                }
                Spacer().frame(height: 14)
            }
            .padding(.horizontal, 16)
        }
        .onAppear {
            // seed the field once per contact (not on every contacts-array change)
            if loadedFor != contactId {
                alias = contact.alias ?? ""
                loadedFor = contactId
            }
        }
    }
}
