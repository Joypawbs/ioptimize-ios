import Foundation
import UIKit

// iOS no deja leer la salud de la batería, sus ciclos ni los vatios que consume cada app.
// Sí da: nivel, si está cargando, Modo de bajo consumo y estado térmico. Con eso se calcula
// el ritmo de descarga y el tiempo restante, solo cuando hay datos suficientes.

struct BatteryReading {
    /// 0…1, o nil si el dispositivo no lo informa (simulador).
    var level: Double?
    var state: UIDevice.BatteryState
    var lowPowerMode: Bool
    var thermal: ProcessInfo.ThermalState
    /// % por hora mientras no carga. nil = «calculando…».
    var drainPerHour: Double?
    /// Horas restantes al ritmo actual. nil si aún no hay ritmo.
    var hoursLeft: Double? {
        guard let level, let drainPerHour, drainPerHour > 0.1 else { return nil }
        return level * 100 / drainPerHour
    }
}

@MainActor
final class BatteryTracker {
    /// Solo se guardan los momentos en que el nivel CAMBIA. El nivel viene redondeado
    /// (en muchos iPhone, a pasos de 5 %), así que medir cada X minutos daría ruido; medir
    /// entre cambios reales da el ritmo verdadero.
    private var changes: [(date: Date, level: Double)] = []

    init() {
        UIDevice.current.isBatteryMonitoringEnabled = true
    }

    func read() -> BatteryReading {
        let device = UIDevice.current
        let raw = Double(device.batteryLevel)
        let level: Double? = raw < 0 ? nil : raw
        let state = device.batteryState
        record(level: level, state: state)
        let info = ProcessInfo.processInfo
        return BatteryReading(level: level, state: state, lowPowerMode: info.isLowPowerModeEnabled,
                              thermal: info.thermalState, drainPerHour: drainPerHour())
    }

    private func record(level: Double?, state: UIDevice.BatteryState) {
        guard let level, state == .unplugged else {
            // Al enchufarlo el ritmo anterior ya no vale: se empieza de cero.
            changes.removeAll()
            return
        }
        if changes.last?.level != level {
            changes.append((Date(), level))
            if changes.count > 12 { changes.removeFirst() }
        }
    }

    /// Hacen falta al menos 3 cambios (2 intervalos completos). El primer cambio se usa solo como
    /// punto de partida porque no sabemos cuánto llevaba el nivel en ese valor antes de abrir la app.
    private func drainPerHour() -> Double? {
        guard changes.count >= 3, let first = changes.first, let last = changes.last else { return nil }
        let hours = last.date.timeIntervalSince(first.date) / 3600
        let dropped = (first.level - last.level) * 100
        guard hours > 0, dropped > 0 else { return nil }
        return dropped / hours
    }
}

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
