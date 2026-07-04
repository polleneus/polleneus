import SwiftUI

struct HomeView: View {
    let controller: any MeshController
    var onOpenSettings: () -> Void = {}
    /// Completing the panic hold opens the step-2 confirm ceremony (I2c). A tap does nothing.
    var onPanic: () -> Void = {}

    private struct LogEntry: Identifiable {
        let id = UUID()
        let event: LocalEvent
    }

    @State private var log: [LogEntry] = []

    var body: some View {
        let state = controller.meshState
        let paused = state == .paused
        let degraded = state == .degraded
        let inactive = paused || degraded   // mesh is not carrying/relaying either way

        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                appRow
                mainFaceplate(state: state, paused: paused, degraded: degraded, inactive: inactive)
                Spacer().frame(height: 12)
                pauseStrip(paused: paused, degraded: degraded, inactive: inactive)
                Spacer().frame(height: 12)
                activityFaceplate
                Spacer().frame(height: 16)
                HoldToConfirm(
                    text: "▲ Panic wipe — hold 2s",
                    sub: "local erase only · other phones keep what they carry",
                    onComplete: onPanic
                )
                Spacer().frame(height: 8)
            }
            .padding(.horizontal, 16)
        }
        .background(Pn.bg)
        .task {
            for await event in controller.activity {
                log.insert(LogEntry(event: event), at: 0)
                if log.count > 3 { log.removeLast(log.count - 3) }
            }
        }
    }

    // MARK: rows

    private var appRow: some View {
        HStack(spacing: 5) {
            Text("POLLENEUS")
                .font(PnFont.mono(PnFont.Scale.wordmark, .medium))
                .tracking(PnFont.tracking(0.14, at: PnFont.Scale.wordmark))
                .foregroundStyle(Pn.ink)
            BlinkSquare(width: 8, height: 13)
            Spacer()
            Button(action: onOpenSettings) {
                SettingsGlyph()
                    .padding(4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
        }
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    private func mainFaceplate(state: MeshState, paused: Bool, degraded: Bool, inactive: Bool) -> some View {
        Faceplate(borderColor: inactive ? Pn.accentDim : Pn.line) {
            // mesh tile — DEGRADED never renders as a working state: not in the label, not in
            // the counts, not in the captions (the V3 honesty rule, same as the radar below)
            ZStack(alignment: .topTrailing) {
                VStack(alignment: .leading, spacing: 0) {
                    TLabel(paused ? "Mesh · Paused" : degraded ? "Mesh · No radio" : "Mesh · Relay",
                           color: inactive ? Pn.accent : Pn.inkFaint, live: true)
                    Spacer()
                    StatusWord(statusText(state), color: inactive ? Pn.accent : Pn.ink)
                        // §7 motion: instant swap + a short color settle — no crossfades
                        .animation(.linear(duration: PnMotion.settle), value: state)
                    Spacer().frame(height: 8)
                    TFoot(footText(state), color: Pn.inkFaint)
                }
                .padding(.init(top: 14, leading: 14, bottom: 12, trailing: 14))
                .frame(maxWidth: .infinity, alignment: .leading)

                Radar(
                    // DEGRADED = no radio: don't sweep or imply scanning (V3 honesty).
                    nodes: inactive ? 0 : controller.nearbyDevices,
                    sweeping: !inactive,
                    label: radarLabel(paused: paused, degraded: degraded)
                )
                .frame(width: 112, height: 112)
                .padding(.top, 12)
                .padding(.trailing, 14)
            }
            .frame(height: 150)
            HDivider()

            // nearby / carrying
            HStack(spacing: 0) {
                BigNum(
                    value: inactive ? "—" : "\(controller.nearbyDevices)",
                    unit: inactive ? "" : "devices",
                    caption: nearbyCaption(paused: paused, degraded: degraded),
                    valueColor: inactive ? Pn.inkGhost : Pn.ink
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                Rectangle().fill(Pn.line).frame(width: 1)
                BigNum(
                    value: "\(controller.carryingCount)",
                    unit: "sealed",
                    caption: carryingCaption(paused: paused, degraded: degraded)
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
            }
            .fixedSize(horizontal: false, vertical: true)
            HDivider()

            // device key
            VStack(alignment: .leading, spacing: 8) {
                TLabel("Device key · no account")
                KeyCode(controller.deviceKey.isEmpty ? "— nothing stored —" : controller.deviceKey,
                        color: controller.deviceKey.isEmpty ? Pn.inkGhost : Pn.inkDim)
            }
            .padding(14)
            HDivider()

            // iOS standing tile (§7 addendum) — the foreground-only truth, always present
            VStack(alignment: .leading, spacing: 8) {
                TLabel("While closed")
                Text("relays nothing")
                    .font(PnFont.mono(PnFont.Scale.body))
                    .tracking(PnFont.tracking(0.1, at: PnFont.Scale.body))
                    .foregroundStyle(Pn.ink)
                TFoot("relays nothing for others while the app is closed — your own messages and key stay on this phone")
            }
            .padding(14)

            // honest context tile: alone and paused are states the instrument explains,
            // never error-styles (design system §5)
            if paused {
                HDivider()
                pausedTile
            } else if !degraded && controller.nearbyDevices == 0 {
                HDivider()
                aloneTile
            }
        }
    }

    private func statusText(_ state: MeshState) -> String {
        switch state {
        case .relaying: "Relaying"
        case .listening: "Listening"
        case .paused: "Paused"
        case .degraded:
            switch controller.degradedReason {
            case .permissionMissing: "Permission needed"
            case .bleUnsupported: "Bluetooth unavailable"   // IQ3: neutral copy, Simulator truth
            default: "Bluetooth off"
            }
        }
    }

    private func footText(_ state: MeshState) -> String {
        switch state {
        case .relaying: "store·carry·forward / no servers"
        case .listening: "no servers to reach — only other phones"
        case .paused, .degraded: "not carrying · not receiving · not relaying"
        }
    }

    private func radarLabel(paused: Bool, degraded: Bool) -> String {
        if paused { return "Radar — paused" }
        if degraded { return "Radar — no radio" }
        let nearby = controller.nearbyDevices
        return "Radar — \(nearby) \(nearby == 1 ? "device" : "devices") nearby"
    }

    private func nearbyCaption(paused: Bool, degraded: Bool) -> String {
        if paused { return "not looking while paused" }
        if degraded { return "not looking — no radio" }
        if controller.nearbyDevices == 0 { return "the mesh starts with two" }
        return "varies as phones move"
    }

    private func carryingCaption(paused: Bool, degraded: Bool) -> String {
        if paused { return "held — not forwarded while paused" }
        if degraded { return "held — not forwarded — no radio" }
        if controller.carryingCount == 0 { return "you'll carry for others as they appear" }
        return "unreadable by this phone"
    }

    /// Zero-nearby is the app working, not failing. iOS-variant copy: no pocket promise —
    /// Android's alone tile says "it listens from your pocket", which would overclaim here —
    /// and no instant-join promise either (nothing is measured before I4).
    private var aloneTile: some View {
        VStack(alignment: .leading, spacing: 6) {
            TLabel("Nothing nearby right now")
            (Text("That's normal. The mesh starts with two — keep the app open near other phones and it joins when one appears. ")
                + Text("To send your first message, pair with someone in person.")
                    .font(PnFont.body(PnFont.Scale.tileProse, .semibold))
                    .foregroundStyle(Pn.ink))
                .font(PnFont.body(PnFont.Scale.tileProse))
                .foregroundStyle(Pn.inkDim)
                .lineSpacing(6)
        }
        .padding(14)
    }

    /// Paused names its social cost (design system §5). No stealth claim anywhere (Q6 wording
    /// rule); no Bluetooth-adapter read before I4 — radio truth arrives only via the contract's
    /// DEGRADED. (The Android tile also shows a battery percentage; omitted here — a surfaced
    /// number without an honest caption is a §4 defect, and "good for saving battery" is an
    /// unmeasured claim on this platform. Divergence raised with the I1b PR.)
    private var pausedTile: some View {
        let carrying = controller.carryingCount
        let held = carrying > 0
            ? ", and the \(carrying) you're holding \(carrying == 1 ? "waits" : "wait")"
            : ""
        return VStack(alignment: .leading, spacing: 6) {
            TLabel("What paused means")
            Text("Messages for you can't arrive\(held). People counting on this phone as a relay lose it.")
                .font(PnFont.body(PnFont.Scale.tileProse))
                .foregroundStyle(Pn.inkDim)
                .lineSpacing(6)
        }
        .padding(14)
    }

    private func pauseStrip(paused: Bool, degraded: Bool, inactive: Bool) -> some View {
        Button {
            if inactive { controller.resume() } else { controller.pause() }
        } label: {
            HStack(spacing: 10) {
                ZStack(alignment: inactive ? .leading : .trailing) {
                    Rectangle().strokeBorder(inactive ? Pn.inkGhost : Pn.data, lineWidth: 1)
                    Rectangle().fill(inactive ? Pn.inkGhost : Pn.data)
                        .frame(width: 12, height: 10)
                        .padding(2)
                }
                .frame(width: 30, height: 16)
                Text(stripText(paused: paused, degraded: degraded).uppercased())
                    .font(PnFont.mono(PnFont.Scale.stripLabel))
                    .tracking(PnFont.tracking(0.14, at: PnFont.Scale.stripLabel))
                    .foregroundStyle(inactive ? Pn.accent : Pn.inkFaint)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .border(inactive ? Pn.accent.opacity(0.45) : Pn.line, width: 1)
        // §7 motion: instant swap + a short color settle — no crossfades
        .animation(.linear(duration: PnMotion.settle), value: inactive)
        .accessibilityValue(paused ? "Mesh paused" : degraded ? "Mesh unavailable" : "Mesh active")
    }

    /// DEGRADED must never render as "Mesh active" (the radio is actually down) — it reads as
    /// an "off" toggle whose tap retries, distinct from the human-chosen PAUSED (V3 honesty).
    private func stripText(paused: Bool, degraded: Bool) -> String {
        if paused { return "Mesh paused — tap to resume" }
        if degraded { return "Mesh unavailable — tap to retry" }
        return "Mesh active — tap to pause"
    }

    private var activityFaceplate: some View {
        Faceplate {
            VStack(alignment: .leading, spacing: 8) {
                TLabel("Local activity")
                if log.isEmpty {
                    TFoot("nothing yet — events appear as the mesh works")
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(log) { entry in
                            logLine(entry.event)
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
        }
    }

    private func logLine(_ event: LocalEvent) -> some View {
        let (at, text): (Date, String) = switch event {
        case .relayed(let at, let count):
            (at, "relayed \(count) sealed message\(count == 1 ? "" : "s") onward")
        case .pickedUp(let at, let count):
            (at, "picked up \(count) sealed message\(count == 1 ? "" : "s") nearby")
        case .faded(let at, let count):
            (at, "\(count) sealed message\(count == 1 ? "" : "s") faded (lifetime over)")
        }
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(PnFormat.hhmm(at))
                .font(PnFont.mono(PnFont.Scale.foot))
                .tracking(PnFont.tracking(0.08, at: PnFont.Scale.foot))
                .foregroundStyle(Pn.inkDim)
            TFoot(text, color: Pn.inkFaint)
        }
        .padding(.vertical, 3)
    }
}

/// Instrument sliders — three rails, three offset knobs (mirrors the Android glyph).
private struct SettingsGlyph: View {
    var body: some View {
        Canvas { graphics, size in
            let s = min(size.width, size.height)
            let ys: [CGFloat] = [0.25, 0.5, 0.75]
            let knobX: [CGFloat] = [0.32, 0.68, 0.45]
            for (i, y) in ys.enumerated() {
                var line = Path()
                line.move(to: CGPoint(x: s * 0.08, y: s * y)); line.addLine(to: CGPoint(x: s * 0.92, y: s * y))
                graphics.stroke(line, with: .color(Pn.inkFaint), lineWidth: s * 0.075)
                graphics.fill(Path(ellipseIn: CGRect(x: s * knobX[i] - s * 0.1, y: s * y - s * 0.1,
                                                     width: s * 0.2, height: s * 0.2)),
                              with: .color(Pn.inkDim))
            }
        }
        .frame(width: 18, height: 18)
    }
}
