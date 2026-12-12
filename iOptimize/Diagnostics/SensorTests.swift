import AVFoundation
import CoreLocation
import CoreMotion
import LocalAuthentication
import SwiftUI

// Pantallas de las pruebas de sensores. Cada una muestra lo que el sensor lee en vivo; la persona
// juzga si responde bien. Nada se guarda ni sale del iPhone (la posición del GPS tampoco).

/// Fila de un valor en vivo, legible con VoiceOver y con letra grande.
private struct LiveValue: View {
    let label: LocalizedStringKey
    let value: String

    var body: some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value).font(.body.monospacedDigit().weight(.semibold))
        }
        .accessibilityElement(children: .combine)
    }
}

private struct SensorPanel<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 12) { content }
            .glassCard()
            .padding(.horizontal)
    }
}

private struct Unavailable: View {
    let text: LocalizedStringKey
    var body: some View {
        ContentUnavailableView("No disponible", systemImage: "sensor", description: Text(text))
    }
}

private func fmt(_ value: Double, _ decimals: Int = 2) -> String {
    String(format: "%+.\(decimals)f", value)
}

// MARK: - Acelerómetro

struct AccelerometerTest: View {
    @State private var motion = CMMotionManager()
    @State private var a = CMAcceleration(x: 0, y: 0, z: 0)

    var body: some View {
        Group {
            if motion.isAccelerometerAvailable {
                VStack(spacing: 16) {
                    // Nivel de burbuja: se mueve con la inclinación
                    ZStack {
                        Circle().stroke(.secondary.opacity(0.4), lineWidth: 2)
                        Circle().fill(.tint).frame(width: 28, height: 28)
                            .offset(x: max(-1, min(1, a.x)) * 70, y: max(-1, min(1, -a.y)) * 70)
                    }
                    .frame(width: 170, height: 170)
                    .accessibilityHidden(true)
                    SensorPanel {
                        LiveValue(label: "X", value: "\(fmt(a.x)) g")
                        LiveValue(label: "Y", value: "\(fmt(a.y)) g")
                        LiveValue(label: "Z", value: "\(fmt(a.z)) g")
                    }
                }
            } else {
                Unavailable(text: "Este dispositivo no tiene acelerómetro (por ejemplo, el simulador).")
            }
        }
        .onAppear {
            guard motion.isAccelerometerAvailable else { return }
            motion.accelerometerUpdateInterval = 1 / 20
            motion.startAccelerometerUpdates(to: .main) { data, _ in if let data { a = data.acceleration } }
        }
        .onDisappear { motion.stopAccelerometerUpdates() }
    }
}

// MARK: - Giroscopio

struct GyroscopeTest: View {
    @State private var motion = CMMotionManager()
    @State private var r = CMRotationRate(x: 0, y: 0, z: 0)

    var body: some View {
        Group {
            if motion.isGyroAvailable {
                SensorPanel {
                    LiveValue(label: "X", value: "\(fmt(r.x)) rad/s")
                    LiveValue(label: "Y", value: "\(fmt(r.y)) rad/s")
                    LiveValue(label: "Z", value: "\(fmt(r.z)) rad/s")
                }
            } else {
                Unavailable(text: "Este dispositivo no tiene giroscopio (por ejemplo, el simulador).")
            }
        }
        .onAppear {
            guard motion.isGyroAvailable else { return }
            motion.gyroUpdateInterval = 1 / 20
            motion.startGyroUpdates(to: .main) { data, _ in if let data { r = data.rotationRate } }
        }
        .onDisappear { motion.stopGyroUpdates() }
    }
}

// MARK: - Brújula y GPS

@MainActor
@Observable
final class LocationReader: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    var heading: CLHeading?
    var location: CLLocation?
    var status: CLAuthorizationStatus = .notDetermined

    override init() {
        super.init()
        manager.delegate = self
        status = manager.authorizationStatus
    }

    /// La brújula magnética no necesita permiso de ubicación.
    func startHeading() {
        guard CLLocationManager.headingAvailable() else { return }
        manager.startUpdatingHeading()
    }

    /// El GPS sí: se pide aquí, al abrir la prueba, y solo «mientras se usa la app».
    func startLocation() {
        manager.desiredAccuracy = kCLLocationAccuracyBest
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        manager.startUpdatingLocation()
    }

    func stop() {
        manager.stopUpdatingHeading()
        manager.stopUpdatingLocation()
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        Task { @MainActor in self.heading = newHeading }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let last = locations.last
        Task { @MainActor in self.location = last }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in self.status = status }
    }
}

struct CompassTest: View {
    @State private var reader = LocationReader()

    var body: some View {
        Group {
            if CLLocationManager.headingAvailable() {
                VStack(spacing: 16) {
                    let degrees = reader.heading?.magneticHeading ?? 0
                    Image(systemName: "location.north.line.fill")
                        .font(.system(size: 90))
                        .rotationEffect(.degrees(-degrees))
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                    SensorPanel {
                        LiveValue(label: "Rumbo magnético", value: reader.heading.map { String(format: "%.0f°", $0.magneticHeading) } ?? "—")
                        LiveValue(label: "Precisión", value: reader.heading.map { String(format: "±%.0f°", $0.headingAccuracy) } ?? "—")
                    }
                }
            } else {
                Unavailable(text: "Este dispositivo no tiene brújula (por ejemplo, el simulador).")
            }
        }
        .onAppear { reader.startHeading() }
        .onDisappear { reader.stop() }
    }
}

struct GPSTest: View {
    @State private var reader = LocationReader()

    var body: some View {
        Group {
            if reader.status == .denied || reader.status == .restricted {
                ContentUnavailableView("Sin permiso de ubicación", systemImage: "location.slash",
                                       description: Text("Actívalo en Ajustes › iOptimize › Ubicación para esta prueba."))
            } else {
                SensorPanel {
                    LiveValue(label: "Latitud", value: reader.location.map { String(format: "%.4f", $0.coordinate.latitude) } ?? "—")
                    LiveValue(label: "Longitud", value: reader.location.map { String(format: "%.4f", $0.coordinate.longitude) } ?? "—")
                    LiveValue(label: "Precisión", value: reader.location.map { String(format: "±%.0f m", $0.horizontalAccuracy) } ?? String(localized: "Buscando…"))
                    LiveValue(label: "Altitud", value: reader.location.map { String(format: "%.0f m", $0.altitude) } ?? "—")
                    Text("La posición solo se muestra aquí: no se guarda ni sale del iPhone.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .onAppear { reader.startLocation() }
        .onDisappear { reader.stop() }
    }
}

// MARK: - Barómetro

struct BarometerTest: View {
    @State private var altimeter = CMAltimeter()
    @State private var pressure: Double?
    @State private var altitude: Double?
    @State private var denied = false

    var body: some View {
        Group {
            if !CMAltimeter.isRelativeAltitudeAvailable() {
                Unavailable(text: "Este dispositivo no tiene barómetro (por ejemplo, el simulador).")
            } else if denied {
                ContentUnavailableView("Sin permiso de movimiento", systemImage: "figure.walk",
                                       description: Text("Actívalo en Ajustes › iOptimize › Movimiento y forma física para esta prueba."))
            } else {
                SensorPanel {
                    LiveValue(label: "Presión", value: pressure.map { String(format: "%.2f kPa", $0) } ?? "—")
                    LiveValue(label: "Altura relativa", value: altitude.map { String(format: "%+.1f m", $0) } ?? "—")
                }
            }
        }
        .onAppear {
            guard CMAltimeter.isRelativeAltitudeAvailable() else { return }
            // Pide el permiso de Movimiento la primera vez
            altimeter.startRelativeAltitudeUpdates(to: .main) { data, error in
                if error != nil, CMAltimeter.authorizationStatus() == .denied { denied = true }
                if let data {
                    pressure = data.pressure.doubleValue
                    altitude = data.relativeAltitude.doubleValue
                }
            }
        }
        .onDisappear { altimeter.stopRelativeAltitudeUpdates() }
    }
}

// MARK: - Micrófono

@MainActor
@Observable
final class MicLevel {
    private(set) var level: Double = 0 // 0…1
    private(set) var denied = false
    private var recorder: AVAudioRecorder?
    private var timer: Timer?

    func start() async {
        guard await AVAudioApplication.requestRecordPermission() else { denied = true; return }
        try? AVAudioSession.sharedInstance().setCategory(.record)
        try? AVAudioSession.sharedInstance().setActive(true)
        // Se «graba» a /dev/null solo para leer el nivel: no queda ningún archivo
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatAppleLossless, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1]
        guard let recorder = try? AVAudioRecorder(url: URL(fileURLWithPath: "/dev/null"), settings: settings) else { return }
        recorder.isMeteringEnabled = true
        recorder.record()
        self.recorder = recorder
        timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let recorder = self.recorder else { return }
                recorder.updateMeters()
                let db = Double(recorder.averagePower(forChannel: 0)) // −160…0 dB
                self.level = max(0, min(1, (db + 60) / 60))
            }
        }
    }

    func stop() {
        timer?.invalidate()
        recorder?.stop()
        recorder = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

struct MicLevelTest: View {
    @State private var mic = MicLevel()

    var body: some View {
        Group {
            if mic.denied {
                ContentUnavailableView("Sin permiso de micrófono", systemImage: "mic.slash",
                                       description: Text("Actívalo en Ajustes › iOptimize › Micrófono para esta prueba."))
            } else {
                SensorPanel {
                    ProgressView(value: mic.level) { Text("Nivel de sonido") }
                        .tint(mic.level > 0.8 ? .red : .green)
                        .accessibilityValue(Text("\(Int(mic.level * 100)) %"))
                }
            }
        }
        .task { await mic.start() }
        .onDisappear { mic.stop() }
    }
}

// MARK: - Face ID / Touch ID

struct BiometricTest: View {
    @State private var result: Bool?
    @State private var message: String?

    private var biometry: LABiometryType {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        return context.biometryType
    }

    var body: some View {
        VStack(spacing: 16) {
            if biometry == .none {
                Unavailable(text: "No hay Face ID ni Touch ID configurado en este dispositivo.")
            } else {
                Image(systemName: biometry == .touchID ? "touchid" : "faceid")
                    .font(.system(size: 80))
                    .foregroundStyle(result == true ? Color.green : (result == false ? Color.red : Color.secondary))
                    .accessibilityHidden(true)
                Button {
                    Task { await authenticate() }
                } label: {
                    Label(biometry == .touchID ? String(localized: "Probar Touch ID") : String(localized: "Probar Face ID"), systemImage: "lock.open")
                        .padding(.horizontal, 20).padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                if let message {
                    Text(message).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
            }
        }
        .padding()
    }

    private func authenticate() async {
        let context = LAContext()
        do {
            let ok = try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                                                      localizedReason: String(localized: "Comprobar que el sensor te reconoce"))
            result = ok
            message = ok ? String(localized: "Te reconoció.") : nil
        } catch {
            result = false
            message = String(localized: "No te reconoció o se canceló. Puedes intentarlo otra vez.")
        }
    }
}
