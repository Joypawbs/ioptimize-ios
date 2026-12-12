import Foundation
import SwiftData
import UIKit

/// Corre las tres pruebas en orden (CPU, GPU, almacenamiento) y guarda el resultado.
@MainActor
@Observable
final class BenchmarkRunner {
    enum Phase: Equatable { case idle, cpu, gpu, storage }
    private(set) var phase: Phase = .idle
    var running: Bool { phase != .idle }

    private let probe = GPUProbe()
    private let live = LiveActivityController()

    func run(in context: ModelContext) async {
        guard !running else { return }
        let thermal = ProcessInfo.processInfo.thermalState.rawValue
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        let cores = ProcessInfo.processInfo.activeProcessorCount

        live.start(name: String(localized: "Prueba de rendimiento"), phase: String(localized: "Midiendo la CPU…"))
        phase = .cpu
        let single = await Task.detached(priority: .userInitiated) { CPUBench.single() }.value
        let multi = await CPUBench.multi(cores: cores)

        live.update(progress: 0.35, phase: String(localized: "Midiendo la GPU…"))
        phase = .gpu
        let gpu = await probe.benchmark()

        live.update(progress: 0.65, phase: String(localized: "Midiendo el almacenamiento…"))
        phase = .storage
        let storage = await Task.detached(priority: .userInitiated) { StorageBench.run() }.value

        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let run = BenchmarkRun(cpuSingle: single, cpuMulti: multi, cores: cores,
                               gpuCompute: gpu?.mops, gpuBandwidth: gpu?.bandwidthGBs,
                               storageWrite: storage?.writeMBs, storageRead: storage?.readMBs,
                               thermal: thermal, lowPowerMode: lowPower, appVersion: version)
        run.osVersion = UIDevice.current.systemVersion
        live.end(summary: run.score.map { String(localized: "Listo: \(Int($0.rounded())) puntos") } ?? String(localized: "Listo"))
        context.insert(run)
        try? context.save()
        phase = .idle
    }
}

/// Prueba de CPU: un generador xorshift con aritmética de coma flotante. Es trabajo de enteros
/// y de coma flotante que no depende de la memoria, así que mide los núcleos y su reloj.
enum CPUBench {
    static let iterations = 40_000_000

    /// Devuelve millones de vueltas por segundo (mediana de 5, tras 1 de calentamiento).
    nonisolated static func single() -> Double {
        _ = work(iterations / 4)
        var rates: [Double] = []
        for _ in 0..<5 { rates.append(rate { _ = work(iterations) }) }
        return rates.sorted()[rates.count / 2]
    }

    /// Todos los núcleos a la vez, cada uno con su parte: millones de vueltas por segundo en total.
    static func multi(cores: Int) async -> Double {
        let start = ContinuousClock.now
        await withTaskGroup(of: Double.self) { group in
            for _ in 0..<cores {
                group.addTask(priority: .userInitiated) { work(iterations) }
            }
            for await value in group { sink(value) }
        }
        let seconds = Self.seconds(ContinuousClock.now - start)
        return Double(iterations * cores) / seconds / 1_000_000
    }

    private nonisolated static func rate(_ body: () -> Void) -> Double {
        let start = ContinuousClock.now
        body()
        return Double(iterations) / seconds(ContinuousClock.now - start) / 1_000_000
    }

    private nonisolated static func seconds(_ d: Duration) -> Double {
        Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
    }

    @inline(never)
    nonisolated static func work(_ count: Int) -> Double {
        var x: UInt64 = 0x9E37_79B9_7F4A_7C15
        var f = 1.0
        for _ in 0..<count {
            x ^= x << 13
            x ^= x >> 7
            x ^= x << 17
            f = f * 0.999_999_9 + Double(x & 0xFFFF) * 1e-9
        }
        sink(f)
        return f + Double(x & 1)
    }

    /// Usa el resultado para que el compilador no pueda saltarse el cálculo.
    @inline(never)
    nonisolated static func sink(_ value: Double) {
        if value.isNaN { print("") }
    }
}

/// Escribe y lee un archivo de 512 MB en la carpeta temporal de la app, y lo borra al acabar.
/// La escritura incluye F_FULLFSYNC (hasta que llega al chip) y la lectura se hace con
/// F_NOCACHE, para medir el almacenamiento y no la memoria donde iOS guarda copias.
enum StorageBench {
    struct Result { var writeMBs: Double; var readMBs: Double }

    static let fileSize = 512 * 1_048_576
    static let chunk = 8 * 1_048_576

    nonisolated static func run() -> Result? {
        // Sin al menos 2 GB libres no se hace: no vale la pena llenar el iPhone para medir.
        let tmp = FileManager.default.temporaryDirectory
        let free = (try? tmp.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
            .volumeAvailableCapacityForImportantUsage ?? 0
        guard free > 2 * 1_073_741_824 else { return nil }

        let url = tmp.appendingPathComponent("prueba-almacenamiento.bin")
        defer { try? FileManager.default.removeItem(at: url) }

        var buffer = [UInt8](repeating: 0, count: chunk)
        var x: UInt64 = 0x2545_F491_4F6C_DD1D
        for i in 0..<chunk { x ^= x << 13; x ^= x >> 7; x ^= x << 17; buffer[i] = UInt8(truncatingIfNeeded: x) }

        // Escritura
        let fd = open(url.path, O_CREAT | O_TRUNC | O_WRONLY, 0o600)
        guard fd >= 0 else { return nil }
        _ = fcntl(fd, F_NOCACHE, 1)
        let writeStart = ContinuousClock.now
        var written = 0
        while written < fileSize {
            let n = buffer.withUnsafeBytes { write(fd, $0.baseAddress, chunk) }
            guard n > 0 else { close(fd); return nil }
            written += n
        }
        _ = fcntl(fd, F_FULLFSYNC)
        let writeSeconds = seconds(ContinuousClock.now - writeStart)
        close(fd)

        // Lectura
        let rfd = open(url.path, O_RDONLY)
        guard rfd >= 0 else { return nil }
        _ = fcntl(rfd, F_NOCACHE, 1)
        let readStart = ContinuousClock.now
        var readTotal = 0
        while true {
            let n = buffer.withUnsafeMutableBytes { read(rfd, $0.baseAddress, chunk) }
            if n <= 0 { break }
            readTotal += n
        }
        let readSeconds = seconds(ContinuousClock.now - readStart)
        close(rfd)
        guard readTotal == fileSize, writeSeconds > 0, readSeconds > 0 else { return nil }

        let mb = Double(fileSize) / 1_048_576
        return Result(writeMBs: mb / writeSeconds, readMBs: mb / readSeconds)
    }

    private nonisolated static func seconds(_ d: Duration) -> Double {
        Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
    }
}
