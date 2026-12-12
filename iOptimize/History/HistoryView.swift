import Charts
import SwiftData
import SwiftUI

/// Tendencias de las muestras guardadas (una por minuto con la app abierta, hasta 30 días).
struct HistoryView: View {
    enum Range: Int, CaseIterable, Identifiable {
        case day = 1, week = 7, month = 30
        var id: Int { rawValue }
        var label: LocalizedStringKey {
            switch self {
            case .day: "Día"
            case .week: "Semana"
            case .month: "Mes"
            }
        }
    }

    @Query(sort: \SessionSample.date) private var all: [SessionSample]
    @Environment(\.modelContext) private var context
    @State private var range: Range = .day

    /// Todas las muestras del periodo elegido (para los cálculos: patrones por hora).
    private var inRange: [SessionSample] {
        let cutoff = Date().addingTimeInterval(-Double(range.rawValue) * 86_400)
        return all.filter { $0.date >= cutoff }
    }

    /// Las mismas, reducidas a ~300 puntos: una gráfica no gana nada con miles.
    private var samples: [SessionSample] {
        let inRange = inRange
        let step = max(1, inRange.count / 300)
        return stride(from: 0, to: inRange.count, by: step).map { inRange[$0] }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Periodo", selection: $range) {
                    ForEach(Range.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityLabel("Periodo del historial")

                if samples.count < 2 {
                    ContentUnavailableView(
                        "Todavía no hay historial", systemImage: "clock.arrow.circlepath",
                        description: Text("Se guarda una muestra por minuto mientras la app está abierta. Vuelve en un rato."))
                } else {
                    chart("Batería", tint: Theme.battery, unit: "%", maxValue: 100) { $0.batteryLevel }
                    chart("Memoria en uso", tint: Theme.memory, unit: "%", maxValue: 100) { $0.memoryPercent }
                    chart("Espacio libre", tint: .teal, unit: "GB", maxValue: nil) { s in
                        s.storageFreeBytes.map { Double($0) / 1_000_000_000 }
                    }
                    thermalChart
                }

                // El patrón por hora sigue al selector; la comparación de versiones usa los 30 días
                // completos, porque en un día o una semana rara vez hay dos versiones de iOS.
                HourlyPatternCard(samples: inRange)
                UpdateComparisonCard(samples: all)

                Text("Se guarda solo en este iPhone y se borra sola a los 30 días.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding()
        }
        .background { AppBackground() }
        .navigationTitle("Historial")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: HistoryExport(container: context.container),
                          preview: SharePreview(String(localized: "Historial de iOptimize (CSV)"), image: Image(systemName: "tablecells"))) {
                    Label("Exportar CSV", systemImage: "square.and.arrow.up")
                }
                .disabled(all.isEmpty)
            }
        }
    }

    private func chart(_ title: LocalizedStringKey, tint: Color, unit: String, maxValue: Double?,
                       value: @escaping (SessionSample) -> Double?) -> some View {
        let points = samples.compactMap { s in value(s).map { (s.date, $0) } }
        let top = maxValue ?? max((points.map(\.1).max() ?? 1) * 1.2, 1)
        return VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            if points.count < 2 {
                Text("No disponible").font(.footnote).foregroundStyle(.secondary)
            } else {
                Chart(points, id: \.0) { point in
                    LineMark(x: .value("Hora", point.0), y: .value(unit, point.1))
                        .foregroundStyle(tint)
                        .interpolationMethod(.monotone)
                        .accessibilityLabel(point.0.formatted(date: .abbreviated, time: .shortened))
                        .accessibilityValue(String(format: "%.0f %@", point.1, unit))
                }
                .chartYScale(domain: 0...top)
                .frame(height: 160)
                .accessibilityLabel(title)
            }
        }
        .glassCard(tint: tint)
    }

    /// El estado térmico es una escala de 4 niveles, no un número: se dibuja en escalones.
    private var thermalChart: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Temperatura").font(.headline)
            Chart(samples) { s in
                LineMark(x: .value("Hora", s.date), y: .value("Temperatura", s.thermal))
                    .foregroundStyle(Theme.temperature)
                    .interpolationMethod(.stepEnd)
                    .accessibilityLabel(s.date.formatted(date: .abbreviated, time: .shortened))
                    .accessibilityValue(thermalName(s.thermal))
            }
            .chartYScale(domain: 0...3)
            .chartYAxis {
                AxisMarks(values: [0, 1, 2, 3]) { mark in
                    AxisGridLine()
                    AxisValueLabel { Text(thermalName(mark.as(Int.self) ?? 0)) }
                }
            }
            .frame(height: 140)
            .accessibilityLabel("Temperatura")
        }
        .glassCard(tint: Theme.temperature)
    }

    private func thermalName(_ raw: Int) -> String {
        (ProcessInfo.ThermalState(rawValue: raw) ?? .nominal).label
    }
}
