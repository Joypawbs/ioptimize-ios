import Foundation
import Testing
@testable import iOptimize

struct AnomaliesTests {
    private let usual = Anomalies.Baseline(drainMean: 8, drainDeviation: 2, thermalMean: 0.2, measuredHours: 10)

    @Test func descargaMuyPorEncimaDelPromedio() {
        #expect(Anomalies.check(drain: 20, thermal: .nominal, baseline: usual) == [.drain(now: 20, usual: 8)])
        #expect(Anomalies.check(drain: 11, thermal: .nominal, baseline: usual).isEmpty) // dentro de 2 desviaciones
    }

    @Test func calorPorEncimaDeLoHabitual() {
        #expect(Anomalies.check(drain: nil, thermal: .serious, baseline: usual) == [.heat(now: .serious, usual: 0.2)])
        #expect(Anomalies.check(drain: nil, thermal: .nominal, baseline: usual).isEmpty)
    }

    @Test func sinDatosSuficientesNoAvisa() {
        let poco = Anomalies.Baseline(drainMean: 8, drainDeviation: 2, thermalMean: nil, measuredHours: 1)
        #expect(Anomalies.check(drain: 30, thermal: .critical, baseline: poco).isEmpty)
    }
}
