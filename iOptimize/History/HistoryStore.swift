import Foundation
import UIKit
import SwiftData

/// Una muestra por minuto mientras la app está abierta. Los campos son opcionales porque
/// cualquier lectura puede faltar (la batería en el simulador, por ejemplo): se guarda nil, no 0.
@Model
final class SessionSample {
    var date: Date = Date.distantPast
    /// 0…100
    var batteryLevel: Double?
    /// `ProcessInfo.ThermalState.rawValue`: 0 normal, 1 tibio, 2 caliente, 3 crítico.
    var thermal: Int = 0
    /// 0…100
    var memoryPercent: Double?
    var storageFreeBytes: Int64?
    /// Versión de iOS de esa sesión, para comparar antes y después de una actualización.
    var osVersion: String?
    /// `UIDevice.BatteryState.rawValue`: 1 sin cargar, 2 cargando, 3 llena. Para calcular la descarga.
    var batteryState: Int?

    init(date: Date, batteryLevel: Double?, thermal: Int, memoryPercent: Double?, storageFreeBytes: Int64?,
         osVersion: String? = nil, batteryState: Int? = nil) {
        self.osVersion = osVersion
        self.batteryState = batteryState
        self.date = date
        self.batteryLevel = batteryLevel
        self.thermal = thermal
        self.memoryPercent = memoryPercent
        self.storageFreeBytes = storageFreeBytes
    }
}

/// Guarda y poda el historial. Todo queda en la base local de la app: nada sale del iPhone.
@MainActor
final class HistoryStore {
    static let interval: TimeInterval = 60
    static let retention: TimeInterval = 30 * 86_400

    let container: ModelContainer
    private var lastSaved: Date = .distantPast
    private var lastPurge: Date = .distantPast

    init(container: ModelContainer) {
        self.container = container
    }

    /// Se llama en cada medición; solo escribe si pasó un minuto desde la última muestra.
    func recordIfDue(battery: BatteryReading, memory: MemoryReading?, storage: StorageReading?, now: Date = Date()) {
        guard now.timeIntervalSince(lastSaved) >= Self.interval else { return }
        lastSaved = now
        let context = container.mainContext
        context.insert(SessionSample(
            date: now,
            batteryLevel: battery.level.map { $0 * 100 },
            thermal: battery.thermal.rawValue,
            memoryPercent: memory.map { $0.fraction * 100 },
            storageFreeBytes: storage?.available,
            osVersion: UIDevice.current.systemVersion,
            batteryState: battery.state.rawValue))
        purgeIfDue(now: now)
        try? context.save()
    }

    /// Borra lo que tenga más de 30 días. Corre al abrir la app y luego como mucho una vez por hora.
    func purgeIfDue(now: Date = Date()) {
        guard now.timeIntervalSince(lastPurge) >= 3600 else { return }
        lastPurge = now
        let cutoff = now.addingTimeInterval(-Self.retention)
        try? container.mainContext.delete(model: SessionSample.self, where: #Predicate { $0.date < cutoff })
    }
}
