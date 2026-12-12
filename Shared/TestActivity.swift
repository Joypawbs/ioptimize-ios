import ActivityKit
import Foundation

/// Actividad en vivo (pantalla bloqueada y Dynamic Island) mientras corre una prueba larga.
/// Es local: la app la actualiza mientras está abierta, sin notificaciones push.
struct TestActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// 0…1
        var progress: Double
        /// Qué está midiendo ahora, ya traducido por la app.
        var phase: String
        var finished: Bool
    }

    /// Nombre de la prueba, ya traducido.
    var testName: String
}
