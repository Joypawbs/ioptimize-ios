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
            .adaptiveGlass(tint: tint, interactive: interactive, in: .rect(cornerRadius: radius))
    }

    /// Cristal que respeta «Reducir transparencia» (Ajustes › Accesibilidad › Pantalla y tamaño
    /// del texto). Con esa opción activa se usa una superficie sólida: el texto queda sobre un
    /// fondo uniforme y con más contraste, en lugar de sobre el degradado que se ve a través del vidrio.
    func adaptiveGlass<S: Shape>(tint: Color? = nil, interactive: Bool = false, in shape: S) -> some View {
        modifier(AdaptiveGlass(tint: tint, interactive: interactive, shape: shape))
    }

    /// Lo mismo con la forma de cápsula por defecto del cristal.
    func adaptiveGlass(tint: Color? = nil) -> some View {
        modifier(AdaptiveGlass(tint: tint, interactive: false, shape: Capsule()))
    }
}

private struct AdaptiveGlass<S: Shape>: ViewModifier {
    var tint: Color?
    var interactive: Bool
    var shape: S
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background {
                    shape.fill(Color(.secondarySystemGroupedBackground))
                        .overlay { shape.fill((tint ?? .clear).opacity(0.12)) }
                        .overlay { shape.stroke(Color(.separator), lineWidth: 1) }
                }
        } else {
            content.glassEffect(glass, in: shape)
        }
    }

    private var glass: Glass {
        var glass = Glass.regular
        if let tint { glass = glass.tint(tint.opacity(0.18)) }
        if interactive { glass = glass.interactive() }
        return glass
    }
}

/// Texto que VoiceOver lee para una serie: «ahora 45 %, mínimo 30 %, máximo 80 %».
func historySummary(_ samples: [Sample], unit: String) -> String {
    guard let last = samples.last else { return String(localized: "Sin datos todavía") }
    let values = samples.map(\.value)
    func f(_ v: Double) -> String { String(format: "%.0f %@", v, unit) }
    let now = f(last.value), low = f(values.min() ?? 0), high = f(values.max() ?? 0)
    return String(localized: "Ahora \(now), mínimo \(low), máximo \(high), en los últimos \(samples.count) puntos")
}

/// Anillo de progreso 0…1. Con `value` nil se dibuja vacío y punteado: el dato no existe.
struct RingGauge: View {
    var value: Double?
    var tint: Color
    /// Qué mide el anillo, para VoiceOver («Uso de CPU»).
    var label: LocalizedStringKey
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
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(value.map { Fmt.percent($0 * 100) } ?? Fmt.unavailable)
    }
}

/// Gráfica mínima para las tarjetas del panel.
struct Sparkline: View {
    var samples: [Sample]
    var tint: Color
    var label: LocalizedStringKey
    var unit: String = "%"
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
        // En la tarjeta basta con un resumen: un punto por punto sería eterno con VoiceOver.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(historySummary(samples, unit: unit))
    }
}

/// Gráfica grande con ejes, para las pantallas de detalle.
struct HistoryChart: View {
    var samples: [Sample]
    var tint: Color
    var unit: String
    var label: LocalizedStringKey
    var maxValue: Double? = 100
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 200

    var body: some View {
        Chart(samples) { s in
            AreaMark(x: .value("Hora", s.date), y: .value(unit, s.value))
                .foregroundStyle(tint.opacity(0.22).gradient)
                .interpolationMethod(.monotone)
            LineMark(x: .value("Hora", s.date), y: .value(unit, s.value))
                .foregroundStyle(tint)
                .lineStyle(StrokeStyle(lineWidth: 2.5))
                .interpolationMethod(.monotone)
                // Cada punto se puede recorrer con VoiceOver (y escuchar como gráfica de audio).
                .accessibilityLabel(s.date.formatted(date: .omitted, time: .standard))
                .accessibilityValue(String(format: "%.0f %@", s.value, unit))
        }
        .chartYScale(domain: 0...(maxValue ?? max((samples.map(\.value).max() ?? 1) * 1.2, 1)))
        .chartYAxis { AxisMarks(position: .leading) }
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { _ in AxisGridLine(); AxisValueLabel(format: .dateTime.minute().second()) } }
        .frame(height: min(height, 320))
        .accessibilityLabel(label)
        .accessibilityValue(historySummary(samples, unit: unit))
        .overlay {
            if samples.count < 2 {
                Text("Reuniendo datos…").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

/// Fila «etiqueta — valor» de las pantallas de detalle. Con letra de accesibilidad (muy grande)
/// pasa a dos líneas para que ni la etiqueta ni el valor se corten.
struct StatRow: View {
    var label: LocalizedStringKey
    var value: String
    var icon: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout())
        layout {
            Label(label, systemImage: icon).foregroundStyle(.secondary)
            if !typeSize.isAccessibilitySize { Spacer() }
            Text(value).fontWeight(.semibold).monospacedDigit().contentTransition(.numericText())
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}

enum Fmt {
    /// Texto para cualquier dato que no existe (nunca se muestra un 0 inventado).
    static var unavailable: String { String(localized: "No disponible") }

    static func percent(_ v: Double?) -> String {
        guard let v else { return Fmt.unavailable }
        return String(format: "%.0f %%", v)
    }

    static func bytes(_ v: UInt64?) -> String {
        guard let v else { return Fmt.unavailable }
        return ByteCountFormatter.string(fromByteCount: Int64(v), countStyle: .memory)
    }

    /// «3 días, 4 h» o «5 h 12 min».
    static func uptime(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        let days = minutes / 1440, hours = (minutes % 1440) / 60
        if days == 1 { return String(localized: "1 día, \(hours) h") }
        if days > 1 { return String(localized: "\(days) días, \(hours) h") }
        return String(localized: "\(hours) h \(minutes % 60) min")
    }

    static func hours(_ h: Double?) -> String {
        guard let h else { return String(localized: "Calculando…") }
        let total = Int((h * 60).rounded())
        return total >= 60 ? String(localized: "\(total / 60) h \(total % 60) min") : String(localized: "\(total) min")
    }
}
