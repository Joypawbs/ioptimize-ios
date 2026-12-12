import Foundation
import SwiftUI

/// Pruebas guiadas de hardware. La app no decide si algo funciona: muestra o reproduce algo
/// y la persona lo marca. Así el resultado es lo que se vio y se oyó, no una suposición.
enum HardwareTest: String, CaseIterable, Identifiable {
    case pixels, multitouch, speakers, vibration, cameras
    case accelerometer, gyroscope, compass, barometer, gps, microphone, faceID
    var id: String { rawValue }

    /// El chequeo de hardware y el de sensores son dos recorridos separados.
    static let hardware: [HardwareTest] = [.pixels, .multitouch, .speakers, .vibration, .cameras]
    static let sensors: [HardwareTest] = [.accelerometer, .gyroscope, .compass, .barometer, .gps, .microphone, .faceID]

    var title: LocalizedStringKey {
        switch self {
        case .pixels: "Píxeles de la pantalla"
        case .multitouch: "Multitáctil"
        case .speakers: "Altavoces y micrófono"
        case .vibration: "Vibración"
        case .cameras: "Cámaras"
        case .accelerometer: "Acelerómetro"
        case .gyroscope: "Giroscopio"
        case .compass: "Brújula"
        case .barometer: "Barómetro"
        case .gps: "GPS"
        case .microphone: "Micrófono"
        case .faceID: "Face ID"
        }
    }

    /// El mismo título como texto (para el informe en PDF).
    var plainTitle: String {
        switch self {
        case .pixels: String(localized: "Píxeles de la pantalla")
        case .multitouch: String(localized: "Multitáctil")
        case .speakers: String(localized: "Altavoces y micrófono")
        case .vibration: String(localized: "Vibración")
        case .cameras: String(localized: "Cámaras")
        case .accelerometer: String(localized: "Acelerómetro")
        case .gyroscope: String(localized: "Giroscopio")
        case .compass: String(localized: "Brújula")
        case .barometer: String(localized: "Barómetro")
        case .gps: "GPS"
        case .microphone: String(localized: "Micrófono")
        case .faceID: "Face ID"
        }
    }

    var icon: String {
        switch self {
        case .pixels: "square.grid.3x3.fill"
        case .multitouch: "hand.point.up.left.fill"
        case .speakers: "speaker.wave.3.fill"
        case .vibration: "iphone.radiowaves.left.and.right"
        case .cameras: "camera.fill"
        case .accelerometer: "move.3d"
        case .gyroscope: "gyroscope"
        case .compass: "location.north.line.fill"
        case .barometer: "barometer"
        case .gps: "location.fill"
        case .microphone: "waveform"
        case .faceID: "faceid"
        }
    }

    var instructions: LocalizedStringKey {
        switch self {
        case .pixels: "Toca la pantalla para cambiar de color. Busca puntos que no cambien, manchas o líneas."
        case .multitouch: "Pon varios dedos a la vez y muévelos. Cada dedo debe tener su círculo y seguirlo sin saltos."
        case .speakers: "Escucha el tono por cada altavoz. Luego graba unos segundos y escúchalos: la grabación no se guarda."
        case .vibration: "Toca el botón y fíjate si el iPhone vibra con cada golpe."
        case .cameras: "Mira la imagen de cada cámara. Debe verse nítida, sin manchas ni negro."
        case .accelerometer: "Inclina el iPhone hacia los lados: la burbuja y los valores deben moverse con suavidad. Quieto y plano, Z debe marcar cerca de −1 g."
        case .gyroscope: "Gira el iPhone sobre sí mismo: los valores de giro deben subir al moverlo y volver a cerca de 0 al parar."
        case .compass: "Gira despacio sobre ti mismo: el rumbo debe cambiar de forma pareja. Si salta, aléjate de imanes o metal."
        case .barometer: "Mira la presión del aire. Sube o baja unas escaleras: la altura relativa debe cambiar unos metros."
        case .gps: "Mejor al aire libre. Debe aparecer tu posición y la precisión bajar a unas decenas de metros o menos."
        case .microphone: "Habla o aplaude cerca del iPhone: la barra debe subir con el sonido. No se graba nada."
        case .faceID: "Toca el botón y mira al iPhone (o usa Touch ID). Debe reconocerte."
        }
    }
}

enum TestResult: String {
    case works, fails, skipped

    var label: LocalizedStringKey {
        switch self {
        case .works: "Funciona"
        case .fails: "Falla"
        case .skipped: "Omitida"
        }
    }

    var icon: String {
        switch self {
        case .works: "checkmark.circle.fill"
        case .fails: "xmark.octagon.fill"
        case .skipped: "minus.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .works: .green
        case .fails: .red
        case .skipped: .gray
        }
    }
}

@MainActor
@Observable
final class DiagnosticsModel {
    var results: [HardwareTest: TestResult] = [:]
    var lastRun: Date?

    func finished(_ tests: [HardwareTest]) -> Bool { tests.allSatisfy { results[$0] != nil } }

    func mark(_ test: HardwareTest, _ result: TestResult) {
        results[test] = result
        lastRun = Date()
    }

    func reset() {
        results = [:]
        lastRun = nil
    }
}
