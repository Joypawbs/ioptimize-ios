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
    /// Ancho de banda de memoria de la GPU en GB/s (copia de un búfer grande), si se pudo medir.
    var bandwidthGBs: Double? = nil
}

final class GPUProbe {
    let device: MTLDevice?
    private let queue: MTLCommandQueue?
    private let pipeline: MTLComputePipelineState?
    private let copyPipeline: MTLComputePipelineState?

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
    // Lee y escribe un búfer grande: aquí manda la memoria, no la aritmética.
    kernel void copia(device const float4 *origen [[buffer(0)]],
                      device float4 *destino [[buffer(1)]],
                      uint id [[thread_position_in_grid]]) {
        destino[id] = origen[id] * 1.0001f;
    }
    """

    init() {
        // En una máquina virtual de CI o algún simulador puede no haber GPU: todo queda en nil.
        let device = MTLCreateSystemDefaultDevice()
        self.device = device
        queue = device?.makeCommandQueue()
        let library = device.flatMap { try? $0.makeLibrary(source: Self.source, options: nil) }
        func make(_ name: String) -> MTLComputePipelineState? {
            guard let device, let function = library?.makeFunction(name: name) else { return nil }
            return try? device.makeComputePipelineState(function: function)
        }
        pipeline = make("sonda")
        copyPipeline = make("copia")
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
        let times = await medianTimes(warmUp: warmUp, runs: runs) { await self.computeTime(threads: threads, loops: loops) }
        guard let median = Self.median(times) else { return nil }
        let ops = Double(threads) * Double(loops) * 3 // fma cuenta como 2, sin como 1
        var result = GPUBenchmarkResult(mops: ops / median / 1_000_000, medianMs: median * 1000, runs: times.map { $0 * 1000 })

        // 64 MB de origen y 64 MB de destino: más que las cachés de la GPU, así se mide la memoria
        let vectors = 4_194_304 // float4 de 16 bytes
        let copies = await medianTimes(warmUp: warmUp, runs: runs) { await self.copyTime(vectors: vectors) }
        if let copyMedian = Self.median(copies) {
            let bytes = Double(vectors) * 16 * 2 // cada byte se lee y se escribe
            result.bandwidthGBs = bytes / copyMedian / 1_000_000_000
        }
        return result
    }

    /// Una pasada corta de cálculo: millones de operaciones por segundo según los relojes de la GPU.
    /// La usa la prueba de calor sostenido, que repite pasadas sin parar durante minutos.
    func quickMops(loops: UInt32 = 1_024) async -> Double? {
        let threads = 65_536
        guard let seconds = await computeTime(threads: threads, loops: loops), seconds > 0 else { return nil }
        return Double(threads) * Double(loops) * 3 / seconds / 1_000_000
    }

    private func medianTimes(warmUp: Int, runs: Int, _ measure: () async -> Double?) async -> [Double] {
        for _ in 0..<warmUp { _ = await measure() }
        var times: [Double] = []
        for _ in 0..<runs {
            if let t = await measure() { times.append(t) }
        }
        return times
    }

    private static func median(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.sorted()[values.count / 2]
    }

    private func computeTime(threads: Int, loops: UInt32) async -> Double? {
        guard let device, let pipeline,
              let buffer = device.makeBuffer(length: threads * MemoryLayout<Float>.stride, options: .storageModePrivate)
        else { return nil }
        var loopCount = loops
        return await gpuTime(pipeline: pipeline, threads: threads) { encoder in
            encoder.setBuffer(buffer, offset: 0, index: 0)
            encoder.setBytes(&loopCount, length: MemoryLayout<UInt32>.size, index: 1)
        }
    }

    private func copyTime(vectors: Int) async -> Double? {
        guard let device, let copyPipeline,
              let source = device.makeBuffer(length: vectors * 16, options: .storageModePrivate),
              let destination = device.makeBuffer(length: vectors * 16, options: .storageModePrivate)
        else { return nil }
        return await gpuTime(pipeline: copyPipeline, threads: vectors) { encoder in
            encoder.setBuffer(source, offset: 0, index: 0)
            encoder.setBuffer(destination, offset: 0, index: 1)
        }
    }

    /// Segundos que la GPU estuvo ejecutando el trabajo, según sus propios relojes
    /// (gpuStartTime/gpuEndTime), sin contar la espera en cola ni el tiempo de la CPU.
    private func gpuTime(pipeline: MTLComputePipelineState, threads: Int,
                         bind: (MTLComputeCommandEncoder) -> Void) async -> Double? {
        guard let queue,
              let commands = queue.makeCommandBuffer(),
              let encoder = commands.makeComputeCommandEncoder() else { return nil }
        encoder.setComputePipelineState(pipeline)
        bind(encoder)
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
