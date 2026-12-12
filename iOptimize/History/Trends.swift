import Foundation

/// Cálculos sobre el historial guardado. Funciones puras para poder probarlas.
enum Trends {
    struct Point: Equatable {
        var date: Date
        /// 0…100
        var level: Double?
        /// `UIDevice.BatteryState.rawValue` (1 = sin cargar)
        var state: Int?
        var thermal: Int
        var os: String?
    }

    /// Un tramo entre dos muestras seguidas sin cargador: cuánto bajó y en cuánto tiempo.
    struct Drop: Equatable {
        var start: Date
        var hours: Double
        var percent: Double
    }

    /// Solo pares de muestras seguidas (como mucho 5 min entre ellas) sin cargar y con la app
    /// abierta. Si el nivel subió, ese tramo no cuenta.
    static func drops(_ points: [Point]) -> [Drop] {
        zip(points, points.dropFirst()).compactMap { a, b in
            guard a.state == 1, b.state == 1, let la = a.level, let lb = b.level else { return nil }
            let hours = b.date.timeIntervalSince(a.date) / 3600
            guard hours > 0, hours <= 5.0 / 60, lb <= la else { return nil }
            return Drop(start: a.date, hours: hours, percent: la - lb)
        }
    }

    /// % por hora sumando todos los tramos. Hace falta al menos media hora medida para no inventar.
    static func drainPerHour(_ points: [Point], minimumHours: Double = 0.5) -> Double? {
        let all = drops(points)
        let hours = all.map(\.hours).reduce(0, +)
        guard hours >= minimumHours else { return nil }
        return all.map(\.percent).reduce(0, +) / hours
    }

    /// Descarga media por hora del día (0…23). Una hora sale solo si tiene al menos 15 minutos
    /// medidos sin cargador; las demás se omiten en vez de rellenarlas.
    struct HourDrain: Equatable, Identifiable {
        var id: Int { hour }
        let hour: Int
        let perHour: Double
    }

    static func hourlyDrain(_ points: [Point], calendar: Calendar = .current, minimumHours: Double = 0.25) -> [HourDrain] {
        let byHour = Dictionary(grouping: drops(points)) { calendar.component(.hour, from: $0.start) }
        return byHour.compactMap { (hour, drops) -> HourDrain? in
            let hours = drops.map(\.hours).reduce(0, +)
            guard hours >= minimumHours else { return nil }
            return HourDrain(hour: hour, perHour: drops.map(\.percent).reduce(0, +) / hours)
        }
        .sorted { $0.hour < $1.hour }
    }

    static func averageThermal(_ points: [Point]) -> Double? {
        points.isEmpty ? nil : Double(points.map(\.thermal).reduce(0, +)) / Double(points.count)
    }

    struct VersionStats: Equatable, Identifiable {
        var id: String { version }
        var version: String
        var firstSeen: Date
        var drainPerHour: Double?
        var averageThermal: Double?
        var benchmarkScore: Double?
        var benchmarkCount: Int
    }

    /// Las dos últimas versiones de iOS que aparecen en el historial (la anterior y la actual).
    static func lastTwoVersions(points: [Point], runs: [(date: Date, os: String?, score: Double?)]) -> [VersionStats] {
        let versions = Dictionary(grouping: points.filter { $0.os != nil }, by: { $0.os! })
        let ordered = versions.map { (version: $0.key, first: $0.value.map(\.date).min()!) }.sorted { $0.first < $1.first }
        return ordered.suffix(2).map { entry in
            let pts = versions[entry.version]!.sorted { $0.date < $1.date }
            let scores = runs.filter { $0.os == entry.version }.compactMap { $0.score }
            return VersionStats(version: entry.version, firstSeen: entry.first,
                                drainPerHour: drainPerHour(pts), averageThermal: averageThermal(pts),
                                benchmarkScore: scores.isEmpty ? nil : scores.reduce(0, +) / Double(scores.count),
                                benchmarkCount: scores.count)
        }
    }
}

extension SessionSample {
    var trendPoint: Trends.Point {
        Trends.Point(date: date, level: batteryLevel, state: batteryState, thermal: thermal, os: osVersion)
    }
}
