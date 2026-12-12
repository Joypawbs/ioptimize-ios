import SwiftData
import SwiftUI
import UIKit

/// Antes y después de una actualización de iOS: descarga, temperatura y prueba de rendimiento
/// con la versión anterior y con la actual, solo con lo medido en este iPhone.
struct UpdateComparisonCard: View {
    let samples: [SessionSample]
    @Query(sort: \BenchmarkRun.date) private var runs: [BenchmarkRun]

    var body: some View {
        let stats = Trends.lastTwoVersions(points: samples.map(\.trendPoint),
                                           runs: runs.map { ($0.date, $0.osVersion, $0.score) })
        VStack(alignment: .leading, spacing: 12) {
            Label("Antes y después de actualizar", systemImage: "arrow.triangle.2.circlepath").font(.headline)
            if stats.count < 2 {
                Text("Cuando actualices iOS, aquí verás la descarga, la temperatura y la prueba de rendimiento con la versión anterior y con la nueva. Ahora: iOS \(stats.first?.version ?? UIDevice.current.systemVersion).")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                let before = stats[0], after = stats[1]
                HStack {
                    Spacer()
                    Text("iOS \(before.version)").font(.caption.weight(.semibold)).frame(width: 90)
                    Text("iOS \(after.version)").font(.caption.weight(.semibold)).frame(width: 90)
                }
                row("Ritmo de descarga", before.drainPerHour.map { String(format: "%.1f %%/h", $0) }, after.drainPerHour.map { String(format: "%.1f %%/h", $0) })
                row("Temperatura media", before.averageThermal.map { String(format: "%.2f", $0) }, after.averageThermal.map { String(format: "%.2f", $0) })
                row("Prueba de rendimiento", before.benchmarkScore.map { String(format: "%.0f", $0) }, after.benchmarkScore.map { String(format: "%.0f", $0) })
                Text("Temperatura media: 0 es normal y 3 crítica. La descarga solo cuenta ratos sin cargador con la app abierta. Tras actualizar, iOS reindexa unos días y puede gastar más; el historial dura 30 días.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .glassCard()
    }

    private func row(_ label: LocalizedStringKey, _ before: String?, _ after: String?) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(before ?? "—").frame(width: 90).fontDesign(.rounded).monospacedDigit()
            Text(after ?? "—").frame(width: 90).fontDesign(.rounded).monospacedDigit().fontWeight(.semibold)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}
