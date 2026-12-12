import Testing
import UIKit
@testable import iOptimize

@MainActor
struct HealthScoreTests {
    private func input(thermal: ProcessInfo.ThermalState = .nominal, drain: Double? = nil,
                       memory: Double = 0.5, freeGB: Double = 100, days: Double = 1) -> AdvisorInput {
        AdvisorInput(
            battery: BatteryReading(level: 0.8, state: .unplugged, lowPowerMode: false, thermal: thermal, drainPerHour: drain),
            memory: MemoryReading(used: UInt64(memory * 8_000_000_000), total: 8_000_000_000, appFootprint: nil),
            storage: StorageReading(available: Int64(freeGB * 1_000_000_000), total: 256_000_000_000),
            uptime: days * 86_400, averageCPU: nil)
    }

    @Test func todoBienEs100() {
        let score = Advisor.healthScore(for: input())
        #expect(score.value == 100)
        #expect(score.topReasons.isEmpty)
    }

    @Test func calorCriticoPesaMas() {
        let score = Advisor.healthScore(for: input(thermal: .critical, memory: 0.9, days: 8))
        #expect(score.value == 100 - 40 - 10 - 8)
        #expect(score.topReasons.first?.id == "temperatura")
    }

    @Test func soloTresRazones() {
        let score = Advisor.healthScore(for: input(thermal: .serious, drain: 30, memory: 0.95, freeGB: 2, days: 20))
        #expect(score.factors.count == 5)
        #expect(score.topReasons.map(\.id) == ["espacio", "temperatura", "descarga"])
        #expect(score.value == 0) // 30+25+25+10+12 = 102, no baja de 0
    }

    @Test func mismosUmbralesQueLasRecomendaciones() {
        // 14 %/h no activa la regla de descarga; 15 %/h sí
        #expect(Advisor.healthScore(for: input(drain: 14)).value == 100)
        #expect(Advisor.healthScore(for: input(drain: 15)).value == 85)
        #expect(Advisor.recommendations(for: input(drain: 15)).contains { $0.id == "descarga" })
    }
}
