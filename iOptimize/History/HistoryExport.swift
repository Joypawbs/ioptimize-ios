import CoreTransferable
import Foundation
import SwiftData
import UniformTypeIdentifiers

/// Una fila del CSV, ya separada de SwiftData para poder probarla.
struct HistoryRow: Equatable {
    var date: Date
    var batteryLevel: Double?
    var thermal: Int
    var memoryPercent: Double?
    var storageFreeBytes: Int64?
    var batteryState: Int? = nil
    var osVersion: String? = nil
}

enum HistoryCSV {
    /// CSV con coma como separador y punto decimal (se abre igual en Numbers, Excel o Sheets).
    /// Fechas en ISO 8601 con zona horaria; las lecturas que faltaron quedan vacías, no en 0.
    static func make(_ rows: [HistoryRow]) -> String {
        let header = [String(localized: "fecha"), String(localized: "bateria_pct"), String(localized: "temperatura"),
                      String(localized: "memoria_pct"), String(localized: "espacio_libre_bytes"),
                      String(localized: "estado_bateria"), String(localized: "version_ios")]
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        iso.timeZone = .current
        func number(_ value: Double?) -> String { value.map { String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), $0) } ?? "" }
        var lines = [header.joined(separator: ",")]
        for row in rows {
            lines.append([iso.string(from: row.date), number(row.batteryLevel), String(row.thermal),
                          number(row.memoryPercent), row.storageFreeBytes.map(String.init) ?? "",
                          row.batteryState.map(String.init) ?? "", row.osVersion ?? ""].joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

/// El archivo se arma recién cuando la persona elige compartirlo, leyendo todo el historial.
struct HistoryExport: Transferable {
    let container: ModelContainer

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { export in
            let csv = try await MainActor.run {
                let samples = try export.container.mainContext.fetch(FetchDescriptor<SessionSample>(sortBy: [SortDescriptor(\.date)]))
                return HistoryCSV.make(samples.map {
                    HistoryRow(date: $0.date, batteryLevel: $0.batteryLevel, thermal: $0.thermal,
                               memoryPercent: $0.memoryPercent, storageFreeBytes: $0.storageFreeBytes,
                               batteryState: $0.batteryState, osVersion: $0.osVersion)
                })
            }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("iOptimize-historial.csv")
            try csv.write(to: url, atomically: true, encoding: .utf8)
            return SentTransferredFile(url)
        }
    }
}
