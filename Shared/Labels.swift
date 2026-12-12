import Foundation
import UIKit

// Nombres de estados del sistema. Están en Shared/ porque los usan la app y el widget.

extension ProcessInfo.ThermalState {
    var label: String {
        switch self {
        case .nominal: String(localized: "Normal")
        case .fair: String(localized: "Tibio")
        case .serious: String(localized: "Caliente")
        case .critical: String(localized: "Crítico")
        @unknown default: String(localized: "Desconocido")
        }
    }
}

extension UIDevice.BatteryState {
    var label: String {
        switch self {
        case .charging: String(localized: "Cargando")
        case .full: String(localized: "Llena")
        case .unplugged: String(localized: "Con batería")
        case .unknown: String(localized: "No disponible")
        @unknown default: String(localized: "No disponible")
        }
    }
}
