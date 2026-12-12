import SwiftUI
import UIKit

enum MetricKind: String, Hashable, CaseIterable {
    case cpu, gpu, battery, memory, temperature

    /// Las cuatro tarjetas de Hoy. La GPU se mide en Pruebas (su anillo solo tiene sentido mirándola).
    static let today: [MetricKind] = [.cpu, .memory, .battery, .temperature]

    var title: String {
        switch self {
        case .cpu: "CPU"
        case .gpu: "GPU"
        case .battery: String(localized: "Batería")
        case .memory: String(localized: "Memoria")
        case .temperature: String(localized: "Temperatura")
        }
    }

    var icon: String {
        switch self {
        case .cpu: "cpu"
        case .gpu: "square.stack.3d.up.fill"
        case .battery: "battery.75percent"
        case .memory: "memorychip"
        case .temperature: "thermometer.medium"
        }
    }

    var tint: Color {
        switch self {
        case .cpu: Theme.cpu
        case .gpu: Theme.gpu
        case .battery: Theme.battery
        case .memory: Theme.memory
        case .temperature: Theme.temperature
        }
    }
}

struct DashboardView: View {
    @Environment(Monitor.self) private var monitor
    @Namespace private var zoom
    private let model = modelIdentifier()
    /// Lleva a la pestaña Consejos (la fila de consejo de Hoy).
    var openAdvice: () -> Void = {}

    @Environment(\.dynamicTypeSize) private var typeSize

    /// Con letra de accesibilidad las tarjetas van de a una por fila para que quepa el texto.
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 14), count: typeSize.isAccessibilitySize ? 1 : 2)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HealthScoreCard(score: Advisor.healthScore(for: monitor))
                    AnomalyCard()
                    // Un solo contenedor para todas las tarjetas: SwiftUI dibuja el cristal en
                    // una pasada (menos trabajo de GPU) y las formas se funden al acercarse.
                    GlassEffectContainer(spacing: 14) {
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(MetricKind.today, id: \.self) { kind in
                                NavigationLink(value: kind) {
                                    MetricCard(kind: kind)
                                        .matchedTransitionSource(id: kind, in: zoom)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    AdviceRow(open: openAdvice)
                    uptimeCard
                    storageCard
                    NetworkCard()
                    deviceCard
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .background { AppBackground() }
            .navigationTitle("Hoy")
            .navigationDestination(for: MetricKind.self) { kind in
                MetricDetailView(kind: kind)
                    .navigationTransition(.zoom(sourceID: kind, in: zoom))
            }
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
                .font(.metric(.title3))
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
        case .temperature: "Estado térmico"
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
                        .font(.metric(.title2))
                        .contentTransition(.numericText())
                        .minimumScaleFactor(0.6).lineLimit(1)
                    Text(caption).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            // Solo los últimos 60 segundos: la tarjeta cuenta lo que pasa ahora mismo
            Sparkline(samples: lastMinute, tint: kind.tint, label: "\(kind.title), último minuto",
                      maxValue: kind == .temperature ? 3 : 100,
                      summary: kind == .temperature ? monitor.battery.thermal.label : nil)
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
        // Cuatro niveles: normal llena un cuarto, crítico el anillo entero
        case .temperature: Double(monitor.battery.thermal.rawValue + 1) / 4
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
        case .temperature: monitor.battery.thermal.label
        }
    }

    private var caption: String {
        switch kind {
        case .cpu: monitor.cpu == nil ? String(localized: "Midiendo…") : String(localized: "\(monitor.cpu?.cores.count ?? 0) núcleos")
        case .memory: monitor.memory.map { String(localized: "de \(Fmt.bytes($0.total))") } ?? Fmt.unavailable
        case .battery: monitor.battery.level == nil ? Fmt.unavailable : monitor.battery.state.label
        case .gpu: monitor.gpu?.family ?? Fmt.unavailable
        case .temperature: String(localized: "Estado de iOS")
        }
    }

    private var history: [Sample] {
        switch kind {
        case .cpu: monitor.cpuHistory
        case .memory: monitor.memoryHistory
        case .battery: monitor.batteryHistory
        case .temperature: monitor.thermalHistory
        case .gpu: []
        }
    }

    private var lastMinute: [Sample] {
        let cutoff = Date().addingTimeInterval(-60)
        return history.filter { $0.date >= cutoff }
    }
}

/// Fila de consejo de Hoy: lo más importante que dice Consejos, con un toque para ir allí.
struct AdviceRow: View {
    @Environment(Monitor.self) private var monitor
    var open: () -> Void

    var body: some View {
        let items = Advisor.recommendations(for: monitor)
        let top = items.max { $0.severity < $1.severity }
        Button(action: open) {
            HStack(spacing: 14) {
                Image(systemName: top?.icon ?? "lightbulb")
                    .font(.title3)
                    .foregroundStyle(top?.severity.tint ?? Theme.battery)
                    .frame(width: 30)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Consejo").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text(top?.title ?? String(localized: "Todo en orden por ahora")).font(.body.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary).accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .glassCard(tint: top.map { $0.severity >= .warning ? $0.severity.tint : nil } ?? nil, interactive: true)
        .accessibilityHint("Abre Consejos")
    }
}
