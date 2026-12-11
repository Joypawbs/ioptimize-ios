import Charts
import SwiftUI

// Piezas visuales compartidas. El fondo es FIJO a propósito: un degradado animado pondría a
// trabajar la GPU todo el tiempo y la app terminaría midiendo su propio consumo.

struct AppBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        MeshGradient(
            width: 3, height: 3,
            points: [
                [0, 0], [0.5, 0], [1, 0],
                [0, 0.5], [0.55, 0.45], [1, 0.5],
                [0, 1], [0.5, 1], [1, 1],
            ],
            colors: colors
        )
        .ignoresSafeArea()
    }

    private var colors: [Color] {
        scheme == .dark
            ? [.indigo, .purple, .blue, .black, .indigo.opacity(0.7), .teal.opacity(0.6), .black, .blue.opacity(0.6), .purple.opacity(0.7)]
            : [.cyan, .mint, .blue.opacity(0.6), .indigo.opacity(0.5), .white, .teal, .purple.opacity(0.5), .pink.opacity(0.4), .orange.opacity(0.5)]
    }
}

extension View {
    /// Tarjeta de cristal líquido: el material se adapta al fondo y al modo claro/oscuro.
    /// `tint` colorea el vidrio levemente; `interactive` hace que reaccione al toque.
    func glassCard(tint: Color? = nil, interactive: Bool = false, radius: CGFloat = 28) -> some View {
        padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(glass(tint: tint, interactive: interactive), in: .rect(cornerRadius: radius))
    }
}

private func glass(tint: Color?, interactive: Bool) -> Glass {
    var glass = Glass.regular
    if let tint { glass = glass.tint(tint.opacity(0.18)) }
    if interactive { glass = glass.interactive() }
    return glass
}

/// Anillo de progreso 0…1. Con `value` nil se dibuja vacío y punteado: el dato no existe.
struct RingGauge: View {
    var value: Double?
    var tint: Color
    var lineWidth: CGFloat = 9

    var body: some View {
        ZStack {
            Circle().stroke(.quaternary, style: StrokeStyle(lineWidth: lineWidth, dash: value == nil ? [3, 5] : []))
            if let value {
                Circle()
                    .trim(from: 0, to: min(max(value, 0), 1))
                    .stroke(tint.gradient, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.smooth(duration: 0.6), value: value)
            }
        }
    }
}

/// Gráfica mínima para las tarjetas del panel.
struct Sparkline: View {
    var samples: [Sample]
    var tint: Color
    var maxValue: Double? = 100

    var body: some View {
        Chart(samples) { s in
            AreaMark(x: .value("Hora", s.date), y: .value("Valor", s.value))
                .foregroundStyle(tint.opacity(0.25).gradient)
                .interpolationMethod(.monotone)
            LineMark(x: .value("Hora", s.date), y: .value("Valor", s.value))
                .foregroundStyle(tint)
                .interpolationMethod(.monotone)
        }
        .chartYScale(domain: 0...(maxValue ?? max(samples.map(\.value).max() ?? 1, 1)))
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
    }
}

/// Gráfica grande con ejes, para las pantallas de detalle.
struct HistoryChart: View {
    var samples: [Sample]
    var tint: Color
    var unit: String
    var maxValue: Double? = 100

    var body: some View {
        Chart(samples) { s in
            AreaMark(x: .value("Hora", s.date), y: .value(unit, s.value))
                .foregroundStyle(tint.opacity(0.22).gradient)
                .interpolationMethod(.monotone)
            LineMark(x: .value("Hora", s.date), y: .value(unit, s.value))
                .foregroundStyle(tint)
                .lineStyle(StrokeStyle(lineWidth: 2.5))
                .interpolationMethod(.monotone)
        }
        .chartYScale(domain: 0...(maxValue ?? max((samples.map(\.value).max() ?? 1) * 1.2, 1)))
        .chartYAxis { AxisMarks(position: .leading) }
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { _ in AxisGridLine(); AxisValueLabel(format: .dateTime.minute().second()) } }
        .frame(height: 200)
        .overlay {
            if samples.count < 2 {
                Text("Reuniendo datos…").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

/// Fila «etiqueta — valor» de las pantallas de detalle.
struct StatRow: View {
    var label: String
    var value: String
    var icon: String

    var body: some View {
        HStack {
            Label(label, systemImage: icon).foregroundStyle(.secondary)
            Spacer()
            Text(value).fontWeight(.semibold).monospacedDigit().contentTransition(.numericText())
        }
        .font(.subheadline)
    }
}

enum Fmt {
    static func percent(_ v: Double?) -> String {
        guard let v else { return "No disponible" }
        return String(format: "%.0f %%", v)
    }

    static func bytes(_ v: UInt64?) -> String {
        guard let v else { return "No disponible" }
        return ByteCountFormatter.string(fromByteCount: Int64(v), countStyle: .memory)
    }

    /// «3 días, 4 h» o «5 h 12 min».
    static func uptime(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        let days = minutes / 1440, hours = (minutes % 1440) / 60
        if days > 0 { return "\(days) \(days == 1 ? "día" : "días"), \(hours) h" }
        return "\(hours) h \(minutes % 60) min"
    }

    static func hours(_ h: Double?) -> String {
        guard let h else { return "Calculando…" }
        let total = Int((h * 60).rounded())
        return total >= 60 ? "\(total / 60) h \(total % 60) min" : "\(total) min"
    }
}
