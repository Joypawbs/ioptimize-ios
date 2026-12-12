import Charts
import SwiftData
import SwiftUI

/// Prueba de rendimiento con puntuación. Solo compara este iPhone con sus pruebas anteriores.
struct BenchmarkView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \BenchmarkRun.date, order: .reverse) private var runs: [BenchmarkRun]
    @State private var runner = BenchmarkRunner()
    @State private var confirmDelete = false
    /// true cuando se abre desde el control del Centro de control: la prueba empieza sola.
    private let autoStart: Bool

    init(autoStart: Bool = false) { self.autoStart = autoStart }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                runCard
                NavigationLink { SustainedTestView() } label: {
                    HStack {
                        Label("Prueba de calor sostenido", systemImage: "flame.fill").font(.headline)
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.secondary)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .glassCard(tint: .orange)
                if let latest = runs.first {
                    ResultCard(run: latest, previous: runs.dropFirst().first)
                }
                if runs.compactMap(\.score).count >= 2 {
                    scoreChart
                }
                if runs.count > 1 {
                    pastRuns
                }
                Text("La puntuación junta las seis medidas en un número (media geométrica). No se compara con otros modelos de iPhone ni usa cifras de referencia: sirve para ver si este iPhone rinde más o menos que antes, por ejemplo con calor, con poca batería o tras una actualización.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .background { AppBackground() }
        .navigationTitle("Rendimiento")
        .task {
            // Solo para la captura del CI (argumento de arranque): corre una prueba real en el simulador
            if autoStart || (UserDefaults.standard.bool(forKey: "correrPrueba") && runs.isEmpty) {
                await runner.run(in: context)
            }
        }
    }

    private var runCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Prueba completa", systemImage: "speedometer").font(.headline)
            Text("Mide la CPU (un núcleo y todos), la GPU (cálculo y memoria) y el almacenamiento (escribe y lee un archivo de 512 MB que se borra al terminar). Tarda unos segundos y calienta un poco el iPhone.")
                .font(.subheadline).foregroundStyle(.secondary)
            if ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
                || ProcessInfo.processInfo.isLowPowerModeEnabled {
                Label("El iPhone está caliente o en Modo de bajo consumo: el resultado saldrá más bajo de lo normal.", systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote).foregroundStyle(.orange)
            }
            Button {
                Task { await runner.run(in: context) }
            } label: {
                Label(phaseLabel, systemImage: runner.running ? "hourglass" : "play.fill")
                    .frame(maxWidth: .infinity).padding(.vertical, 4)
            }
            .buttonStyle(.glassProminent)
            .tint(.purple)
            .disabled(runner.running)
        }
        .glassCard(tint: Theme.gpu)
    }

    private var phaseLabel: String {
        switch runner.phase {
        case .idle: String(localized: "Empezar prueba")
        case .cpu: String(localized: "Midiendo la CPU…")
        case .gpu: String(localized: "Midiendo la GPU…")
        case .storage: String(localized: "Midiendo el almacenamiento…")
        }
    }

    private var scoreChart: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Puntuación en el tiempo").font(.headline)
            Chart(runs.filter { $0.score != nil }) { run in
                LineMark(x: .value("Fecha", run.date), y: .value("Puntuación", run.score ?? 0))
                    .interpolationMethod(.monotone)
                PointMark(x: .value("Fecha", run.date), y: .value("Puntuación", run.score ?? 0))
            }
            .foregroundStyle(Theme.gpu)
            .frame(height: 160)
        }
        .glassCard()
    }

    private var pastRuns: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Pruebas anteriores").font(.headline)
            ForEach(runs.dropFirst()) { run in
                HStack {
                    Text(run.date.formatted(date: .abbreviated, time: .shortened))
                    Spacer()
                    if let score = run.score {
                        Text(String(format: "%.0f", score)).fontWeight(.semibold).monospacedDigit()
                    } else {
                        Text("Incompleta").foregroundStyle(.secondary)
                    }
                }
                .font(.subheadline)
            }
            Button(role: .destructive) { confirmDelete = true } label: {
                Label("Borrar todas las pruebas", systemImage: "trash")
            }
            .font(.footnote)
            .confirmationDialog("¿Borrar todas las pruebas guardadas?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Borrar", role: .destructive) {
                    try? context.delete(model: BenchmarkRun.self)
                    try? context.save()
                }
            }
        }
        .glassCard()
    }
}

/// La prueba más reciente, con la diferencia frente a la anterior en cada medida.
private struct ResultCard: View {
    let run: BenchmarkRun
    let previous: BenchmarkRun?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                if let score = run.score {
                    Text(String(format: "%.0f", score))
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .monospacedDigit()
                    Text("puntos").foregroundStyle(.secondary)
                    Spacer()
                    if let old = previous?.score { DeltaBadge(now: score, before: old) }
                } else {
                    Text("Prueba incompleta").font(.title2.weight(.bold))
                }
            }
            Text(run.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)

            Group {
                row("CPU · un núcleo", run.cpuSingle, previous?.cpuSingle, unit: "M/s")
                row("CPU · \(run.cores) núcleos", run.cpuMulti, previous?.cpuMulti, unit: "M/s")
                row("GPU · cálculo", run.gpuCompute, previous?.gpuCompute, unit: "Mop/s")
                row("GPU · memoria", run.gpuBandwidth, previous?.gpuBandwidth, unit: "GB/s", decimals: 1)
                row("Almacenamiento · escritura", run.storageWrite, previous?.storageWrite, unit: "MB/s")
                row("Almacenamiento · lectura", run.storageRead, previous?.storageRead, unit: "MB/s")
            }

            if !run.isComplete {
                Text("Alguna medida no se pudo hacer (sin GPU, o menos de 2 GB libres para el archivo de prueba). Sin las seis no hay puntuación, para no comparar cosas distintas.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if run.thermal >= ProcessInfo.ThermalState.serious.rawValue || run.lowPowerMode {
                Label("Se midió con el iPhone caliente o en Modo de bajo consumo.", systemImage: "thermometer.high")
                    .font(.footnote).foregroundStyle(.orange)
            }
            if previous != nil {
                Text("Las flechas comparan con la prueba anterior de este mismo iPhone.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .glassCard()
    }

    private func row(_ label: LocalizedStringKey, _ value: Double?, _ old: Double?, unit: String, decimals: Int = 0) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            if let value {
                Text("\(String(format: "%.\(decimals)f", value)) \(unit)").fontWeight(.semibold).monospacedDigit()
                if let old { DeltaBadge(now: value, before: old) }
            } else {
                Text(Fmt.unavailable).foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}

/// «+4 %» o «−3 %» frente a la prueba anterior. Menos de 2 % se muestra como igual: es ruido normal.
private struct DeltaBadge: View {
    let now: Double
    let before: Double

    var body: some View {
        let change = before > 0 ? (now - before) / before * 100 : 0
        let same = abs(change) < 2
        Label(same ? "=" : String(format: "%+.0f %%", change),
              systemImage: same ? "equal" : (change > 0 ? "arrow.up" : "arrow.down"))
            .labelStyle(.titleAndIcon)
            .font(.caption.weight(.semibold))
            .foregroundStyle(same ? Color.secondary : (change > 0 ? Color.green : Color.orange))
            .accessibilityLabel(same ? Text("Igual que la anterior") : Text("\(String(format: "%+.0f", change)) % frente a la anterior"))
    }
}
