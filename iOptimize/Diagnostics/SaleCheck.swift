import SwiftData
import SwiftUI

/// Modo comprar o vender: hardware, sensores y rendimiento seguidos, y al final un PDF con el
/// informe de siempre más esos resultados. Sirve para enseñar el estado de un iPhone usado
/// con pruebas hechas en el momento (las de hardware y sensores las marca quien las hace).
struct SaleCheckView: View {
    enum Step { case intro, hardware, sensors, benchmark, done }

    var onClose: () -> Void
    @Environment(Monitor.self) private var monitor
    @Environment(\.modelContext) private var context
    @State private var step = Step.intro
    @State private var hardware = DiagnosticsModel()
    @State private var sensors = DiagnosticsModel()
    @State private var runner = BenchmarkRunner()
    @State private var run: BenchmarkRun?

    var body: some View {
        switch step {
        case .intro:
            page(title: "Comprar o vender") {
                Text("Tres partes seguidas: el chequeo de hardware, el de sensores y la prueba de rendimiento. Al final tendrás un PDF con todo para compartir. Tarda unos 5 minutos.")
                    .font(.subheadline).foregroundStyle(.secondary)
                Button { step = .hardware } label: {
                    Label("Empezar", systemImage: "play.fill").frame(maxWidth: .infinity).padding(.vertical, 4)
                }
                .buttonStyle(.glassProminent)
            }
        case .hardware:
            GuidedChecklist(model: hardware, tests: HardwareTest.hardware) { step = .sensors }
        case .sensors:
            GuidedChecklist(model: sensors, tests: HardwareTest.sensors) { step = .benchmark }
        case .benchmark:
            page(title: "Prueba de rendimiento") {
                ProgressView().controlSize(.large).frame(maxWidth: .infinity)
                Text("Midiendo CPU, GPU y almacenamiento…").font(.subheadline).foregroundStyle(.secondary)
            }
            .task {
                await runner.run(in: context)
                run = try? context.fetch(FetchDescriptor<BenchmarkRun>(sortBy: [SortDescriptor(\.date, order: .reverse)])).first
                step = .done
            }
        case .done:
            let report = makeReport()
            page(title: "Listo") {
                DiagnosticsSummary(model: hardware, tests: HardwareTest.hardware)
                DiagnosticsSummary(model: sensors, tests: HardwareTest.sensors)
                ShareLink(item: ReportPDF(data: report), preview: SharePreview(report.title, image: Image(systemName: "doc.richtext"))) {
                    Label("Compartir PDF", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity).padding(.vertical, 4)
                }
                .buttonStyle(.glassProminent)
                ShareLink(item: report.text) {
                    Label("Compartir como texto", systemImage: "doc.plaintext").frame(maxWidth: .infinity).padding(.vertical, 4)
                }
                .buttonStyle(.glass)
            }
        }
    }

    private func page<Content: View>(title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 12) { content() }.glassCard()
                }
                .padding()
            }
            .background { AppBackground() }
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(step == .done ? String(localized: "Cerrar") : String(localized: "Cancelar"), action: onClose)
                }
            }
        }
    }

    private func makeReport() -> ReportData {
        var report = ReportData(monitor: monitor)
        func rows(_ model: DiagnosticsModel, _ tests: [HardwareTest]) -> [(label: String, value: String)] {
            tests.map { test in
                let value: String = switch model.results[test] {
                case .works: String(localized: "Funciona")
                case .fails: String(localized: "Falla")
                case .skipped: String(localized: "Omitida")
                case nil: String(localized: "Sin hacer")
                }
                return (label: test.plainTitle, value: value)
            }
        }
        report.sections.append(.init(title: String(localized: "Hardware (marcado por quien hizo la prueba)"), rows: rows(hardware, HardwareTest.hardware)))
        report.sections.append(.init(title: String(localized: "Sensores (marcado por quien hizo la prueba)"), rows: rows(sensors, HardwareTest.sensors)))
        if let run {
            func v(_ value: Double?, _ unit: String, _ decimals: Int = 0) -> String {
                value.map { String(format: "%.\(decimals)f \(unit)", $0) } ?? Fmt.unavailable
            }
            report.sections.append(.init(title: String(localized: "Prueba de rendimiento"), rows: [
                (String(localized: "Puntuación"), run.score.map { String(format: "%.0f", $0) } ?? String(localized: "Incompleta")),
                (String(localized: "CPU · un núcleo"), v(run.cpuSingle, "M/s")),
                (String(localized: "CPU · todos los núcleos"), v(run.cpuMulti, "M/s")),
                (String(localized: "GPU · cálculo"), v(run.gpuCompute, "Mop/s")),
                (String(localized: "GPU · memoria"), v(run.gpuBandwidth, "GB/s", 1)),
                (String(localized: "Almacenamiento · escritura"), v(run.storageWrite, "MB/s")),
                (String(localized: "Almacenamiento · lectura"), v(run.storageRead, "MB/s")),
            ]))
        }
        return report
    }
}
