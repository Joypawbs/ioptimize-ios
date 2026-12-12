import Foundation
import SwiftUI

/// Una razón que resta puntos a la nota, con lo que se midió.
struct ScoreFactor: Identifiable, Equatable {
    let id: String
    let icon: String
    let title: String
    let detail: String
    let points: Int
}

/// Nota de 0 a 100. Empieza en 100 y cada problema resta según su gravedad, con los mismos
/// umbrales que usan las recomendaciones del Advisor (no hay umbrales nuevos ni ocultos).
struct HealthScore: Equatable {
    let value: Int
    /// Todo lo que restó, de mayor a menor.
    let factors: [ScoreFactor]
    /// Las tres razones que más pesan.
    var topReasons: [ScoreFactor] { Array(factors.prefix(3)) }

    var tint: Color {
        switch value {
        case 85...: .green
        case 60..<85: .yellow
        case 40..<60: .orange
        default: .red
        }
    }

    var verdict: String {
        switch value {
        case 85...: String(localized: "Muy bien")
        case 60..<85: String(localized: "Bien, con detalles")
        case 40..<60: String(localized: "Necesita atención")
        default: String(localized: "Revisa esto ya")
        }
    }
}

extension Advisor {
    static func healthScore(for m: Monitor) -> HealthScore {
        healthScore(for: AdvisorInput(battery: m.battery, memory: m.memory, storage: m.storage,
                                      uptime: m.uptime, averageCPU: m.averageCPU(last: 15)))
    }

    static func healthScore(for m: AdvisorInput) -> HealthScore {
        var factors: [ScoreFactor] = []

        // Temperatura: igual que la regla «El iPhone está caliente» / «Temperatura algo alta»
        let thermalPoints: Int = switch m.battery.thermal {
        case .critical: 40
        case .serious: 25
        case .fair: 10
        default: 0
        }
        if thermalPoints > 0 {
            factors.append(.init(id: "temperatura", icon: "thermometer.medium", title: String(localized: "Temperatura"),
                                 detail: m.battery.thermal.label, points: thermalPoints))
        }

        // Espacio libre: «Casi sin espacio» (<5 % o <3 GB) y «Poco espacio libre» (<12 %)
        if let storage = m.storage {
            let freeGB = Double(storage.available) / 1_000_000_000
            let points = (storage.freeFraction < 0.05 || freeGB < 3) ? 30 : (storage.freeFraction < 0.12 ? 15 : 0)
            if points > 0 {
                factors.append(.init(id: "espacio", icon: "internaldrive", title: String(localized: "Espacio libre"),
                                     detail: String(format: "%.1f GB", freeGB), points: points))
            }
        }

        // Memoria: «Memoria casi llena» (≥ 88 %)
        if let memory = m.memory, memory.fraction >= 0.88 {
            factors.append(.init(id: "memoria", icon: "memorychip", title: String(localized: "Memoria en uso"),
                                 detail: Fmt.percent(memory.fraction * 100), points: 10))
        }

        // Días sin reiniciar: la regla avisa desde 7 días; a partir de 14 resta más
        let days = Int(m.uptime / 86_400)
        if days >= 7 {
            factors.append(.init(id: "reinicio", icon: "power.circle", title: String(localized: "Días sin reiniciar"),
                                 detail: String(localized: "\(days) días"), points: days >= 14 ? 12 : 8))
        }

        // Ritmo de descarga: «Se está descargando rápido» (≥ 15 %/h, grave desde 25 %/h)
        if let rate = m.battery.drainPerHour, rate >= 15 {
            factors.append(.init(id: "descarga", icon: "bolt.trianglebadge.exclamationmark", title: String(localized: "Ritmo de descarga"),
                                 detail: String(format: "%.0f %%/h", rate), points: rate >= 25 ? 25 : 15))
        }

        factors.sort { $0.points > $1.points }
        let value = max(0, 100 - factors.map(\.points).reduce(0, +))
        return HealthScore(value: value, factors: factors)
    }
}

/// Tarjeta de la nota en Hoy.
struct HealthScoreCard: View {
    let score: HealthScore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 16) {
                ZStack {
                    Circle().stroke(score.tint.opacity(0.25), lineWidth: 10)
                    Circle().trim(from: 0, to: Double(score.value) / 100)
                        .stroke(score.tint, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(score.value)")
                        .font(.system(.title, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .minimumScaleFactor(0.5)
                }
                .frame(width: 84, height: 84)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Nota del iPhone").font(.headline)
                    Text(score.verdict).font(.title3.weight(.semibold)).foregroundStyle(score.tint)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Nota del iPhone: \(score.value) de 100. \(score.verdict)"))

            if score.topReasons.isEmpty {
                Text("Nada resta puntos: temperatura, espacio, memoria, reinicio y descarga están bien.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                ForEach(score.topReasons) { factor in
                    HStack {
                        Label(factor.title, systemImage: factor.icon)
                        Spacer()
                        Text(factor.detail).foregroundStyle(.secondary)
                        Text("−\(factor.points)").fontWeight(.semibold).monospacedDigit()
                    }
                    .font(.subheadline)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .glassCard(tint: score.tint)
    }
}
