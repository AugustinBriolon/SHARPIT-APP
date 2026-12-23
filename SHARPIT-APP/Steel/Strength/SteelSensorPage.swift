import SwiftUI

/// The heart at the foot of a set, or the way to link one. It alone redraws at each beat.
struct SteelHeartWord: View {
    @ObservedObject var monitor: GuidedHeartRateMonitor
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 7) {
                Image(systemName: monitor.bpm == nil ? "heart" : "heart.fill").font(.system(size: 15))
                if let bpm = monitor.bpm {
                    Text(verbatim: "\(bpm)").monospacedDigit().contentTransition(.numericText())
                } else {
                    Text(monitor.status == .connecting || monitor.status == .scanning ? "Je cherche" : "Ton cœur")
                }
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(monitor.bpm.map { String(localized: "\($0) battements par minute") } ?? String(localized: "Relier une ceinture cardiaque"))
    }
}

/// The heart live: a belt, an armband or a watch that sends it.
struct SteelSensorPage: View {
    @ObservedObject var monitor: GuidedHeartRateMonitor

    private var linked: UUID? { monitor.status == .connected ? GuidedHeartRatePreference.lastPeripheralUUID : nil }

    var body: some View {
        SteelLeaf(small: String(localized: "Ton cœur en direct"), back: String(localized: "La séance")) {
            SteelSentence(title, size: 26).frame(minHeight: 44, alignment: .leading).padding(.top, 8)
            VStack(alignment: .leading, spacing: 0) {
                if linked != nil {
                    HStack(spacing: 14) {
                        SteelKnob(symbol: "heart.fill", heat: 0.72, diameter: 40)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(monitor.peripheralName ?? String(localized: "Capteur")).font(SteelType.font(24, weight: .medium, relativeTo: .title3)).tracking(-0.8)
                            Text(monitor.bpm.map { String(localized: "reliée, \($0) battements") } ?? String(localized: "reliée")).font(SteelType.font(14, relativeTo: .subheadline)).opacity(0.78)
                        }
                        Spacer(minLength: 8)
                        Toggle("Reliée", isOn: Binding(get: { true }, set: { if !$0 { withAnimation(.smooth) { monitor.disconnectAndDisable() } } })).toggleStyle(.steel).labelsHidden()
                    }
                    .frame(minHeight: 84)
                }
                ForEach(monitor.devices.filter { $0.id != linked }) { device in
                    SteelItem(name: device.name, note: String(localized: "vue à l’instant")) {
                        SteelSoftButton(isLinking(device) ? String(localized: "Je relie") : String(localized: "Relier")) { withAnimation(.smooth) { monitor.connect(to: device.id) } }
                            .disabled(monitor.status == .connecting)
                    }
                    .frame(minHeight: 72)
                }
            }
            .padding(.top, 14)
            Text(isBarred ? String(localized: "Autorise Bluetooth pour SharpIt dans Réglages.") : String(localized: "Ta montre peut aussi l’envoyer : active la diffusion du cœur."))
                .font(SteelType.label).lineSpacing(2).opacity(0.82).padding(.top, 22)
        }
        .onAppear { monitor.startScanningForPicker() }
        .onDisappear { monitor.endPickerScan() }
    }

    private var isBarred: Bool { monitor.status == .unauthorized }

    private var title: String {
        switch monitor.status {
        case .unauthorized, .unavailable: String(localized: "Bluetooth est coupé")
        case .connected: String(localized: "Ta ceinture est reliée")
        default: monitor.devices.isEmpty ? String(localized: "Je cherche ta ceinture") : String(localized: "Choisis ta ceinture")
        }
    }

    private func isLinking(_ device: GuidedHeartRateMonitor.Device) -> Bool {
        monitor.status == .connecting && GuidedHeartRatePreference.lastPeripheralUUID == device.id
    }
}
