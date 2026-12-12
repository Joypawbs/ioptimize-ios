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

@MainActor
enum Advisor {
    static func recommendations(for m: Monitor) -> [Recommendation] {
        var list: [Recommendation] = []
        let battery = m.battery

        switch battery.thermal {
        case .critical, .serious:
            list.append(.init(
                id: "calor", icon: "thermometer.sun.fill", title: "El iPhone está caliente",
                detail: "iOS ya está bajando la velocidad de CPU y GPU para enfriarse. Quítale la funda, sácalo del sol y cierra juegos, cámara o navegación hasta que baje.",
                severity: battery.thermal == .critical ? .critical : .warning))
        case .fair:
            list.append(.init(
                id: "tibio", icon: "thermometer.medium", title: "Temperatura algo alta",
                detail: "Todavía rinde normal. Si sigue subiendo, iOS empezará a limitar el rendimiento.",
                severity: .info))
        default: break
        }

        if battery.lowPowerMode {
            list.append(.init(
                id: "bajoconsumo-on", icon: "battery.25percent", title: "Modo de bajo consumo activo",
                detail: "Ahorra batería limitando CPU, GPU y tareas en segundo plano. Es normal que todo vaya un poco más lento.",
                severity: .info, path: "Ajustes › Batería › Modo de bajo consumo"))
        } else if let level = battery.level, level <= 0.2, battery.state == .unplugged {
            list.append(.init(
                id: "bajoconsumo", icon: "battery.25percent", title: "Batería baja",
                detail: "Activa el Modo de bajo consumo para que dure más. También está en el Centro de control.",
                severity: .warning, path: "Ajustes › Batería › Modo de bajo consumo"))
        }

        if let rate = battery.drainPerHour, rate >= 15 {
            list.append(.init(
                id: "descarga", icon: "bolt.trianglebadge.exclamationmark.fill", title: "Se está descargando rápido",
                detail: String(format: "Pierde %.0f %% por hora. Mira qué app gasta más en la lista de Ajustes › Batería y baja el brillo o desactiva la Actualización en segundo plano.", rate),
                severity: rate >= 25 ? .critical : .warning, path: "Ajustes › Batería"))
        }

        if let avg = m.averageCPU(last: 15), avg >= 70 {
            list.append(.init(
                id: "cpu", icon: "cpu.fill", title: "El procesador está muy ocupado",
                detail: String(format: "Promedio de %.0f %% en el último rato. Alguna app trabaja en segundo plano: desactiva la Actualización en segundo plano en las que no necesites.", avg),
                severity: .warning, path: "Ajustes › General › Actualización en segundo plano"))
        }

        if let mem = m.memory, mem.fraction >= 0.88 {
            list.append(.init(
                id: "memoria", icon: "memorychip.fill", title: "Memoria casi llena",
                detail: "Las apps se recargarán al volver a ellas. Reiniciar el iPhone de vez en cuando vacía la memoria por completo.",
                severity: .info))
        }

        let days = m.uptime / 86_400
        if days >= 7 {
            list.append(.init(
                id: "reinicio", icon: "power.circle.fill", title: "Lleva \(Int(days)) días sin reiniciar",
                detail: "Reiniciar el iPhone cada semana o dos vacía la memoria y cierra procesos que se quedaron trabados. Si notas el iPhone lento o con poca batería, empieza por aquí.",
                severity: .info, path: "Ajustes › General › Apagar"))
        }

        if let storage = m.storage {
            let freeGB = Double(storage.available) / 1_000_000_000
            if storage.freeFraction < 0.05 || freeGB < 3 {
                list.append(.init(
                    id: "almacenamiento", icon: "internaldrive.fill", title: "Casi sin espacio",
                    detail: String(format: "Quedan %.1f GB. Con tan poco espacio iOS va más lento y no puede actualizarse. Borra apps o videos que no uses.", freeGB),
                    severity: .critical, path: "Ajustes › General › Almacenamiento del iPhone"))
            } else if storage.freeFraction < 0.12 {
                list.append(.init(
                    id: "almacenamiento", icon: "internaldrive", title: "Poco espacio libre",
                    detail: String(format: "Quedan %.1f GB. Conviene dejar al menos un 10 %% libre para que iOS trabaje cómodo.", freeGB),
                    severity: .warning, path: "Ajustes › General › Almacenamiento del iPhone"))
            }
        }

        if list.allSatisfy({ $0.severity <= .info }) {
            list.insert(.init(
                id: "ok", icon: "checkmark.seal.fill", title: "Todo en orden",
                detail: "No se ve nada frenando el iPhone ahora mismo.",
                severity: .ok), at: 0)
        }
        return list.sorted { $0.severity > $1.severity }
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
