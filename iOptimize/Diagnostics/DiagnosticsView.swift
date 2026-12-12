import SwiftUI
import UIKit

/// Pestaña Pruebas: todo lo que se corre a propósito. Arriba las mediciones (rendimiento, calor e
/// internet); abajo los dos recorridos guiados (hardware y sensores), una prueba por pantalla, con
/// el resumen al final. En esos la persona marca cada prueba; la app no adivina.
struct TestsView: View {
    @State private var hardware = DiagnosticsModel()
    @State private var sensors = DiagnosticsModel()
    @State private var running: [HardwareTest]?
    @State private var saleCheck = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Medir", systemImage: "speedometer").font(.headline).padding(.bottom, 6)
                        testLink("Rendimiento", detail: "CPU, GPU y almacenamiento, con puntuación", icon: "speedometer", tint: Theme.gpu) { BenchmarkView() }
                        Divider()
                        testLink("Calor sostenido", detail: "5 minutos de GPU para ver si el iPhone se frena al calentarse", icon: "thermometer.sun", tint: Theme.temperature) { SustainedTestView() }
                        Divider()
                        testLink("GPU en vivo", detail: "Cuadros por segundo y memoria de la GPU mientras miras", icon: "square.stack.3d.up.fill", tint: Theme.gpu) { MetricDetailView(kind: .gpu) }
                        Divider()
                        testLink("Internet", detail: "Latencia, descarga y subida; solo si la inicias", icon: "network", tint: Theme.memory) { InternetTestView() }
                    }
                    .glassCard()
                    section(title: "Hardware", icon: "iphone",
                            text: "Revisa pantalla, multitáctil, altavoces, micrófono, vibración y cámaras. En cada prueba tú decides si funciona o falla.",
                            model: hardware, tests: HardwareTest.hardware)
                    if !hardware.results.isEmpty {
                        DiagnosticsSummary(model: hardware, tests: HardwareTest.hardware)
                    }
                    section(title: "Sensores", icon: "sensor.fill",
                            text: "Acelerómetro, giroscopio, brújula, barómetro, GPS, micrófono y Face ID. Los permisos se piden solo al llegar a cada prueba.",
                            model: sensors, tests: HardwareTest.sensors)
                    if !sensors.results.isEmpty {
                        DiagnosticsSummary(model: sensors, tests: HardwareTest.sensors)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Comprar o vender", systemImage: "arrow.left.arrow.right.circle").font(.headline)
                        Text("Hardware, sensores y rendimiento seguidos, con un PDF al final para enseñar el estado del iPhone.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        Button { saleCheck = true } label: {
                            Label("Empezar modo comprar o vender", systemImage: "checklist").frame(maxWidth: .infinity).padding(.vertical, 4)
                        }
                        .buttonStyle(.glass)
                    }
                    .glassCard()
                    .fullScreenCover(isPresented: $saleCheck) { SaleCheckView { saleCheck = false } }
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .background { AppBackground() }
            .navigationTitle("Pruebas")
            .fullScreenCover(isPresented: Binding(get: { running != nil }, set: { if !$0 { running = nil } })) {
                if let tests = running {
                    GuidedChecklist(model: tests == HardwareTest.sensors ? sensors : hardware, tests: tests) { running = nil }
                }
            }
        }
    }

    private func testLink<Destination: View>(_ title: LocalizedStringKey, detail: LocalizedStringKey, icon: String, tint: Color,
                                             @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink(destination: destination) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.title3).foregroundStyle(tint).frame(width: 30).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.semibold))
                    Text(detail).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary).accessibilityHidden(true)
            }
            .padding(.vertical, 8)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private func section(title: LocalizedStringKey, icon: String, text: LocalizedStringKey,
                         model: DiagnosticsModel, tests: [HardwareTest]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon).font(.headline)
            Text(text).font(.subheadline).foregroundStyle(.secondary)
            Button {
                model.reset()
                running = tests
            } label: {
                Label(model.results.isEmpty ? String(localized: "Empezar chequeo") : String(localized: "Repetir chequeo"), systemImage: "stethoscope")
                    .frame(maxWidth: .infinity).padding(.vertical, 4)
            }
            .buttonStyle(.glassProminent)
        }
        .glassCard()
    }
}

struct DiagnosticsSummary: View {
    let model: DiagnosticsModel
    var tests: [HardwareTest] = HardwareTest.hardware

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Resumen").font(.headline)
            if let date = model.lastRun {
                Text(date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
            }
            ForEach(tests) { test in
                HStack {
                    Label(test.title, systemImage: test.icon)
                    Spacer()
                    if let result = model.results[test] {
                        Label(result.label, systemImage: result.icon)
                            .foregroundStyle(result.tint)
                            .fontWeight(.semibold)
                    } else {
                        Text("Sin hacer").foregroundStyle(.secondary)
                    }
                }
                .font(.subheadline)
                .accessibilityElement(children: .combine)
            }
            let fails = model.results.values.filter { $0 == .fails }.count
            if fails > 0 {
                Text("Si algo falla, prueba otra vez tras reiniciar el iPhone. Si sigue fallando, consulta con Apple o un servicio técnico autorizado.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .glassCard()
    }
}

/// Recorrido de pantalla completa: una prueba por pantalla y el resumen al final.
struct GuidedChecklist: View {
    let model: DiagnosticsModel
    var tests: [HardwareTest] = HardwareTest.hardware
    var onClose: () -> Void
    @State private var step = 0

    init(model: DiagnosticsModel, tests: [HardwareTest] = HardwareTest.hardware, onClose: @escaping () -> Void) {
        self.model = model
        self.tests = tests
        self.onClose = onClose
    }

    var body: some View {
        if step < tests.count {
            let test = tests[step]
            TestScreen(test: test, onClose: onClose) { result in
                model.mark(test, result)
                withAnimation { step += 1 }
            }
            .id(test)
        } else {
            NavigationStack {
                ScrollView { DiagnosticsSummary(model: model, tests: tests).padding() }
                    .background { AppBackground() }
                    .navigationTitle("Resumen")
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Listo", action: onClose) }
                    }
            }
        }
    }
}

/// Una prueba: contenido propio arriba, instrucciones y los botones de resultado abajo.
private struct TestScreen: View {
    let test: HardwareTest
    var onClose: () -> Void
    var onResult: (TestResult) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label(test.title, systemImage: test.icon).font(.headline)
                Spacer()
                Button("Salir", action: onClose)
            }
            .padding()

            Group {
                switch test {
                case .pixels: PixelsTest()
                case .multitouch: MultitouchTest()
                case .speakers: SpeakersTest()
                case .vibration: VibrationTest()
                case .cameras: CamerasTest()
                case .accelerometer: AccelerometerTest()
                case .gyroscope: GyroscopeTest()
                case .compass: CompassTest()
                case .barometer: BarometerTest()
                case .gps: GPSTest()
                case .microphone: MicLevelTest()
                case .faceID: BiometricTest()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 12) {
                Text(test.instructions).font(.subheadline).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 10) {
                    Button { onResult(.fails) } label: {
                        Label("Falla", systemImage: "xmark").frame(maxWidth: .infinity).padding(.vertical, 4)
                    }
                    .buttonStyle(.glass).tint(.red)
                    Button { onResult(.works) } label: {
                        Label("Funciona", systemImage: "checkmark").frame(maxWidth: .infinity).padding(.vertical, 4)
                    }
                    .buttonStyle(.glassProminent).tint(.green)
                }
                Button("Omitir esta prueba") { onResult(.skipped) }
                    .font(.footnote)
            }
            .padding()
        }
        .background { AppBackground() }
    }
}

// MARK: - Pruebas

private struct PixelsTest: View {
    private let colors: [Color] = [.red, .green, .blue, .white, .black]
    @State private var index = 0
    @State private var fullScreen = false

    var body: some View {
        VStack(spacing: 16) {
            RoundedRectangle(cornerRadius: 20).fill(colors[index])
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(.secondary.opacity(0.4)))
                .padding(.horizontal)
                .onTapGesture { index = (index + 1) % colors.count }
                .accessibilityLabel("Muestra de color")
                .accessibilityAddTraits(.isButton)
            Button("Ver a pantalla completa") { fullScreen = true }
                .buttonStyle(.glass)
        }
        .fullScreenCover(isPresented: $fullScreen) {
            colors[index]
                .ignoresSafeArea()
                .statusBarHidden()
                .persistentSystemOverlays(.hidden)
                .onTapGesture {
                    if index == colors.count - 1 { fullScreen = false }
                    index = (index + 1) % colors.count
                }
        }
    }
}

private struct MultitouchTest: View {
    @State private var points: [CGPoint] = []
    @State private var maxTouches = 0

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20).fill(.ultraThinMaterial)
            ForEach(Array(points.enumerated()), id: \.offset) { _, point in
                Circle().fill(.tint.opacity(0.5)).frame(width: 70, height: 70).position(point)
            }
            TouchCanvas(points: $points, maxTouches: $maxTouches)
            VStack {
                Text("Dedos ahora: \(points.count)").font(.headline)
                Text("Máximo a la vez: \(maxTouches)").font(.subheadline).foregroundStyle(.secondary)
                Spacer()
            }
            .padding()
            .allowsHitTesting(false)
        }
        .padding(.horizontal)
    }
}

private struct SpeakersTest: View {
    @State private var tone = TonePlayer()
    @State private var mic = MicTester()

    var body: some View {
        VStack(spacing: 14) {
            Text("Gira el iPhone en horizontal para distinguir los dos altavoces.")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            HStack(spacing: 10) {
                toneButton("Izquierda", pan: -1)
                toneButton("Ambos", pan: 0)
                toneButton("Derecha", pan: 1)
            }
            Divider().padding(.vertical, 4)
            Button {
                Task { await mic.recordAndPlay() }
            } label: {
                Label(micLabel, systemImage: "mic.fill").frame(maxWidth: .infinity).padding(.vertical, 4)
            }
            .buttonStyle(.glass)
            .disabled(mic.state == .recording || mic.state == .playing)
            if mic.state == .denied {
                Text("Sin permiso de micrófono: actívalo en Ajustes › iOptimize › Micrófono para esta prueba.")
                    .font(.footnote).foregroundStyle(.orange)
            }
        }
        .padding()
        .onDisappear { tone.stop() }
    }

    private var micLabel: LocalizedStringKey {
        switch mic.state {
        case .recording: "Grabando 3 s…"
        case .playing: "Reproduciendo…"
        default: "Grabar 3 s y escuchar"
        }
    }

    private func toneButton(_ title: LocalizedStringKey, pan: Float) -> some View {
        Button { tone.play(pan: pan) } label: {
            Text(title).frame(maxWidth: .infinity).padding(.vertical, 4)
        }
        .buttonStyle(.glass)
    }
}

private struct VibrationTest: View {
    @State private var taps = 0

    var body: some View {
        Button {
            taps += 1
        } label: {
            Label("Vibrar", systemImage: "iphone.radiowaves.left.and.right")
                .font(.title2.weight(.semibold))
                .padding(.horizontal, 30).padding(.vertical, 14)
        }
        .buttonStyle(.glassProminent)
        .sensoryFeedback(.impact(weight: .heavy), trigger: taps)
    }
}

private struct CamerasTest: View {
    @State private var camera = CameraTester()

    var body: some View {
        VStack(spacing: 12) {
            switch camera.access {
            case .unknown:
                ProgressView()
            case .denied:
                ContentUnavailableView("Sin permiso de cámara", systemImage: "camera.badge.ellipsis",
                                       description: Text("Actívalo en Ajustes › iOptimize › Cámara para esta prueba."))
            case .granted:
                if let device = camera.current {
                    CameraPreview(session: camera.session)
                        .clipShape(.rect(cornerRadius: 20))
                        .padding(.horizontal)
                        .accessibilityLabel("Vista de la cámara")
                    Text(camera.name(device)).font(.subheadline.weight(.semibold))
                    if camera.devices.count > 1 {
                        Button("Siguiente cámara (\(camera.index + 1) de \(camera.devices.count))") { camera.next() }
                            .buttonStyle(.glass)
                    }
                } else {
                    ContentUnavailableView("No hay cámaras", systemImage: "camera",
                                           description: Text("Este dispositivo no tiene cámaras que probar (por ejemplo, el simulador)."))
                }
            }
        }
        .task { await camera.prepare() }
        .onDisappear { camera.stop() }
    }
}
