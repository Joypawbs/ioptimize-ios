import Foundation
import SwiftUI

// Una app de iOS no puede cerrar otras apps, liberar su RAM ni activar el Modo de bajo consumo.
// Por eso «optimizar» aquí significa: detectar qué está frenando el iPhone con datos reales y
// decir exactamente dónde arreglarlo en Ajustes. No hay botones de «acelerar» falsos.

enum Severity: Int, Comparable {
    case ok, info, warning, critical
    static func < (a: Severity, b: Severity) -> Bool { a.rawValue < b.rawValue }

    var tint: Color {
        switch self {
        case .ok: .green
        case .info: .blue
        case .warning: .orange
        case .critical: .red
        }
    }
}

struct Recommendation: Identifiable {
    let id: String
    let icon: String
    let title: String
    let detail: String
    let severity: Severity
    /// Ruta en la app Ajustes, si la solución está ahí.
    var path: String? = nil
}

/// Lo que el Advisor necesita para decidir. Sale del Monitor con la app abierta, o de una lectura
/// suelta (Siri, Atajos) donde no hay historial de CPU y esa regla simplemente no aplica.
struct AdvisorInput {
    var battery: BatteryReading
    var memory: MemoryReading?
    var storage: StorageReading?
    var uptime: TimeInterval
    var averageCPU: Double?

    @MainActor
    static func current() -> AdvisorInput {
        AdvisorInput(battery: BatteryTracker().read(), memory: readMemory(), storage: readStorage(),
                     uptime: timeSinceBoot(), averageCPU: nil)
    }
}

@MainActor
enum Advisor {
    static func recommendations(for m: Monitor) -> [Recommendation] {
        recommendations(for: AdvisorInput(battery: m.battery, memory: m.memory, storage: m.storage,
                                          uptime: m.uptime, averageCPU: m.averageCPU(last: 15)))
    }

    static func recommendations(for m: AdvisorInput) -> [Recommendation] {
        var list: [Recommendation] = []
        let battery = m.battery

        switch battery.thermal {
        case .critical, .serious:
            list.append(.init(
                id: "calor", icon: "thermometer.sun.fill", title: String(localized: "El iPhone está caliente"),
                detail: String(localized: "iOS ya está bajando la velocidad de CPU y GPU para enfriarse. Quítale la funda, sácalo del sol y cierra juegos, cámara o navegación hasta que baje."),
                severity: battery.thermal == .critical ? .critical : .warning))
        case .fair:
            list.append(.init(
                id: "tibio", icon: "thermometer.medium", title: String(localized: "Temperatura algo alta"),
                detail: String(localized: "Todavía rinde normal. Si sigue subiendo, iOS empezará a limitar el rendimiento."),
                severity: .info))
        default: break
        }

        if battery.lowPowerMode {
            list.append(.init(
                id: "bajoconsumo-on", icon: "battery.25percent", title: String(localized: "Modo de bajo consumo activo"),
                detail: String(localized: "Ahorra batería limitando CPU, GPU y tareas en segundo plano. Es normal que todo vaya un poco más lento."),
                severity: .info, path: String(localized: "Ajustes › Batería › Modo de bajo consumo")))
        } else if let level = battery.level, level <= 0.2, battery.state == .unplugged {
            list.append(.init(
                id: "bajoconsumo", icon: "battery.25percent", title: String(localized: "Batería baja"),
                detail: String(localized: "Activa el Modo de bajo consumo para que dure más. También está en el Centro de control."),
                severity: .warning, path: String(localized: "Ajustes › Batería › Modo de bajo consumo")))
        }

        if let rate = battery.drainPerHour, rate >= 15 {
            list.append(.init(
                id: "descarga", icon: "bolt.trianglebadge.exclamationmark.fill", title: String(localized: "Se está descargando rápido"),
                detail: String(localized: "Pierde \(Fmt.percent(rate)) por hora. Mira qué app gasta más en la lista de Ajustes › Batería y baja el brillo o desactiva la Actualización en segundo plano."),
                severity: rate >= 25 ? .critical : .warning, path: String(localized: "Ajustes › Batería")))
        }

        if let avg = m.averageCPU, avg >= 70 {
            list.append(.init(
                id: "cpu", icon: "cpu.fill", title: String(localized: "El procesador está muy ocupado"),
                detail: String(localized: "Promedio de \(Fmt.percent(avg)) en el último rato. Alguna app trabaja en segundo plano: desactiva la Actualización en segundo plano en las que no necesites."),
                severity: .warning, path: String(localized: "Ajustes › General › Actualización en segundo plano")))
        }

        if let mem = m.memory, mem.fraction >= 0.88 {
            list.append(.init(
                id: "memoria", icon: "memorychip.fill", title: String(localized: "Memoria casi llena"),
                detail: String(localized: "Las apps se recargarán al volver a ellas. Reiniciar el iPhone de vez en cuando vacía la memoria por completo."),
                severity: .info))
        }

        let days = m.uptime / 86_400
        if days >= 7 {
            list.append(.init(
                id: "reinicio", icon: "power.circle.fill", title: String(localized: "Lleva \(Int(days)) días sin reiniciar"),
                detail: String(localized: "Reiniciar el iPhone cada semana o dos vacía la memoria y cierra procesos que se quedaron trabados. Si notas el iPhone lento o con poca batería, empieza por aquí."),
                severity: .info, path: String(localized: "Ajustes › General › Apagar")))
        }

        if let storage = m.storage {
            let freeGB = Double(storage.available) / 1_000_000_000
            if storage.freeFraction < 0.05 || freeGB < 3 {
                list.append(.init(
                    id: "almacenamiento", icon: "internaldrive.fill", title: String(localized: "Casi sin espacio"),
                    detail: String(localized: "Quedan \(String(format: "%.1f GB", freeGB)). Con tan poco espacio iOS va más lento y no puede actualizarse. Borra apps o videos que no uses."),
                    severity: .critical, path: String(localized: "Ajustes › General › Almacenamiento del iPhone")))
            } else if storage.freeFraction < 0.12 {
                list.append(.init(
                    id: "almacenamiento", icon: "internaldrive", title: String(localized: "Poco espacio libre"),
                    detail: String(localized: "Quedan \(String(format: "%.1f GB", freeGB)). Conviene dejar al menos un 10 % libre para que iOS trabaje cómodo."),
                    severity: .warning, path: String(localized: "Ajustes › General › Almacenamiento del iPhone")))
            }
        }

        if list.allSatisfy({ $0.severity <= .info }) {
            list.insert(.init(
                id: "ok", icon: "checkmark.seal.fill", title: String(localized: "Todo en orden"),
                detail: String(localized: "No se ve nada frenando el iPhone ahora mismo."),
                severity: .ok), at: 0)
        }
        return list.sorted { $0.severity > $1.severity }
    }

    /// Resumen hablado para Siri y Atajos: batería, temperatura y lo que haya que revisar.
    static func summary(for input: AdvisorInput) -> String {
        let thermal = input.battery.thermal.label
        let status = input.battery.level.map { level in
            String(localized: "Batería: \(Fmt.percent(level * 100)). Temperatura: \(thermal).")
        } ?? String(localized: "Temperatura: \(thermal).")
        let issues = recommendations(for: input).filter { $0.severity >= .warning }
        guard !issues.isEmpty else {
            return status + " " + String(localized: "Tu iPhone está bien: no se ve nada frenándolo ahora mismo.")
        }
        let titles = issues.map(\.title).formatted(.list(type: .and))
        return status + " " + String(localized: "Revisa esto: \(titles).")
    }

    /// Lo único que esta app puede liberar es lo suyo: su caché de red y sus archivos temporales.
    static func clearOwnCaches() -> Int64 {
        URLCache.shared.removeAllCachedResponses()
        let tmp = FileManager.default.temporaryDirectory
        let files = (try? FileManager.default.contentsOfDirectory(at: tmp, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        var freed: Int64 = 0
        for file in files {
            freed += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            try? FileManager.default.removeItem(at: file)
        }
        return freed
    }
}
