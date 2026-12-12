import Foundation
import Metal
import QuartzCore

// iOS no publica el % de uso de la GPU para otras apps. Lo que sí se puede medir con honestidad:
// - qué GPU es y cuánta memoria de GPU ocupa esta app (Metal),
// - a cuántos cuadros por segundo dibuja esta app (CADisplayLink),
// - una prueba de rendimiento a pedido, cronometrada por la propia GPU.

struct GPUInfo {
    var name: String
    var family: String
    var allocatedBytes: UInt64
    var recommendedWorkingSet: UInt64
}

struct GPUBenchmarkResult {
    /// Millones de operaciones por segundo (mediana de varias pasadas).
    var mops: Double
    /// Tiempo de GPU de la pasada mediana, en milisegundos.
    var medianMs: Double
    var runs: [Double]
}

final class GPUProbe {
    let device: MTLDevice?
    private let queue: MTLCommandQueue?
    private let pipeline: MTLComputePipelineState?

    // Cada hilo repite fma + sin: trabajo puramente aritmético, sin depender de la memoria.
    private static let source = """
    #include <metal_stdlib>
    using namespace metal;
    kernel void sonda(device float *datos [[buffer(0)]],
                      constant uint &vueltas [[buffer(1)]],
                      uint id [[thread_position_in_grid]]) {
        float v = datos[id];
        for (uint i = 0; i < vueltas; i++) {
            v = fma(v, 1.000001f, 0.5f);
            v = sin(v);
        }
        datos[id] = v;
    }
    """

    init() {
        // En una máquina virtual de CI o algún simulador puede no haber GPU: todo queda en nil.
        let device = MTLCreateSystemDefaultDevice()
        self.device = device
        queue = device?.makeCommandQueue()
        if let device,
           let library = try? device.makeLibrary(source: Self.source, options: nil),
           let function = library.makeFunction(name: "sonda") {
            pipeline = try? device.makeComputePipelineState(function: function)
        } else {
            pipeline = nil
        }
    }

    var info: GPUInfo? {
        guard let device else { return nil }
        return GPUInfo(name: device.name,
                       family: Self.familyName(device),
                       allocatedBytes: UInt64(device.currentAllocatedSize),
                       recommendedWorkingSet: device.recommendedMaxWorkingSetSize)
    }

    private static func familyName(_ device: MTLDevice) -> String {
        let families: [(MTLGPUFamily, String)] = [
            // .apple9 es la familia más nueva que todo SDK de iOS 26 conoce: más nueva se muestra como «9 o superior».
            (.apple9, String(localized: "Apple 9 o superior")), (.apple8, "Apple 8"),
            (.apple7, "Apple 7"), (.apple6, "Apple 6"),
        ]
        return families.first { device.supportsFamily($0.0) }?.1 ?? "Apple"
    }

    /// Calentamiento + mediana: la GPU baja su reloj cuando está en reposo, así que las primeras
    /// pasadas salen lentas. Se descartan y se reporta la mediana, que ignora picos aislados.
    func benchmark(warmUp: Int = 2, runs: Int = 7) async -> GPUBenchmarkResult? {
        let threads = 65_536
        let loops: UInt32 = 2_048
        for _ in 0..<warmUp { _ = await gpuTime(threads: threads, loops: loops) }
        var times: [Double] = []
        for _ in 0..<runs {
            if let t = await gpuTime(threads: threads, loops: loops) { times.append(t) }
        }
        guard !times.isEmpty else { return nil }
        let sorted = times.sorted()
        let median = sorted[sorted.count / 2]
        let ops = Double(threads) * Double(loops) * 3 // fma cuenta como 2, sin como 1
        return GPUBenchmarkResult(mops: ops / median / 1_000_000, medianMs: median * 1000, runs: times.map { $0 * 1000 })
    }

    /// Segundos que la GPU estuvo ejecutando el trabajo, según sus propios relojes
    /// (gpuStartTime/gpuEndTime), sin contar la espera en cola ni el tiempo de la CPU.
    private func gpuTime(threads: Int, loops: UInt32) async -> Double? {
        guard let device, let queue, let pipeline,
              let buffer = device.makeBuffer(length: threads * MemoryLayout<Float>.stride, options: .storageModePrivate),
              let commands = queue.makeCommandBuffer(),
              let encoder = commands.makeComputeCommandEncoder() else { return nil }
        var loopCount = loops
        encoder.setComputePipelineState(pipeline)
        encoder.setBuffer(buffer, offset: 0, index: 0)
        encoder.setBytes(&loopCount, length: MemoryLayout<UInt32>.size, index: 1)
        let width = min(pipeline.maxTotalThreadsPerThreadgroup, 256)
        encoder.dispatchThreads(MTLSize(width: threads, height: 1, depth: 1),
                                threadsPerThreadgroup: MTLSize(width: width, height: 1, depth: 1))
        encoder.endEncoding()

        return await withCheckedContinuation { continuation in
            commands.addCompletedHandler { done in
                let elapsed = done.gpuEndTime - done.gpuStartTime
                continuation.resume(returning: done.status == .completed && elapsed > 0 ? elapsed : nil)
            }
            commands.commit()
        }
    }
}

/// Cuenta los cuadros que dibuja esta app. Si baja de la tasa máxima de la pantalla, la app
/// (o el sistema por calor / bajo consumo) no está alcanzando a dibujar a tiempo.
final class FrameRateMeter: NSObject {
    private var link: CADisplayLink?
    private var frames = 0
    private var windowStart: CFTimeInterval = 0
    var onUpdate: ((Double) -> Void)?

    func start() {
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
        frames = 0
        windowStart = 0
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        if windowStart == 0 { windowStart = link.timestamp; return }
        frames += 1
        let elapsed = link.timestamp - windowStart
        if elapsed >= 1 {
            onUpdate?(Double(frames) / elapsed)
            frames = 0
            windowStart = link.timestamp
        }
    }
}
