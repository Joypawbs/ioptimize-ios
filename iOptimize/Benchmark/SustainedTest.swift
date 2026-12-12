import Charts
import SwiftUI
import UIKit

/// Prueba de calor sostenido: carga la GPU sin pausa durante 5 minutos y cada 10 segundos anota
/// el estado térmico de iOS y el rendimiento medio de esos 10 segundos. Muestra cuánto rinde el
/// iPhone cuando se calienta, comparado con su propio arranque (no con otros modelos).
@MainActor
@Observable
final class SustainedTest {
    struct Sample: Identifiable {
        let id = UUID()
        let seconds: Int
        let mops: Double
        let thermal: ProcessInfo.ThermalState
    }

    /// 300 s normalmente; el CI la acorta con «-calorSegundos» para poder sacar una captura.
    let duration: Int = {
        let custom = UserDefaults.standard.integer(forKey: "calorSegundos")
        return custom > 0 ? custom : 300
    }()
    static let step = 10

    private(set) var samples: [Sample] = []
    private(set) var running = false
    private(set) var elapsed = 0
    private var task: Task<Void, Never>?
    private let probe = GPUProbe()
    private let live = LiveActivityController()

    var progress: Double { Double(elapsed) / Double(duration) }

    /// Rendimiento del último tramo frente al primero, en %.
    var sustainedPercent: Double? {
        guard let first = samples.first?.mops, let last = samples.last?.mops, first > 0, samples.count >= 2 else { return nil }
        return last / first * 100
    }

    func start(onProgress: ((Double) -> Void)? = nil) {
        guard !running else { return }
        samples = []
        elapsed = 0
        running = true
        UIApplication.shared.isIdleTimerDisabled = true // que no se apague la pantalla a mitad
        live.start(name: String(localized: "Calor sostenido"), phase: String(localized: "Cargando la GPU…"))
        task = Task {
            let start = ContinuousClock.now
            while !Task.isCancelled, elapsed < duration {
                // Pasadas seguidas durante 10 s; se promedia lo que midió la GPU
                var rates: [Double] = []
                let windowEnd = ContinuousClock.now + .seconds(Self.step)
                while ContinuousClock.now < windowEnd, !Task.isCancelled {
                    if let mops = await probe.quickMops() { rates.append(mops) } else { break }
                }
                elapsed = min(duration, Int((ContinuousClock.now - start).components.seconds))
                if !rates.isEmpty {
                    samples.append(Sample(seconds: elapsed, mops: rates.reduce(0, +) / Double(rates.count),
                                          thermal: ProcessInfo.processInfo.thermalState))
                } else {
                    break // sin GPU no hay prueba
                }
                onProgress?(progress)
                if let last = samples.last {
                    live.update(progress: progress, phase: "\(String(format: "%.0f", last.mops)) Mop/s · \(last.thermal.label)")
                }
            }
            finish()
        }
    }

    func cancel() {
        task?.cancel()
        finish()
    }

    private func finish() {
        running = false
        live.end(summary: sustainedPercent.map { String(localized: "Rindió el \(Int($0.rounded())) % del inicio") } ?? String(localized: "Detenida"))
        UIApplication.shared.isIdleTimerDisabled = false
    }
}

struct SustainedTestView: View {
    @State private var test = SustainedTest()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Calor sostenido", systemImage: "flame.fill").font(.headline)
                    Text("Carga la GPU sin pausa durante \(test.duration / 60 > 0 ? test.duration / 60 : 1) min y anota cada 10 s el estado térmico y el rendimiento. Así ves cuánto baja cuando el iPhone se calienta. Conviene hacerla sin funda y sin cargar.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if test.running {
                        ProgressView(value: test.progress) {
                            Text("\(test.elapsed) s de \(test.duration) s")
                        }
                        Button(role: .cancel) { test.cancel() } label: {
                            Label("Detener", systemImage: "stop.fill").frame(maxWidth: .infinity).padding(.vertical, 4)
                        }
                        .buttonStyle(.glass)
                    } else {
                        Button { test.start() } label: {
                            Label("Empezar prueba de calor", systemImage: "play.fill").frame(maxWidth: .infinity).padding(.vertical, 4)
                        }
                        .buttonStyle(.glassProminent).tint(.orange)
                    }
                }
                .glassCard(tint: .orange)

                if !test.samples.isEmpty {
                    chart
                }
                if let percent = test.sustainedPercent, !test.running {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Al final rindió el \(Int(percent.rounded())) % de lo que rendía al empezar.")
                            .font(.headline)
                        (percent >= 90 ? Text("Casi no bajó: el iPhone aguanta bien esta carga.") : Text("iOS bajó la velocidad para enfriarse. Es normal en cargas largas; con calor, funda o cargando baja más."))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    .glassCard()
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .background { AppBackground() }
        .navigationTitle("Calor sostenido")
        .onDisappear { test.cancel() }
        .task {
            if UserDefaults.standard.integer(forKey: "calorSegundos") > 0 { test.start() } // captura del CI
        }
    }

    private var chart: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Rendimiento cada 10 s").font(.headline)
            Chart(test.samples) { sample in
                LineMark(x: .value("Segundos", sample.seconds), y: .value("Mop/s", sample.mops))
                    .foregroundStyle(Theme.gpu)
                PointMark(x: .value("Segundos", sample.seconds), y: .value("Mop/s", sample.mops))
                    .foregroundStyle(by: .value("Temperatura", sample.thermal.label))
            }
            .chartYScale(domain: .automatic(includesZero: true))
            .frame(height: 200)
            .accessibilityLabel(Text("Gráfica del rendimiento durante la prueba"))
            ForEach(test.samples.suffix(1)) { last in
                Text("Último tramo: \(String(format: "%.0f", last.mops)) Mop/s · \(last.thermal.label)")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .glassCard()
    }
}
