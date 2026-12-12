import Darwin
import Foundation

// Lecturas de CPU, memoria y almacenamiento con las APIs Mach que iOS permite dentro del sandbox.
// Todas devuelven nil cuando el dato no existe: la interfaz muestra «No disponible», nunca un 0 inventado.

/// Número de `integer_t` que ocupa una estructura: Swift no importa las macros `*_COUNT` de C.
@inline(__always)
private func machCount<T>(_ type: T.Type) -> mach_msg_type_number_t {
    mach_msg_type_number_t(MemoryLayout<T>.size / MemoryLayout<integer_t>.size)
}

// MARK: - CPU del sistema

struct CPUReading {
    /// Uso total de todos los núcleos, 0…100.
    var total: Double
    /// Uso de cada núcleo, 0…100.
    var cores: [Double]
}

/// El kernel solo da contadores acumulados de «ticks» por núcleo (usuario, sistema, reposo, nice).
/// El porcentaje sale de la diferencia entre dos lecturas, por eso la primera llamada devuelve nil.
final class CPUReader {
    private var previous: [[UInt32]]?

    func read() -> CPUReading? {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let kr = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount)
        guard kr == KERN_SUCCESS, let info else { return nil }
        // El kernel reservó esta memoria en nuestro espacio: hay que devolverla o se fuga en cada lectura.
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info),
                          vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }

        let states = Int(CPU_STATE_MAX)
        let now: [[UInt32]] = (0..<Int(cpuCount)).map { core in
            (0..<states).map { UInt32(bitPattern: info[core * states + $0]) }
        }
        defer { previous = now }
        guard let previous, previous.count == now.count else { return nil }

        var busyAll = 0.0, totalAll = 0.0
        let cores: [Double] = zip(now, previous).map { cur, old in
            // &- : los contadores son de 32 bits y pueden dar la vuelta; la resta con desbordamiento sigue siendo correcta.
            let user = Double(cur[Int(CPU_STATE_USER)] &- old[Int(CPU_STATE_USER)])
            let system = Double(cur[Int(CPU_STATE_SYSTEM)] &- old[Int(CPU_STATE_SYSTEM)])
            let nice = Double(cur[Int(CPU_STATE_NICE)] &- old[Int(CPU_STATE_NICE)])
            let idle = Double(cur[Int(CPU_STATE_IDLE)] &- old[Int(CPU_STATE_IDLE)])
            let busy = user + system + nice
            let total = busy + idle
            busyAll += busy
            totalAll += total
            return total > 0 ? busy / total * 100 : 0
        }
        guard totalAll > 0 else { return nil }
        return CPUReading(total: busyAll / totalAll * 100, cores: cores)
    }
}

// MARK: - CPU de esta app

/// Suma el uso de cada hilo de este proceso (puede pasar de 100 % si usa varios núcleos).
func appCPUUsage() -> Double? {
    var threads: thread_act_array_t?
    var count: mach_msg_type_number_t = 0
    guard task_threads(mach_task_self_, &threads, &count) == KERN_SUCCESS, let threads else { return nil }
    defer {
        vm_deallocate(mach_task_self_, vm_address_t(bitPattern: threads),
                      vm_size_t(Int(count) * MemoryLayout<thread_t>.stride))
    }

    var total = 0.0
    for index in 0..<Int(count) {
        var info = thread_basic_info()
        var infoCount = machCount(thread_basic_info.self)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(infoCount)) {
                thread_info(threads[index], thread_flavor_t(THREAD_BASIC_INFO), $0, &infoCount)
            }
        }
        if kr == KERN_SUCCESS, info.flags & TH_FLAGS_IDLE == 0 {
            total += Double(info.cpu_usage) / Double(TH_USAGE_SCALE) * 100
        }
        // task_threads nos dio un derecho de envío por cada hilo: se libera uno a uno.
        mach_port_deallocate(mach_task_self_, threads[index])
    }
    return total
}

// MARK: - Memoria

struct MemoryReading {
    var used: UInt64
    var total: UInt64
    var appFootprint: UInt64?
    var fraction: Double { total > 0 ? Double(used) / Double(total) : 0 }
}

func readMemory() -> MemoryReading? {
    var stats = vm_statistics64()
    var count = machCount(vm_statistics64.self)
    let kr = withUnsafeMutablePointer(to: &stats) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
        }
    }
    guard kr == KERN_SUCCESS else { return nil }
    let page = UInt64(vm_kernel_page_size)
    // «En uso» = páginas activas + fijas (wired) + comprimidas, como el Monitor de Actividad de macOS.
    let used = (UInt64(stats.active_count) + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * page
    return MemoryReading(used: used, total: ProcessInfo.processInfo.physicalMemory, appFootprint: appFootprint())
}

/// La memoria que iOS le cuenta a esta app (la misma cifra que usa para cerrarla si se pasa).
func appFootprint() -> UInt64? {
    var info = task_vm_info_data_t()
    var count = machCount(task_vm_info_data_t.self)
    let kr = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    return kr == KERN_SUCCESS ? info.phys_footprint : nil
}

// MARK: - Almacenamiento

struct StorageReading {
    var available: Int64
    var total: Int64
    var freeFraction: Double { total > 0 ? Double(available) / Double(total) : 0 }
}

func readStorage() -> StorageReading? {
    let url = URL(fileURLWithPath: NSHomeDirectory())
    guard let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]),
          let available = values.volumeAvailableCapacityForImportantUsage,
          let total = values.volumeTotalCapacity else { return nil }
    return StorageReading(available: available, total: Int64(total))
}

// MARK: - Tiempo encendido

/// Segundos desde el último arranque del iPhone.
/// `ProcessInfo.systemUptime` solo cuenta el tiempo DESPIERTO (se detiene mientras el iPhone duerme
/// con la pantalla apagada), así que se quedaría corto. La hora real de arranque está en la
/// variable del kernel `kern.boottime`; systemUptime queda como respaldo si no se puede leer.
func timeSinceBoot() -> TimeInterval {
    var boot = timeval()
    var size = MemoryLayout<timeval>.size
    var mib: [Int32] = [CTL_KERN, KERN_BOOTTIME]
    if sysctl(&mib, 2, &boot, &size, nil, 0) == 0, boot.tv_sec > 0 {
        let bootDate = Date(timeIntervalSince1970: TimeInterval(boot.tv_sec) + TimeInterval(boot.tv_usec) / 1_000_000)
        let elapsed = Date().timeIntervalSince(bootDate)
        if elapsed > 0 { return elapsed }
    }
    return ProcessInfo.processInfo.systemUptime
}
