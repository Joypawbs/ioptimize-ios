import Foundation
import SwiftUI

/// Prueba de internet: latencia, descarga y subida contra los servidores públicos de prueba de
/// Cloudflare (speed.cloudflare.com, los mismos que usa su web de velocidad). Es la única parte de
/// iOptimize, junto con la copia en iCloud, que usa la red: no corre sola, solo cuando la persona
/// la inicia. Cloudflare ve la dirección IP, como cualquier web; no se manda ningún dato del iPhone.
@MainActor
@Observable
final class InternetTest {
    enum Phase: Equatable { case idle, latency, download, upload, done, failed }

    private(set) var phase: Phase = .idle
    private(set) var latencyMs: Double?
    private(set) var downloadMbps: Double?
    private(set) var uploadMbps: Double?

    static let host = "speed.cloudflare.com"
    static let downloadBytes = 25_000_000
    static let uploadBytes = 10_000_000

    var running: Bool { [.latency, .download, .upload].contains(phase) }

    @ObservationIgnored private lazy var session: URLSession = {
        let config = URLSessionConfiguration.ephemeral // sin caché ni cookies
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.timeoutIntervalForRequest = 30
        return URLSession(configuration: config)
    }()

    func run() async {
        guard !running else { return }
        latencyMs = nil; downloadMbps = nil; uploadMbps = nil
        do {
            phase = .latency
            var pings: [Double] = []
            for _ in 0..<6 {
                pings.append(try await timed { try await self.get(bytes: 0) })
            }
            latencyMs = Self.median(Array(pings.dropFirst())) * 1000 // la primera abre la conexión

            phase = .download
            let down = try await timed { try await self.get(bytes: Self.downloadBytes) }
            downloadMbps = Self.mbps(bytes: Self.downloadBytes, seconds: down)

            phase = .upload
            let up = try await timed { try await self.post(bytes: Self.uploadBytes) }
            uploadMbps = Self.mbps(bytes: Self.uploadBytes, seconds: up)
            phase = .done
        } catch {
            phase = .failed
        }
    }

    nonisolated static func mbps(bytes: Int, seconds: Double) -> Double {
        seconds > 0 ? Double(bytes) * 8 / seconds / 1_000_000 : 0
    }

    nonisolated static func median(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        return sorted.count % 2 == 1 ? sorted[sorted.count / 2] : (sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2
    }

    private func timed(_ body: () async throws -> Void) async throws -> Double {
        let start = ContinuousClock.now
        try await body()
        let d = ContinuousClock.now - start
        return Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
    }

    private func get(bytes: Int) async throws {
        let url = URL(string: "https://\(Self.host)/__down?bytes=\(bytes)")!
        let (data, response) = try await session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200, data.count == bytes else { throw URLError(.badServerResponse) }
    }

    private func post(bytes: Int) async throws {
        var request = URLRequest(url: URL(string: "https://\(Self.host)/__up")!)
        request.httpMethod = "POST"
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        // Bytes en cero: no se sube nada del iPhone, solo relleno para medir
        let (_, response) = try await session.upload(for: request, from: Data(count: bytes))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
    }
}

struct InternetTestView: View {
    @State private var test = InternetTest()
    @State private var network = NetworkStatus()
    @AppStorage("pruebaInternetPermitida") private var allowed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Prueba de internet", systemImage: "network").font(.headline)
                    Text("Mide latencia, descarga y subida con los servidores de prueba de Cloudflare (speed.cloudflare.com). Es lo único de iOptimize que sale del iPhone y solo corre cuando tú la inicias: Cloudflare ve tu dirección IP, como cualquier web. No se manda ningún dato tuyo.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Toggle("Permitir la prueba de internet", isOn: $allowed)
                    if network.isExpensive || network.kind == .cellular {
                        Label("Estás en datos móviles: la prueba gasta unos 35 MB.", systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote).foregroundStyle(.orange)
                    }
                    Button {
                        Task { await test.run() }
                    } label: {
                        Label(buttonTitle, systemImage: test.running ? "hourglass" : "play.fill")
                            .frame(maxWidth: .infinity).padding(.vertical, 4)
                    }
                    .buttonStyle(.glassProminent).tint(.blue)
                    .disabled(!allowed || test.running)
                }
                .glassCard(tint: .blue)

                if test.phase != .idle {
                    VStack(spacing: 12) {
                        StatRow(label: "Latencia", value: test.latencyMs.map { String(format: "%.0f ms", $0) } ?? "—", icon: "timer")
                        StatRow(label: "Descarga", value: test.downloadMbps.map { String(format: "%.1f Mbps", $0) } ?? "—", icon: "arrow.down.circle")
                        StatRow(label: "Subida", value: test.uploadMbps.map { String(format: "%.1f Mbps", $0) } ?? "—", icon: "arrow.up.circle")
                        if test.phase == .failed {
                            Text("No se pudo completar: revisa la conexión e inténtalo otra vez.")
                                .font(.footnote).foregroundStyle(.orange)
                        }
                    }
                    .glassCard()
                }
                Text("Mide tu conexión de ahora hasta Cloudflare: con otra red, otra hora u otro servidor puede salir distinto.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .background { AppBackground() }
        .navigationTitle("Internet")
        .onAppear { network.start() }
        .onDisappear { network.stop() }
    }

    private var buttonTitle: String {
        switch test.phase {
        case .latency: String(localized: "Midiendo la latencia…")
        case .download: String(localized: "Midiendo la descarga…")
        case .upload: String(localized: "Midiendo la subida…")
        default: String(localized: "Empezar prueba de internet")
        }
    }
}
