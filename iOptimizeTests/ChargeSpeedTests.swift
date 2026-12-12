import Foundation
import Testing
@testable import iOptimize

struct ChargeSpeedTests {
    @Test func ritmoConTresCambios() {
        let t0 = Date(timeIntervalSince1970: 0)
        let changes = [(t0, 0.40), (t0.addingTimeInterval(300), 0.45), (t0.addingTimeInterval(600), 0.50)]
        let rate = BatteryTracker.chargeRate(changes.map { (date: $0.0, level: $0.1) })
        #expect(rate.map { abs($0 - 1.0) < 1e-9 } == true) // 10 % en 10 min (con margen por la coma flotante)
    }

    @Test func conMenosDeTresNoHayRitmo() {
        let t0 = Date(timeIntervalSince1970: 0)
        #expect(BatteryTracker.chargeRate([(date: t0, level: 0.4), (date: t0.addingTimeInterval(60), level: 0.41)]) == nil)
    }

    @Test func clasificacion() {
        #expect(ChargeSpeed(perMinute: 0.3) == .slow)
        #expect(ChargeSpeed(perMinute: 0.6) == .normal)
        #expect(ChargeSpeed(perMinute: 1.5) == .fast)
    }
}
