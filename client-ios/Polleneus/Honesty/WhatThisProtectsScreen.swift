import SwiftUI

/// The canonical B3 wording (design system §5): 3 protected / 4 not-protected rows + the north
/// star, quoted not paraphrased. iOS adds one not-protected row (§7): this phone is a visitor to
/// the mesh, not a pillar. One tap from settings, never buried.
struct WhatThisProtectsScreen: View {
    var onBack: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    BackChevron(action: onBack)
                    Text("WHAT THIS PROTECTS")
                        .font(PnFont.mono(PnFont.Scale.wordmark, .bold))
                        .tracking(PnFont.tracking(0.14, at: PnFont.Scale.wordmark))
                        .foregroundStyle(Pn.ink)
                    Spacer()
                }
                .padding(.top, 10)
                .padding(.bottom, 12)

                NorthStar()

                TLabel("Protected", color: Pn.data)
                    .padding(.init(top: 14, leading: 2, bottom: 8, trailing: 0))
                Faceplate {
                    DealRow(sealed: true, title: "What a message says",
                            bodyText: "Sealed end-to-end. Carriers, relays, and observers can't read it.")
                    HDivider()
                    DealRow(sealed: true, title: "Who a message is for",
                            bodyText: "Everyone nearby gets a copy — holding one proves nothing about you.")
                    HDivider()
                    DealRow(sealed: true, title: "Who a message is from — for others",
                            bodyText: "No sender name travels with it. Only a contact who verified you can prove it's you.")
                }

                TLabel("Not protected — plan around these", color: Pn.accent)
                    .padding(.init(top: 16, leading: 2, bottom: 8, trailing: 0))
                Faceplate {
                    DealRow(sealed: false, title: "That this phone is on the mesh",
                            bodyText: "Radio is visible. Running the app is detectable. No setting changes this.")
                    HDivider()
                    DealRow(sealed: false, title: "A sending habit, over time",
                            bodyText: "A watched person who transmits often can eventually be identified. True for every mesh tool.")
                    HDivider()
                    DealRow(sealed: false, title: "Copies you didn't wipe",
                            bodyText: "Deletion is local. Other phones' copies fade only on their timers; screenshots never fade.")
                    HDivider()
                    DealRow(sealed: false, title: "Delivery",
                            bodyText: "Best-effort, phone to phone. It may be slow. It may never arrive. Nobody is told either way.")
                    HDivider()
                    // §7 iOS row (signed off at I0)
                    DealRow(sealed: false, title: "This phone is a visitor, not a pillar",
                            bodyText: "This phone participates only while the app is open — it is a visitor to the mesh, not a pillar of it. When it joins is visible to anyone watching the radio.")
                }

                Spacer().frame(height: 16)
                TFoot("reachable any time: settings → what this protects")
                    .frame(maxWidth: .infinity)
                Spacer().frame(height: 14)
            }
            .padding(.horizontal, 16)
        }
        .background(Pn.bg)
    }
}
