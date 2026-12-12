import Foundation
import Observation
import UIKit

struct Sample: Identifiable {
    let id = UUID()
    let date: Date
    let value: Double
}

enum SamplingSpeed: Double, CaseIterable, Identifiable {
    case fast = 1, normal = 2, saver = 5
    var id: Double { rawValue }
    var label: String {
        switch self {
        case .fast: String(localized: "Cada 1 s")
        case .normal: String(localized: "Cada 2 s")
        case .saver: String(localized: "Cada 5 s (ahorro)")
        }
    }
}

/// Fuente única de datos de la app. Lee todo en un bucle mientras la app está en primer plano
/// y se detiene al pasar a segundo plano (iOS no deja usar la GPU ahí y medir gastaría batería).
@MainActor
@Observable
final class Monitor {
    static let historyLength = 90

    private(set) var cpu: CPUReading?
    private(set) var appCPU: Double?
    private(set) var memory: MemoryReading?
    private(set) var storage: StorageReading?
    private(set) var uptime: TimeInterval = timeSinceBoot()
    private(set) var battery: BatteryReading
    private(set) var gpu: GPUInfo?
    private(set) var frameRate: Double?
    private(set) var benchmark: GPUBenchmarkResult?
    private(set) var benchmarkRunning = false

    private(set) var cpuHistory: [Sample] = []
    private(set) var memoryHistory: [Sample] = []
    private(set) var gpuMemoryHistory: [Sample] = []
    private(set) var batteryHistory: [Sample] = []
    /// Estado térmico de iOS (0 normal … 3 crítico) en cada lectura: la línea de la tarjeta de temperatura.
    private(set) var thermalHistory: [Sample] = []

    var speed: SamplingSpeed = .normal {
        didSet { if loop != nil { start() } }
    }

    /// Tasa máxima de la pantalla donde está la app (UIScreen.main está obsoleto desde iOS 26).
    var maxFrameRate: Double {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        return Double(scene?.screen.maximumFramesPerSecond ?? 60)
    }

    private let cpuReader = CPUReader()
    private let batteryTracker: BatteryTracker
    private let probe = GPUProbe()
    private let frameMeter = FrameRateMeter()
    private var loop: Task<Void, Never>?

    private let history: HistoryStore?
    private let widgetSync = WidgetSync()

    init(history: HistoryStore? = nil) {
        self.history = history
        batteryTracker = BatteryTracker()
        battery = batteryTracker.read()
        frameMeter.onUpdate = { [weak self] fps in
            MainActor.assumeIsolated { self?.frameRate = fps }
        }
    }

    func start() {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.sample()
                try? await Task.sleep(for: .seconds(self.speed.rawValue))
            }
        }
    }

    func stop() {
        loop?.cancel()
        loop = nil
        frameMeter.stop()
    }

    /// El contador de cuadros obliga a la pantalla a refrescar a su máximo: solo se enciende
    /// mientras se mira la pantalla de GPU.
    func setFrameMeter(_ on: Bool) {
        if on { frameMeter.start() } else { frameMeter.stop(); frameRate = nil }
    }

    private func sample() {
        let now = Date()
        if let reading = cpuReader.read() {
            cpu = reading
            append(&cpuHistory, now, reading.total)
        }
        appCPU = appCPUUsage()
        if let mem = readMemory() {
            memory = mem
            append(&memoryHistory, now, mem.fraction * 100)
        }
        storage = readStorage()
        uptime = timeSinceBoot()
        battery = batteryTracker.read()
        if let level = battery.level { append(&batteryHistory, now, level * 100) }
        append(&thermalHistory, now, Double(battery.thermal.rawValue))
        gpu = probe.info
        if let gpu { append(&gpuMemoryHistory, now, Double(gpu.allocatedBytes) / 1_048_576) }
        history?.recordIfDue(battery: battery, memory: memory, storage: storage, now: now)
        widgetSync.update(battery: battery, storage: storage, now: now)
    }

    private func append(_ history: inout [Sample], _ date: Date, _ value: Double) {
        history.append(Sample(date: date, value: value))
        if history.count > Self.historyLength { history.removeFirst(history.count - Self.historyLength) }
    }

    func runBenchmark() async {
        guard !benchmarkRunning else { return }
        benchmarkRunning = true
        defer { benchmarkRunning = false }
        benchmark = await probe.benchmark()
    }

    var hasGPU: Bool { probe.device != nil }

    /// Promedio de CPU de los últimos `count` puntos (para no alarmar por un pico aislado).
    func averageCPU(last count: Int) -> Double? {
        let slice = cpuHistory.suffix(count)
        guard slice.count >= min(count, 5) else { return nil }
        return slice.map(\.value).reduce(0, +) / Double(slice.count)
    }
}
