import Foundation
import SwiftData

/// Un resultado de la prueba de rendimiento. Se guarda para comparar este iPhone consigo mismo;
/// junto a las cifras se anotan las condiciones (temperatura, bajo consumo) que las afectan.
@Model
final class BenchmarkRun {
    var date: Date = Date.distantPast
    /// Millones de vueltas por segundo en un núcleo.
    var cpuSingle: Double = 0
    /// Millones de vueltas por segundo con todos los núcleos.
    var cpuMulti: Double = 0
    var cores: Int = 0
    /// Millones de operaciones por segundo de la GPU (aritmética).
    var gpuCompute: Double?
    /// GB/s de memoria de la GPU.
    var gpuBandwidth: Double?
    /// MB/s al escribir y leer un archivo grande.
    var storageWrite: Double?
    var storageRead: Double?
    var thermal: Int = 0
    var lowPowerMode: Bool = false
    var appVersion: String = ""
    /// Versión de iOS con la que se hizo la prueba.
    var osVersion: String?

    init(date: Date = Date(), cpuSingle: Double, cpuMulti: Double, cores: Int,
         gpuCompute: Double?, gpuBandwidth: Double?, storageWrite: Double?, storageRead: Double?,
         thermal: Int, lowPowerMode: Bool, appVersion: String) {
        self.date = date
        self.cpuSingle = cpuSingle
        self.cpuMulti = cpuMulti
        self.cores = cores
        self.gpuCompute = gpuCompute
        self.gpuBandwidth = gpuBandwidth
        self.storageWrite = storageWrite
        self.storageRead = storageRead
        self.thermal = thermal
        self.lowPowerMode = lowPowerMode
        self.appVersion = appVersion
    }

    /// Las seis medidas, en sus unidades. Las que faltan (sin GPU, sin espacio) son nil.
    var parts: [Double?] { [cpuSingle, cpuMulti, gpuCompute, gpuBandwidth, storageWrite, storageRead] }

    /// Todas las medidas presentes: solo entonces la puntuación es comparable con otra completa.
    var isComplete: Bool { parts.allSatisfy { ($0 ?? 0) > 0 } }

    /// Media geométrica de las seis medidas. No usa cifras de referencia de ningún otro equipo:
    /// el número en sí no significa nada, pero las proporciones sí. Si sube un 10 %, el iPhone
    /// rindió un 10 % más en conjunto, y ninguna medida pesa más por estar en unidades más grandes.
    var score: Double? {
        guard isComplete else { return nil }
        let values = parts.compactMap { $0 }
        return exp(values.map { log($0) }.reduce(0, +) / Double(values.count))
    }
}
