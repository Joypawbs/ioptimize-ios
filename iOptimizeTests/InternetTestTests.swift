import Testing
@testable import iOptimize

struct InternetTestTests {
    @Test func megabitsPorSegundo() {
        #expect(InternetTest.mbps(bytes: 25_000_000, seconds: 2) == 100)
        #expect(InternetTest.mbps(bytes: 1, seconds: 0) == 0)
    }

    @Test func mediana() {
        #expect(InternetTest.median([30, 10, 20]) == 20)
        #expect(InternetTest.median([10, 20, 30, 40]) == 25)
    }
}
