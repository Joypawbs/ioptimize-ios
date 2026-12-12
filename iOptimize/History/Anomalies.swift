import SwiftData
import SwiftUI

/// Avisos de algo raro: compara lo de ahora con tu propio promedio de 30 días (no con otros iPhone).
enum Anomalies {
    struct Baseline: Equatable {
        /// %/h medio y su desviación, a partir de tramos de 30 minutos sin cargador
        var drainMean: Double?
        var drainDeviation: Double?
        var thermalMean: Double?
        var measuredHours: Double
    }

    enum Alert: Equatable {
        case drain(now: Double, usual: Double)
        case heat(now: ProcessInfo.ThermalState, usual: Double)
    }

    static func baseline(_ points: [Trends.Point]) -> Baseline {
        let drops = Trends.drops(points)
        // Tramos de media hora: cada uno da un ritmo; con ellos se saca la media y la desviación
        let windows = Dictionary(grouping: drops) { Int($0.start.timeIntervalSince1970 / 1800) }
        let rates = windows.values.compactMap { group -> Double? in
            let hours = group.map(\.hours).reduce(0, +)
            return hours >= 0.25 ? group.map(\.percent).reduce(0, +) / hours : nil
        }
        let hours = drops.map(\.hours).reduce(0, +)
        var mean: Double?, deviation: Double?
        if rates.count >= 3 {
            let m = rates.reduce(0, +) / Double(rates.count)
            mean = m
            deviation = (rates.map { ($0 - m) * ($0 - m) }.reduce(0, +) / Double(rates.count - 1)).squareRoot()
        }
        return Baseline(drainMean: mean, drainDeviation: deviation, thermalMean: Trends.averageThermal(points), measuredHours: hours)
    }

    /// Descarga rara: más de 2 desviaciones sobre tu media, al menos un 50 % más y como mínimo 5 %/h.
    /// Calor raro: tibio o más cuando tu media de 30 días está al menos un nivel por debajo.
    static func check(drain: Double?, thermal: ProcessInfo.ThermalState, baseline: Baseline) -> [Alert] {
        var alerts: [Alert] = []
        if let drain, let mean = baseline.drainMean, let deviation = baseline.drainDeviation, baseline.measuredHours >= 2,
           drain >= 5, drain > mean + 2 * deviation, drain > mean * 1.5 {
            alerts.append(.drain(now: drain, usual: mean))
        }
        if let usual = baseline.thermalMean, thermal.rawValue >= 1, Double(thermal.rawValue) >= usual + 1 {
            alerts.append(.heat(now: thermal, usual: usual))
        }
        return alerts
    }
}

/// Tarjeta en Hoy: solo aparece si algo se sale de lo normal.
struct AnomalyCard: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.modelContext) private var context
    @State private var baseline: Anomalies.Baseline?

    var body: some View {
        let alerts = baseline.map { Anomalies.check(drain: monitor.battery.drainPerHour, thermal: monitor.battery.thermal, baseline: $0) } ?? []
        Group {
            if !alerts.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Algo fuera de lo normal", systemImage: "exclamationmark.triangle.fill")
                        .font(.headline).foregroundStyle(.orange)
                    ForEach(Array(alerts.enumerated()), id: \.offset) { _, alert in
                        switch alert {
                        case let .drain(now, usual):
                            Text("Se descarga a \(String(format: "%.0f", now)) %/h y lo normal en tu iPhone es \(String(format: "%.0f", usual)) %/h. Mira qué app gasta más en Ajustes › Batería.")
                        case let .heat(now, _):
                            Text("Está \(now.label.lowercased()), más caliente de lo que suele estar en los últimos 30 días. Quítale la funda y déjalo descansar.")
                        }
                    }
                    .font(.subheadline)
                }
                .glassCard(tint: .orange)
                .accessibilityElement(children: .combine)
            }
        }
        // El promedio de 30 días se recalcula cada 10 minutos, no en cada lectura
        .task {
            while !Task.isCancelled {
                let cutoff = Date().addingTimeInterval(-30 * 86_400)
                let descriptor = FetchDescriptor<SessionSample>(predicate: #Predicate { $0.date >= cutoff }, sortBy: [SortDescriptor(\.date)])
                if let samples = try? context.fetch(descriptor) {
                    baseline = Anomalies.baseline(samples.map(\.trendPoint))
                }
                try? await Task.sleep(for: .seconds(600))
            }
        }
    }
}
