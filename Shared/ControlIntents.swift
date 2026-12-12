import AppIntents
import Foundation

/// A dónde lleva el control del Centro de control.
enum ControlDestination: String, AppEnum {
    case hoy, prueba

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Destino"
    static let caseDisplayRepresentations: [ControlDestination: DisplayRepresentation] = [
        .hoy: "Hoy",
        .prueba: "Prueba de rendimiento",
    ]
}

/// Abre iOptimize en Hoy o empezando la prueba de rendimiento. Está en Shared/ porque el control
/// vive en la extensión de widgets, pero el sistema lo ejecuta dentro de la app al abrirla.
/// El destino se deja en el App Group y la app lo lee (y lo borra) al ponerse activa.
struct OpenIOptimizeIntent: AppIntent {
    static let title: LocalizedStringResource = "Abrir iOptimize"
    static let description = IntentDescription("Abre iOptimize en Hoy o empieza una prueba de rendimiento.")
    static let openAppWhenRun = true

    @Parameter(title: "Destino", default: .hoy)
    var destination: ControlDestination

    init() {}
    init(destination: ControlDestination) { self.destination = destination }

    func perform() async throws -> some IntentResult {
        ControlRequest.save(destination)
        return .result()
    }
}

enum ControlRequest {
    private static let key = "destinoControl"

    static func save(_ destination: ControlDestination) {
        UserDefaults(suiteName: SharedSnapshot.appGroup)?.set(destination.rawValue, forKey: key)
    }

    /// Lee el destino pendiente y lo borra para que no se repita.
    static func take() -> ControlDestination? {
        let defaults = UserDefaults(suiteName: SharedSnapshot.appGroup)
        guard let raw = defaults?.string(forKey: key) else { return nil }
        defaults?.removeObject(forKey: key)
        return ControlDestination(rawValue: raw)
    }
}
