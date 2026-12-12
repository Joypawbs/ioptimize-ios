import Network
import SwiftUI

/// Estado de la conexión con NWPathMonitor. Solo lee lo que iOS ya sabe de la red actual:
/// no manda nada ni hace pruebas de velocidad (eso es la prueba de internet, aparte y opcional).
@MainActor
@Observable
final class NetworkStatus {
    enum Kind { case wifi, cellular, wired, other, none }

    private(set) var kind: Kind = .none
    private(set) var isExpensive = false
    private(set) var isConstrained = false
    private(set) var known = false

    private var monitor: NWPathMonitor?

    func start() {
        guard monitor == nil else { return }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let kind: Kind = path.status != .satisfied ? .none
                : path.usesInterfaceType(.wifi) ? .wifi
                : path.usesInterfaceType(.cellular) ? .cellular
                : path.usesInterfaceType(.wiredEthernet) ? .wired : .other
            let expensive = path.isExpensive, constrained = path.isConstrained
            Task { @MainActor in
                self?.kind = kind
                self?.isExpensive = expensive
                self?.isConstrained = constrained
                self?.known = true
            }
        }
        monitor.start(queue: DispatchQueue(label: "red"))
        self.monitor = monitor
    }

    func stop() {
        monitor?.cancel()
        monitor = nil
    }

    var kindLabel: String {
        switch kind {
        case .wifi: "Wi-Fi"
        case .cellular: String(localized: "Datos móviles")
        case .wired: String(localized: "Cable")
        case .other: String(localized: "Otra conexión")
        case .none: String(localized: "Sin conexión")
        }
    }

    var icon: String {
        switch kind {
        case .wifi: "wifi"
        case .cellular: "antenna.radiowaves.left.and.right"
        case .wired: "cable.connector"
        case .other: "network"
        case .none: "wifi.slash"
        }
    }
}

/// Tarjeta de red en Hoy.
struct NetworkCard: View {
    @State private var network = NetworkStatus()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Red", systemImage: network.icon).font(.headline)
            if network.known {
                StatRow(label: "Conexión", value: network.kindLabel, icon: network.icon)
                StatRow(label: "Red costosa", value: network.isExpensive ? String(localized: "Sí") : String(localized: "No"), icon: "dollarsign.circle")
                StatRow(label: "Modo de datos reducidos", value: network.isConstrained ? String(localized: "Activado") : String(localized: "Desactivado"), icon: "arrow.down.circle")
                if network.isConstrained {
                    Text("Con datos reducidos iOS pausa descargas y actualizaciones en segundo plano: es normal que algunas cosas tarden.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } else {
                ProgressView().accessibilityLabel(Text("Leyendo la red"))
            }
            NavigationLink { InternetTestView() } label: {
                Label("Prueba de internet (opcional)", systemImage: "speedometer")
                    .frame(maxWidth: .infinity).padding(.vertical, 4)
            }
            .buttonStyle(.glass)
        }
        .glassCard(tint: .blue)
        .onAppear { network.start() }
        .onDisappear { network.stop() }
    }
}
