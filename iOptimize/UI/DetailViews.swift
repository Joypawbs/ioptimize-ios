import Charts
import SwiftUI

struct MetricDetailView: View {
    let kind: MetricKind

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                switch kind {
                case .cpu: CPUDetail()
                case .gpu: GPUDetail()
                case .battery: BatteryDetail()
                case .memory: MemoryDetail()
                case .temperature: TemperatureDetail()
                }
            }
            .padding()
        }
        .background { AppBackground() }
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.large)
    }
}

// MARK: - CPU

private struct CPUDetail: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Uso total").font(.headline)
            HistoryChart(samples: monitor.cpuHistory, tint: Theme.cpu, unit: "%", label: "Historial de uso de CPU")
        }
        .glassCard(tint: Theme.cpu)

        if let cores = monitor.cpu?.cores, !cores.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Por núcleo").font(.headline)
                Chart(Array(cores.enumerated()), id: \.offset) { item in
                    BarMark(x: .value("Núcleo", "\(item.offset + 1)"), y: .value("%", item.element))
                        .foregroundStyle(Theme.cpu.gradient)
                        .cornerRadius(6)
                        .accessibilityLabel("Núcleo \(item.offset + 1)")
                        .accessibilityValue(Fmt.percent(item.element))
                }
                .chartYScale(domain: 0...100)
                .frame(height: 150)
                .accessibilityLabel("Uso por núcleo")
            }
            .glassCard()
        }

        VStack(spacing: 12) {
            StatRow(label: "Todo el sistema", value: Fmt.percent(monitor.cpu?.total), icon: "cpu")
            StatRow(label: "Solo esta app", value: Fmt.percent(monitor.appCPU), icon: "app.badge")
            StatRow(label: "Núcleos activos", value: "\(ProcessInfo.processInfo.activeProcessorCount)", icon: "square.grid.3x3")
        }
        .glassCard()

        Text("iOS no deja ver cuánto CPU usa cada app; solo el total del sistema y el de esta app.")
            .font(.footnote).foregroundStyle(.secondary)
    }
}

// MARK: - GPU

private struct GPUDetail: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        if !monitor.hasGPU {
            ContentUnavailableView("GPU no disponible", systemImage: "square.stack.3d.up.slash",
                                   description: Text("Este dispositivo no ofrece Metal."))
        } else {
            VStack(alignment: .leading, spacing: 12) {
                Text("Memoria de GPU de esta app").font(.headline)
                HistoryChart(samples: monitor.gpuMemoryHistory, tint: Theme.gpu, unit: "MB", label: "Historial de memoria de GPU", maxValue: nil)
            }
            .glassCard(tint: Theme.gpu)

            VStack(spacing: 12) {
                StatRow(label: "Chip", value: monitor.gpu?.name ?? "—", icon: "square.stack.3d.up")
                StatRow(label: "Familia", value: monitor.gpu?.family ?? "—", icon: "tag")
                StatRow(label: "Cuadros por segundo",
                        value: monitor.frameRate.map { fps in
                            let now = String(format: "%.0f", fps), top = String(format: "%.0f", monitor.maxFrameRate)
                            return String(localized: "\(now) de \(top)")
                        } ?? String(localized: "Midiendo…"),
                        icon: "speedometer")
                StatRow(label: "Límite recomendado", value: Fmt.bytes(monitor.gpu?.recommendedWorkingSet), icon: "memorychip")
            }
            .glassCard()

            benchmarkCard

            Text("iOS no publica el % de uso de la GPU de otras apps. La prueba mide cuánto rinde tu GPU ahora: si sale baja, el calor o el Modo de bajo consumo la están limitando.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var benchmarkCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Prueba de rendimiento", systemImage: "flame").font(.headline)
            if let result = monitor.benchmark {
                HStack(alignment: .firstTextBaseline) {
                    Text(String(format: "%.0f", result.mops)).font(.system(.largeTitle, design: .rounded, weight: .bold))
                    Text("millones de op/s").foregroundStyle(.secondary)
                }
                Text("Mediana de \(result.runs.count) pasadas: \(String(format: "%.1f", result.medianMs)) ms")
                    .font(.footnote).foregroundStyle(.secondary)
                if let bandwidth = result.bandwidthGBs {
                    Text("Memoria de la GPU: \(String(format: "%.1f", bandwidth)) GB/s")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            Button {
                Task { await monitor.runBenchmark() }
            } label: {
                Label(monitor.benchmarkRunning ? String(localized: "Midiendo…") : String(localized: "Medir la GPU"), systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.glassProminent)
            .tint(.purple)
            .disabled(monitor.benchmarkRunning)
        }
        .glassCard(tint: Theme.gpu)
        // El contador de cuadros fuerza la pantalla a su máximo: solo mientras se ve esta pantalla.
        .onAppear { monitor.setFrameMeter(true) }
        .onDisappear { monitor.setFrameMeter(false) }
    }
}

// MARK: - Batería

private struct BatteryDetail: View {
    @Environment(Monitor.self) private var monitor

    private func chargeText(_ b: BatteryReading) -> String {
        guard b.state == .charging else { return String(localized: "Solo al cargar") }
        guard let level = b.level, level < 0.8 else { return String(localized: "Sobre 80 %: iOS la frena") }
        guard let rate = b.chargePerMinute, let speed = b.chargeSpeed else { return String(localized: "Calculando…") }
        return String(format: "%.1f %%/min · ", rate) + speed.label
    }

    var body: some View {
        let b = monitor.battery
        if b.level == nil {
            ContentUnavailableView("Batería no disponible", systemImage: "battery.0percent",
                                   description: Text("Este dispositivo no informa el nivel (por ejemplo, el simulador)."))
        } else {
            VStack(alignment: .leading, spacing: 12) {
                Text("Nivel").font(.headline)
                HistoryChart(samples: monitor.batteryHistory, tint: Theme.battery, unit: "%", label: "Historial del nivel de batería")
            }
            .glassCard(tint: Theme.battery)
        }

        VStack(spacing: 12) {
            StatRow(label: "Nivel", value: b.level.map { Fmt.percent($0 * 100) } ?? Fmt.unavailable, icon: "battery.75percent")
            StatRow(label: "Estado", value: b.state.label, icon: "bolt")
            StatRow(label: "Ritmo de descarga",
                    value: b.state != .unplugged ? String(localized: "Solo sin cargador") : b.drainPerHour.map { String(format: "%.1f %%/h", $0) } ?? String(localized: "Calculando…"),
                    icon: "chart.line.downtrend.xyaxis")
            StatRow(label: "Tiempo restante", value: b.state != .unplugged ? "—" : Fmt.hours(b.hoursLeft), icon: "hourglass")
            StatRow(label: "Velocidad de carga", value: chargeText(b), icon: "bolt.batteryblock")
            StatRow(label: "Modo de bajo consumo", value: b.lowPowerMode ? String(localized: "Activado") : String(localized: "Desactivado"), icon: "leaf")
            StatRow(label: "Temperatura", value: b.thermal.label, icon: "thermometer.medium")
        }
        .glassCard()

        if b.chargeSpeed == .slow {
            Label("Carga lenta: puede ser un cargador de poca potencia, un cable o puerto con problemas, calor, o usar el iPhone mientras carga.", systemImage: "tortoise.fill")
                .font(.footnote).foregroundStyle(.orange)
        }

        Text("El ritmo se calcula con los cambios reales del nivel mientras la app está abierta; tarda unos minutos. iOS no deja ver la salud de la batería ni sus ciclos desde una app: están en Ajustes › Batería › Salud.")
            .font(.footnote).foregroundStyle(.secondary)
    }
}

// MARK: - Memoria

private struct MemoryDetail: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Memoria en uso").font(.headline)
            HistoryChart(samples: monitor.memoryHistory, tint: Theme.memory, unit: "%", label: "Historial de memoria en uso")
        }
        .glassCard(tint: Theme.memory)

        VStack(spacing: 12) {
            StatRow(label: "En uso", value: Fmt.bytes(monitor.memory?.used), icon: "memorychip")
            StatRow(label: "Total", value: Fmt.bytes(monitor.memory?.total), icon: "square.stack")
            StatRow(label: "Esta app", value: Fmt.bytes(monitor.memory?.appFootprint), icon: "app.badge")
        }
        .glassCard()

        Text("Es normal que iOS use casi toda la memoria: guarda apps abiertas para volver a ellas rápido y la libera sola cuando hace falta.")
            .font(.footnote).foregroundStyle(.secondary)
    }
}

// MARK: - Temperatura

/// iOS no da grados: da un estado de 4 niveles. Se dibuja en escalones, sin inventar °C.
private struct TemperatureDetail: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Estado térmico").font(.headline)
            Chart(monitor.thermalHistory) { s in
                LineMark(x: .value("Hora", s.date), y: .value("Temperatura", s.value))
                    .foregroundStyle(Theme.temperature)
                    .lineStyle(StrokeStyle(lineWidth: 2.5))
                    .interpolationMethod(.stepEnd)
                    .accessibilityLabel(s.date.formatted(date: .omitted, time: .standard))
                    .accessibilityValue((ProcessInfo.ThermalState(rawValue: Int(s.value)) ?? .nominal).label)
            }
            .chartYScale(domain: 0...3)
            .chartYAxis {
                AxisMarks(values: [0, 1, 2, 3]) { mark in
                    AxisGridLine()
                    AxisValueLabel { Text((ProcessInfo.ThermalState(rawValue: mark.as(Int.self) ?? 0) ?? .nominal).label) }
                }
            }
            .frame(height: 180)
            .accessibilityLabel("Estado térmico")
        }
        .glassCard(tint: Theme.temperature)

        VStack(alignment: .leading, spacing: 12) {
            StatRow(label: "Ahora", value: monitor.battery.thermal.label, icon: "thermometer.medium")
            Text("iOS no deja a las apps leer grados: solo dice si el iPhone está normal, tibio, caliente o en estado crítico. Cuando se calienta, baja la velocidad del chip para protegerse.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .glassCard()
    }
}
