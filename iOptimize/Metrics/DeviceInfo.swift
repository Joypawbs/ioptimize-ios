import Darwin
import Foundation

/// Identificador de modelo que da el kernel (por ejemplo «iPhone17,1»).
/// No se traduce a nombre comercial: esa tabla habría que inventarla o mantenerla a mano y
/// quedaría mal con cada iPhone nuevo. Se muestra tal cual, que es el dato real.
func modelIdentifier() -> String {
    // En el simulador utsname devuelve la arquitectura del Mac («arm64»); el modelo simulado
    // viene en una variable de entorno.
    if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] {
        return String(localized: "\(simulated) (simulador)")
    }
    var info = utsname()
    uname(&info)
    // `machine` es una tupla de CChar de tamaño fijo: se lee como cadena C terminada en 0.
    return withUnsafeBytes(of: &info.machine) { raw in
        String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
    }
}
