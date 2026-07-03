import SwiftUI

struct HomeView: View {
    let controller: any MeshController
    /// I1b: completing the panic hold intentionally goes nowhere — step 2 of the ceremony
    /// (the confirm screen) is an I2 deliverable; nothing destructive rides a single gesture.
    var onPanic: () -> Void = {}

    private struct LogEntry: Identifiable {
        let id = UUID()
        let event: LocalEvent
    }

    @State private var log: [LogEntry] = []
    @State private var batteryPercent: Int?

    var body: some View {
        let state = controller.meshState
        let paused = state == .paused
        let degraded = state == .degraded
        let inactive = paused || degraded   // mesh is not carrying/relaying either way

        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                appRow
                mainFaceplate(state: state, paused: paused, degraded: degraded)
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
        .onAppear {
            UIDevice.current.isBatteryMonitoringEnabled = true
            let level = UIDevice.current.batteryLevel
            batteryPercent = level >= 0 ? Int(level * 100) : nil
        }
    }

    // MARK: rows

    private var appRow: some View {
        HStack(spacing: 5) {
            Text("POLLENEUS")
                .font(PnFont.mono(13, .medium))
                .tracking(PnFont.tracking(0.14, at: 13))
                .foregroundStyle(Pn.ink)
            BlinkSquare(width: 8, height: 13)
            Spacer()
            // settings glyph arrives with the Settings screen (I2) — no dead affordances
        }
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    private func mainFaceplate(state: MeshState, paused: Bool, degraded: Bool) -> some View {
        Faceplate(borderColor: paused ? Pn.accentDim : Pn.line) {
            // mesh tile
            ZStack(alignment: .topTrailing) {
                VStack(alignment: .leading, spacing: 0) {
                    TLabel(paused ? "Mesh · Paused" : "Mesh · Relay",
                           color: paused ? Pn.accent : Pn.inkFaint, live: true)
                    Spacer()
                    StatusWord(statusText(state), color: (paused || degraded) ? Pn.accent : Pn.ink)
                    Spacer().frame(height: 8)
                    TFoot(footText(state), color: Pn.inkFaint)
                }
                .padding(.init(top: 14, leading: 14, bottom: 12, trailing: 14))
                .frame(maxWidth: .infinity, alignment: .leading)

                Radar(
                    // DEGRADED = no radio: don't sweep or imply scanning (V3 honesty).
                    nodes: (paused || degraded) ? 0 : controller.nearbyDevices,
                    sweeping: !paused && !degraded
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
                    value: paused ? "—" : "\(controller.nearbyDevices)",
                    unit: paused ? "" : "devices",
                    caption: nearbyCaption(paused: paused),
                    valueColor: paused ? Pn.inkGhost : Pn.ink
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                Rectangle().fill(Pn.line).frame(width: 1)
                BigNum(
                    value: "\(controller.carryingCount)",
                    unit: "sealed",
                    caption: carryingCaption(paused: paused)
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
                    .font(PnFont.mono(14.5))
                    .tracking(PnFont.tracking(0.1, at: 14.5))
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

    private func nearbyCaption(paused: Bool) -> String {
        if paused { return "not looking while paused" }
        if controller.nearbyDevices == 0 { return "the mesh starts with two" }
        return "varies as phones move"
    }

    private func carryingCaption(paused: Bool) -> String {
        if paused { return "held — not forwarded while paused" }
        if controller.carryingCount == 0 { return "you'll carry for others as they appear" }
        return "unreadable by this phone"
    }

    /// Zero-nearby is the app working, not failing. iOS-variant copy: no pocket promise —
    /// Android's alone tile says "it listens from your pocket", which would overclaim here.
    private var aloneTile: some View {
        VStack(alignment: .leading, spacing: 6) {
            TLabel("Nothing nearby right now")
            (Text("That's normal. The mesh starts with two — keep the app open near other phones and it joins the moment one appears. ")
                + Text("To send your first message, pair with someone in person.")
                    .font(PnFont.body(13, .semibold))
                    .foregroundStyle(Pn.ink))
                .font(PnFont.body(13))
                .foregroundStyle(Pn.inkDim)
                .lineSpacing(6)
        }
        .padding(14)
    }

    /// Paused names its social cost (design system §5) and reads one REAL device signal —
    /// battery (the Simulator reports none; the sentence is omitted, never faked). No stealth
    /// claim anywhere (Q6 wording rule); no Bluetooth-adapter read before I4 — radio truth
    /// arrives only via the contract's DEGRADED.
    private var pausedTile: some View {
        let carrying = controller.carryingCount
        let held = carrying > 0
            ? ", and the \(carrying) you're holding \(carrying == 1 ? "waits" : "wait")"
            : ""
        return VStack(alignment: .leading, spacing: 6) {
            TLabel("What paused means")
            (Text("Messages for you can't arrive\(held). People counting on this phone as a relay lose it.")
                + Text(batteryPercent.map { " Good for saving battery — \($0)% left." } ?? "")
                    .font(PnFont.body(13, .semibold))
                    .foregroundStyle(Pn.ink))
                .font(PnFont.body(13))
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
                    .font(PnFont.mono(9.5))
                    .tracking(PnFont.tracking(0.14, at: 9.5))
                    .foregroundStyle(inactive ? Pn.accent : Pn.inkFaint)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .border(inactive ? Pn.accent.opacity(0.45) : Pn.line, width: 1)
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
            (at, "\(count) message\(count == 1 ? "" : "s") faded (lifetime over)")
        }
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(Self.hhmm(at))
                .font(PnFont.mono(8.5))
                .tracking(PnFont.tracking(0.08, at: 8.5))
                .foregroundStyle(Pn.inkDim)
            TFoot(text, color: Pn.inkFaint)
        }
        .padding(.vertical, 3)
    }

    /// 24h device-clock time (§6 formats) — computed, not DateFormatter (not Sendable under
    /// strict concurrency), and locale-independent by construction.
    private static func hhmm(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }
}
