import Foundation

/// Última medición de la app, guardada en el App Group para que el widget la lea.
/// El widget no mide nada por su cuenta: muestra esto y cuánto hace que se midió.
struct SharedSnapshot: Codable, Equatable {
    var date: Date
    /// 0…1, nil si el dispositivo no lo informa.
    var batteryLevel: Double?
    /// `UIDevice.BatteryState.rawValue`
    var batteryState: Int
    var storageFree: Int64?
    var storageTotal: Int64?
    /// `ProcessInfo.ThermalState.rawValue`
    var thermal: Int

    static let appGroup = "group.com.joypawbs.ioptimize"
    private static let key = "ultimaMedicion"

    /// UserDefaults compartido entre la app y el widget. Si la app se instaló sin el App Group
    /// (por ejemplo, firmada sin ese permiso), devuelve nil y el widget pide abrir la app.
    private static var defaults: UserDefaults? { UserDefaults(suiteName: appGroup) }

    static func load() -> SharedSnapshot? {
        guard let data = defaults?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(SharedSnapshot.self, from: data)
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        Self.defaults?.set(data, forKey: Self.key)
    }
}
