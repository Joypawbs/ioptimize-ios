import Foundation
import Testing
@testable import iOptimize

struct HistoryCSVTests {
    @Test func filasYVacios() {
        let csv = HistoryCSV.make([
            HistoryRow(date: Date(timeIntervalSince1970: 0), batteryLevel: 81.25, thermal: 1, memoryPercent: nil, storageFreeBytes: 42),
        ])
        let lines = csv.split(separator: "\n")
        #expect(lines.count == 2)
        #expect(lines[0].split(separator: ",").count == 5)
        let fields = lines[1].split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        #expect(fields[1] == "81.2" || fields[1] == "81.3")
        #expect(fields[2] == "1")
        #expect(fields[3] == "") // la memoria faltó: vacío, no 0
        #expect(fields[4] == "42")
    }
}
