import CoreTransferable
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Foto fija del estado del iPhone para el informe. Se arma en el momento de compartir.
struct ReportData: Sendable {
    struct Item: Sendable { var title: String; var detail: String; var path: String? }

    var date: Date
    var model: String
    var chip: String
    var system: String
    var lines: [(label: String, value: String)]
    var recommendations: [Item]
    /// Secciones extra (el modo comprar o vender añade diagnóstico, sensores y rendimiento).
    var sections: [Section] = []

    struct Section: Sendable {
        var title: String
        var rows: [(label: String, value: String)]
    }

    @MainActor
    init(monitor m: Monitor) {
        date = Date()
        model = modelIdentifier()
        chip = m.gpu?.name ?? Fmt.unavailable
        system = "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)"
        let b = m.battery
        lines = [
            (String(localized: "Batería"), b.level.map { Fmt.percent($0 * 100) } ?? Fmt.unavailable),
            (String(localized: "Estado"), b.state.label),
            (String(localized: "Ritmo de descarga"), b.drainPerHour.map { String(format: "%.1f %%/h", $0) } ?? Fmt.unavailable),
            (String(localized: "Modo de bajo consumo"), b.lowPowerMode ? String(localized: "Activado") : String(localized: "Desactivado")),
            (String(localized: "Temperatura"), b.thermal.label),
            (String(localized: "CPU del sistema"), Fmt.percent(m.cpu?.total)),
            (String(localized: "Memoria en uso"), m.memory.map { "\(Fmt.percent($0.fraction * 100)) · \(Fmt.bytes($0.used)) / \(Fmt.bytes($0.total))" } ?? Fmt.unavailable),
            (String(localized: "Espacio libre"), m.storage.map { "\(Fmt.bytes(UInt64(max($0.available, 0)))) / \(Fmt.bytes(UInt64(max($0.total, 0))))" } ?? Fmt.unavailable),
            (String(localized: "Sin reiniciar"), Fmt.uptime(m.uptime)),
        ]
        recommendations = Advisor.recommendations(for: m).map { Item(title: $0.title, detail: $0.detail, path: $0.path) }
    }

    var title: String { String(localized: "Informe de iOptimize") }

    /// Versión en texto plano (Mensajes, Notas, correo).
    var text: String {
        var out = "\(title)\n\(date.formatted(date: .long, time: .shortened))\n\n"
        out += "\(String(localized: "Modelo")): \(model)\n\(String(localized: "Chip")): \(chip)\n\(String(localized: "Sistema")): \(system)\n\n"
        for line in lines { out += "\(line.label): \(line.value)\n" }
        for section in sections {
            out += "\n\(section.title):\n"
            for row in section.rows { out += "\(row.label): \(row.value)\n" }
        }
        out += "\n\(String(localized: "Recomendaciones")):\n"
        for item in recommendations {
            out += "• \(item.title). \(item.detail)"
            if let path = item.path { out += " (\(path))" }
            out += "\n"
        }
        out += "\n" + String(localized: "Medido en el propio iPhone con iOptimize. Sin comparaciones con otros modelos.")
        return out
    }

    /// PDF de una página tamaño carta, dibujado con ImageRenderer a partir de ReportPage.
    @MainActor
    func makePDF() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("iOptimize-\(Int(date.timeIntervalSince1970)).pdf")
        // Ancho de carta; el alto crece con el contenido (con secciones extra no cabe en una carta)
        let renderer = ImageRenderer(content: ReportPage(data: self).frame(width: 612).frame(minHeight: 792))
        guard let consumer = CGDataConsumer(url: url as CFURL) else { throw CocoaError(.fileWriteUnknown) }
        var written = false
        renderer.render { size, draw in
            var box = CGRect(x: 0, y: 0, width: 612, height: max(792, size.height))
            guard let pdf = CGContext(consumer: consumer, mediaBox: &box, nil) else { return }
            pdf.beginPDFPage(nil)
            draw(pdf)
            pdf.endPDFPage()
            pdf.closePDF()
            written = true
        }
        guard written else { throw CocoaError(.fileWriteUnknown) }
        return url
    }
}

/// El PDF se genera solo cuando la persona elige compartirlo (no en cada medición).
struct ReportPDF: Transferable, Sendable {
    let data: ReportData

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .pdf) { report in
            SentTransferredFile(try await MainActor.run { try report.data.makePDF() })
        }
    }
}

/// La página del PDF: fondo blanco y texto negro para que se lea igual impresa.
struct ReportPage: View {
    let data: ReportData

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(data.title).font(.system(size: 26, weight: .bold))
            Text(data.date.formatted(date: .long, time: .shortened)).foregroundStyle(.gray)
            Divider()
            Group {
                row(String(localized: "Modelo"), data.model)
                row(String(localized: "Chip"), data.chip)
                row(String(localized: "Sistema"), data.system)
            }
            Divider()
            ForEach(Array(data.lines.enumerated()), id: \.offset) { _, line in row(line.label, line.value) }
            Divider()
            ForEach(Array(data.sections.enumerated()), id: \.offset) { _, section in
                Text(section.title).font(.system(size: 15, weight: .semibold))
                ForEach(Array(section.rows.enumerated()), id: \.offset) { _, line in row(line.label, line.value) }
                Divider()
            }
            Text(String(localized: "Recomendaciones")).font(.system(size: 15, weight: .semibold))
            ForEach(Array(data.recommendations.enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: 2) {
                    Text("• \(item.title)").font(.system(size: 12, weight: .semibold))
                    Text(item.detail).font(.system(size: 10.5))
                    if let path = item.path { Text(path).font(.system(size: 10)).foregroundStyle(.gray) }
                }
            }
            Spacer(minLength: 0)
            Text(String(localized: "Medido en el propio iPhone con iOptimize. Sin comparaciones con otros modelos."))
                .font(.system(size: 9)).foregroundStyle(.gray)
        }
        .padding(40)
        .foregroundStyle(.black)
        .background(Color.white)
        .environment(\.colorScheme, .light)
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(.gray)
            Spacer()
            Text(value).fontWeight(.semibold)
        }
        .font(.system(size: 12))
    }
}

/// Botón del informe: texto o PDF, con ShareLink. Solo sale del iPhone si la persona lo envía.
struct ReportShareMenu: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        let data = ReportData(monitor: monitor)
        Menu {
            ShareLink(item: data.text, subject: Text(data.title)) {
                Label("Compartir como texto", systemImage: "doc.plaintext")
            }
            ShareLink(item: ReportPDF(data: data), preview: SharePreview(data.title, image: Image(systemName: "doc.richtext"))) {
                Label("Compartir como PDF", systemImage: "doc.richtext")
            }
        } label: {
            Label("Compartir informe", systemImage: "square.and.arrow.up")
        }
    }
}
