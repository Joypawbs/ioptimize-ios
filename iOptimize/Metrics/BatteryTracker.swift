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
    /// % por minuto mientras carga, por debajo del 80 %. nil = «calculando…» o no está cargando.
    var chargePerMinute: Double? = nil
    var chargeSpeed: ChargeSpeed? { chargePerMinute.map(ChargeSpeed.init(perMinute:)) }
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
    fileprivate var chargeChanges: [(date: Date, level: Double)] = []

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
                              thermal: info.thermalState, drainPerHour: drainPerHour(),
                              chargePerMinute: Self.chargeRate(chargeChanges))
    }

    private func record(level: Double?, state: UIDevice.BatteryState) {
        recordCharge(level: level, state: state)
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


// MARK: - Velocidad de carga

extension BatteryTracker {
    /// Igual que la descarga: solo cuentan los cambios reales del nivel. Por encima del 80 % iOS
    /// frena la carga a propósito (carga optimizada), así que ahí no se mide.
    fileprivate func recordCharge(level: Double?, state: UIDevice.BatteryState) {
        guard let level, state == .charging, level < 0.8 else {
            chargeChanges.removeAll()
            return
        }
        if chargeChanges.last?.level != level {
            chargeChanges.append((Date(), level))
            if chargeChanges.count > 12 { chargeChanges.removeFirst() }
        }
    }

    /// % por minuto entre el primer y el último cambio; hacen falta 3 cambios.
    nonisolated static func chargeRate(_ changes: [(date: Date, level: Double)]) -> Double? {
        guard changes.count >= 3, let first = changes.first, let last = changes.last else { return nil }
        let minutes = last.date.timeIntervalSince(first.date) / 60
        let gained = (last.level - first.level) * 100
        guard minutes > 0, gained > 0 else { return nil }
        return gained / minutes
    }
}

/// Clasificación orientativa de la velocidad de carga, por debajo del 80 %.
/// Umbrales de la app: 0,4 %/min son unas 4 h del 0 al 100 %; 1 %/min, menos de 2 h.
/// Usar el iPhone mientras carga, el calor o un cable dañado también la bajan.
enum ChargeSpeed: Equatable {
    case slow, normal, fast

    init(perMinute rate: Double) {
        self = rate < 0.4 ? .slow : (rate < 1 ? .normal : .fast)
    }

    var label: String {
        switch self {
        case .slow: String(localized: "Lenta")
        case .normal: String(localized: "Normal")
        case .fast: String(localized: "Rápida")
        }
    }
}
