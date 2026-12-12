import Foundation
import Testing
@testable import iOptimize

struct RestartReminderTests {
    @Test func avisaASieteDiasDelArranque() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let date = RestartReminder.fireDate(uptime: 2 * 86_400, days: 7, now: now)
        #expect(date == now.addingTimeInterval(5 * 86_400))
    }

    @Test func siYaPasoAvisaMananaALasDiez() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let now = Date(timeIntervalSince1970: 1_000_000)
        let date = RestartReminder.fireDate(uptime: 9 * 86_400, days: 7, now: now, calendar: calendar)
        #expect(date > now)
        #expect(calendar.component(.hour, from: date) == 10)
    }
}
