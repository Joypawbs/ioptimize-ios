import Charts
import SwiftUI

/// Patrón de batería por hora del día: cuánto se descarga, en promedio, a cada hora.
/// Sale del historial del periodo elegido en Historial (ratos sin cargador con la app abierta).
struct HourlyPatternCard: View {
    let samples: [SessionSample]

    var body: some View {
        let hours = Trends.hourlyDrain(samples.map(\.trendPoint))
        VStack(alignment: .leading, spacing: 12) {
            Label("Descarga por hora del día", systemImage: "clock").font(.headline)
            if hours.isEmpty {
                Text("Aún no hay suficientes datos: hace falta al menos un cuarto de hora sin cargador, con la app abierta, en alguna hora del día.")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Chart(hours) { item in
                    BarMark(x: .value("Hora", item.hour), y: .value("%/h", item.perHour))
                        .foregroundStyle(Theme.battery.gradient)
                        .accessibilityLabel(Text("\(item.hour):00"))
                        .accessibilityValue(Text(String(format: "%.1f %%/h", item.perHour)))
                }
                .chartXScale(domain: 0...23)
                .chartXAxis { AxisMarks(values: [0, 6, 12, 18, 23]) }
                .frame(height: 170)
                if let worst = hours.max(by: { $0.perHour < $1.perHour }) {
                    Text("Se descarga más hacia las \(worst.hour):00 (\(String(format: "%.1f", worst.perHour)) %/h).")
                        .font(.footnote)
                }
                Text("Solo cuentan los ratos sin cargador con iOptimize abierta, así que refleja cómo usas el iPhone a esas horas mientras la app mide.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .glassCard(tint: Theme.battery)
    }
}
