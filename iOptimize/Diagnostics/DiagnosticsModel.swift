import Foundation
import SwiftUI

/// Pruebas guiadas de hardware. La app no decide si algo funciona: muestra o reproduce algo
/// y la persona lo marca. Así el resultado es lo que se vio y se oyó, no una suposición.
enum HardwareTest: String, CaseIterable, Identifiable {
    case pixels, multitouch, speakers, vibration, cameras
    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .pixels: "Píxeles de la pantalla"
        case .multitouch: "Multitáctil"
        case .speakers: "Altavoces y micrófono"
        case .vibration: "Vibración"
        case .cameras: "Cámaras"
        }
    }

    var icon: String {
        switch self {
        case .pixels: "square.grid.3x3.fill"
        case .multitouch: "hand.point.up.left.fill"
        case .speakers: "speaker.wave.3.fill"
        case .vibration: "iphone.radiowaves.left.and.right"
        case .cameras: "camera.fill"
        }
    }

    var instructions: LocalizedStringKey {
        switch self {
        case .pixels: "Toca la pantalla para cambiar de color. Busca puntos que no cambien, manchas o líneas."
        case .multitouch: "Pon varios dedos a la vez y muévelos. Cada dedo debe tener su círculo y seguirlo sin saltos."
        case .speakers: "Escucha el tono por cada altavoz. Luego graba unos segundos y escúchalos: la grabación no se guarda."
        case .vibration: "Toca el botón y fíjate si el iPhone vibra con cada golpe."
        case .cameras: "Mira la imagen de cada cámara. Debe verse nítida, sin manchas ni negro."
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

    var finished: Bool { results.count == HardwareTest.allCases.count }

    func mark(_ test: HardwareTest, _ result: TestResult) {
        results[test] = result
        if finished { lastRun = Date() }
    }

    func reset() {
        results = [:]
        lastRun = nil
    }
}
