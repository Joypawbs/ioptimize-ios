import Foundation
import Testing
@testable import iOptimize

struct TrendsTests {
    private func p(_ minute: Double, _ level: Double, state: Int = 1, os: String = "26.1", thermal: Int = 0) -> Trends.Point {
        Trends.Point(date: Date(timeIntervalSince1970: minute * 60), level: level, state: state, thermal: thermal, os: os)
    }

    @Test func descargaSoloSinCargadorYConMuestrasSeguidas() {
        // 40 minutos seguidos bajando 1 % cada 4 min = 15 %/h; luego un salto de 30 min que no cuenta
        var points = (0...10).map { p(Double($0 * 4), 100 - Double($0)) }
        points.append(p(70, 80))
        let rate = Trends.drainPerHour(points)
        #expect(rate.map { abs($0 - 15) < 0.001 } == true)
    }

    @Test func cargandoNoCuenta() {
        let points = (0...20).map { p(Double($0 * 2), 50 - Double($0) * 0.1, state: 2) }
        #expect(Trends.drainPerHour(points) == nil)
    }

    @Test func comparaLasDosUltimasVersiones() {
        let points = [p(0, 90, os: "26.0"), p(1, 90, os: "26.0", thermal: 2), p(100, 80, os: "26.1")]
        let runs: [(date: Date, os: String?, score: Double?)] = [(Date(), "26.0", 400), (Date(), "26.1", 420)]
        let stats = Trends.lastTwoVersions(points: points, runs: runs)
        #expect(stats.map(\.version) == ["26.0", "26.1"])
        #expect(stats[0].averageThermal == 1)
        #expect(stats[1].benchmarkScore == 420)
    }
}

struct HourlyPatternTests {
    @Test func agrupaPorHoraYOmiteHorasSinDatos() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        // 20 min a las 03:00 UTC bajando 1 % cada 2 min = 30 %/h
        let points = (0...10).map {
            Trends.Point(date: Date(timeIntervalSince1970: 3 * 3600 + Double($0) * 120), level: 100 - Double($0), state: 1, thermal: 0, os: nil)
        }
        let hours = Trends.hourlyDrain(points, calendar: calendar)
        #expect(hours.count == 1)
        #expect(hours.first?.hour == 3)
        #expect(hours.first.map { abs($0.perHour - 30) < 0.001 } == true)
    }
}
