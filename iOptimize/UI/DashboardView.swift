import SwiftUI
import UIKit

enum MetricKind: String, Hashable, CaseIterable {
    case cpu, gpu, battery, memory

    var title: String {
        switch self {
        case .cpu: "CPU"
        case .gpu: "GPU"
        case .battery: String(localized: "Batería")
        case .memory: String(localized: "Memoria")
        }
    }

    var icon: String {
        switch self {
        case .cpu: "cpu"
        case .gpu: "square.stack.3d.up.fill"
        case .battery: "battery.75percent"
        case .memory: "memorychip"
        }
    }

    var tint: Color {
        switch self {
        case .cpu: Theme.cpu
        case .gpu: Theme.gpu
        case .battery: Theme.battery
        case .memory: Theme.memory
        }
    }
}

struct DashboardView: View {
    @Environment(Monitor.self) private var monitor
    @Namespace private var zoom
    private let model = modelIdentifier()

    @Environment(\.dynamicTypeSize) private var typeSize

    /// Con letra de accesibilidad las tarjetas van de a una por fila para que quepa el texto.
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 14), count: typeSize.isAccessibilitySize ? 1 : 2)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    HealthScoreCard(score: Advisor.healthScore(for: monitor))
                    AnomalyCard()
                    // Un solo contenedor para todas las tarjetas: SwiftUI dibuja el cristal en
                    // una pasada (menos trabajo de GPU) y las formas se funden al acercarse.
                    GlassEffectContainer(spacing: 14) {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(MetricKind.allCases, id: \.self) { kind in
                                NavigationLink(value: kind) {
                                    MetricCard(kind: kind)
                                        .matchedTransitionSource(id: kind, in: zoom)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    uptimeCard
                    storageCard
                    NetworkCard()
                    deviceCard
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .background { AppBackground() }
            .navigationTitle("iOptimize")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink { HistoryView() } label: {
                        Label("Historial", systemImage: "clock.arrow.circlepath")
                    }
                }
            }
            .navigationDestination(for: MetricKind.self) { kind in
                MetricDetailView(kind: kind)
                    .navigationTransition(.zoom(sourceID: kind, in: zoom))
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Spacer()
            let thermal = monitor.battery.thermal
            Label(thermal.label, systemImage: "thermometer.medium")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14).padding(.vertical, 8)
                .adaptiveGlass(tint: thermalTint(thermal))
                .accessibilityLabel("Temperatura: \(thermal.label)")
        }
    }

    private var uptimeCard: some View {
        HStack(spacing: 14) {
            Image(systemName: "power.circle.fill")
                .font(.title)
                .foregroundStyle(monitor.uptime >= 7 * 86_400 ? Color.orange : Color.teal)
            VStack(alignment: .leading, spacing: 2) {
                Text("Sin reiniciar").font(.headline)
                Text("Desde el último encendido").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(Fmt.uptime(monitor.uptime))
                .font(.title3.weight(.bold)).monospacedDigit()
                .contentTransition(.numericText())
        }
        .glassCard()
        .accessibilityElement(children: .combine)
    }

    /// Ficha fija del dispositivo: no cambia mientras la app está abierta.
    private var deviceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Este iPhone", systemImage: "iphone").font(.headline)
            StatRow(label: "Modelo", value: model, icon: "number")
            StatRow(label: "Chip", value: monitor.gpu?.name ?? Fmt.unavailable, icon: "cpu")
            StatRow(label: "Sistema", value: "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)", icon: "apple.logo")
            StatRow(label: "Espacio total", value: monitor.storage.map { Fmt.bytes(UInt64(max($0.total, 0))) } ?? Fmt.unavailable, icon: "internaldrive")
        }
        .glassCard()
    }

    private var storageCard: some View {
        let storage = monitor.storage
        return VStack(alignment: .leading, spacing: 10) {
            Label("Almacenamiento", systemImage: "internaldrive").font(.headline)
            if let storage {
                ProgressView(value: 1 - storage.freeFraction)
                    .tint(storage.freeFraction < 0.12 ? Color.orange : Color.teal)
                Text("\(Fmt.bytes(UInt64(max(storage.available, 0)))) libres de \(Fmt.bytes(UInt64(max(storage.total, 0))))")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("No disponible").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .glassCard()
    }
}

func thermalTint(_ state: ProcessInfo.ThermalState) -> Color {
    switch state {
    case .nominal: Theme.temperature
    case .fair: Theme.temperature
    case .serious: .orange
    default: .red
    }
}

/// Tarjeta del panel: anillo + valor + mini gráfica.
struct MetricCard: View {
    @Environment(Monitor.self) private var monitor
    let kind: MetricKind
    @ScaledMetric(relativeTo: .title2) private var ringSize: CGFloat = 52

    private var ringLabel: LocalizedStringKey {
        switch kind {
        case .cpu: "Uso de CPU"
        case .gpu: "Cuadros por segundo respecto al máximo"
        case .battery: "Nivel de batería"
        case .memory: "Memoria en uso"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(kind.title, systemImage: kind.icon).font(.headline)
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
            }
            HStack(spacing: 12) {
                RingGauge(value: fraction, tint: kind.tint, label: ringLabel)
                    .frame(width: ringSize, height: ringSize)
                VStack(alignment: .leading, spacing: 2) {
                    Text(value)
                        .font(.title2.weight(.bold)).monospacedDigit()
                        .contentTransition(.numericText())
                        .minimumScaleFactor(0.6).lineLimit(1)
                    Text(caption).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            Sparkline(samples: history, tint: kind.tint, label: "Historial de \(kind.title)")
                .frame(height: 34)
                .opacity(kind == .gpu ? 0 : 1)
                .accessibilityHidden(kind == .gpu)
        }
        .glassCard(tint: kind.tint, interactive: true)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Abre el detalle de \(kind.title)")
    }

    private var fraction: Double? {
        switch kind {
        case .cpu: monitor.cpu.map { $0.total / 100 }
        case .memory: monitor.memory?.fraction
        case .battery: monitor.battery.level
        // Anillo = cuadros por segundo respecto al máximo, solo si se están midiendo.
        case .gpu: monitor.frameRate.map { $0 / monitor.maxFrameRate }
        }
    }

    private var value: String {
        switch kind {
        case .cpu: monitor.cpu.map { Fmt.percent($0.total) } ?? "…"
        case .memory: Fmt.percent(monitor.memory.map { $0.fraction * 100 })
        case .battery: monitor.battery.level.map { Fmt.percent($0 * 100) } ?? "—"
        // La interfaz la dibuja iOS fuera de la app, así que su memoria de GPU suele ser 0:
        // en la tarjeta se muestra la prueba de rendimiento, que sí dice algo útil.
        case .gpu: monitor.hasGPU ? (monitor.benchmark.map { String(format: "%.0f Mop/s", $0.mops) } ?? String(localized: "Medir")) : "—"
        }
    }

    private var caption: String {
        switch kind {
        case .cpu: monitor.cpu == nil ? String(localized: "Midiendo…") : String(localized: "\(monitor.cpu?.cores.count ?? 0) núcleos")
        case .memory: monitor.memory.map { String(localized: "de \(Fmt.bytes($0.total))") } ?? Fmt.unavailable
        case .battery: monitor.battery.level == nil ? Fmt.unavailable : monitor.battery.state.label
        case .gpu: monitor.gpu?.family ?? Fmt.unavailable
        }
    }

    private var history: [Sample] {
        switch kind {
        case .cpu: monitor.cpuHistory
        case .memory: monitor.memoryHistory
        case .battery: monitor.batteryHistory
        case .gpu: []
        }
    }
}
