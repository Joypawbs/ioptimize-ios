import SwiftUI
import UIKit
import WidgetKit

// Vistas del widget. Están en Shared/ para que la app también pueda dibujarlas
// (el CI las muestra en una pantalla de prueba, porque no puede poner un widget en el inicio).

struct WidgetSmallView: View {
    let snapshot: SharedSnapshot?

    var body: some View {
        if let snapshot {
            VStack(alignment: .leading, spacing: 6) {
                BatteryRing(level: snapshot.batteryLevel)
                    .frame(width: 54, height: 54)
                Spacer(minLength: 0)
                Label(freeText(snapshot), systemImage: "internaldrive")
                    .font(.caption.weight(.semibold))
                Label(thermalText(snapshot), systemImage: "thermometer.medium")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(thermalColor(snapshot))
                Text(snapshot.date, style: .relative)
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        } else {
            WidgetEmptyView()
        }
    }
}

struct WidgetMediumView: View {
    let snapshot: SharedSnapshot?

    var body: some View {
        if let snapshot {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 16) {
                    BatteryRing(level: snapshot.batteryLevel)
                        .frame(width: 64, height: 64)
                    VStack(alignment: .leading, spacing: 8) {
                        row("Espacio libre", freeText(snapshot), icon: "internaldrive", tint: .teal)
                        row("Temperatura", thermalText(snapshot), icon: "thermometer.medium", tint: thermalColor(snapshot))
                        row("Batería", batteryStateText(snapshot), icon: "bolt", tint: Theme.battery)
                    }
                }
                HStack(spacing: 4) {
                    Text("Medido")
                    Text(snapshot.date, style: .relative)
                }
                .font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            WidgetEmptyView()
        }
    }

    private func row(_ title: LocalizedStringKey, _ value: String, icon: String, tint: Color) -> some View {
        HStack {
            Label(title, systemImage: icon).foregroundStyle(.secondary)
            Spacer()
            Text(value).fontWeight(.semibold).foregroundStyle(tint)
        }
        .font(.caption)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

struct WidgetEmptyView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "gauge.with.dots.needle.67percent").font(.title2)
            Text("Abre iOptimize para medir").font(.caption.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct BatteryRing: View {
    let level: Double?

    var body: some View {
        ZStack {
            Circle().stroke(.quaternary, style: StrokeStyle(lineWidth: 7, dash: level == nil ? [3, 4] : []))
            if let level {
                Circle()
                    .trim(from: 0, to: min(max(level, 0), 1))
                    .stroke(level <= 0.2 ? Color.orange : Theme.battery, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 0) {
                Image(systemName: "battery.75percent").font(.caption2)
                Text(level.map { String(format: "%.0f%%", $0 * 100) } ?? "—")
                    .font(.caption.weight(.bold)).monospacedDigit()
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Nivel de batería")
        .accessibilityValue(level.map { String(format: "%.0f %%", $0 * 100) } ?? String(localized: "No disponible"))
    }
}

private func freeText(_ s: SharedSnapshot) -> String {
    guard let free = s.storageFree else { return String(localized: "No disponible") }
    return String(localized: "\(ByteCountFormatter.string(fromByteCount: free, countStyle: .file)) libres")
}

private func thermalText(_ s: SharedSnapshot) -> String {
    (ProcessInfo.ThermalState(rawValue: s.thermal) ?? .nominal).label
}

private func thermalColor(_ s: SharedSnapshot) -> Color {
    switch ProcessInfo.ThermalState(rawValue: s.thermal) ?? .nominal {
    case .nominal: Theme.temperature
    case .fair: Theme.temperature
    case .serious: .orange
    default: .red
    }
}

private func batteryStateText(_ s: SharedSnapshot) -> String {
    s.batteryLevel == nil ? String(localized: "No disponible") : (UIDevice.BatteryState(rawValue: s.batteryState) ?? .unknown).label
}

// MARK: - Pantalla bloqueada (y StandBy usa el pequeño)

/// Círculo de la pantalla bloqueada: nivel de batería como medidor.
struct WidgetCircularView: View {
    let snapshot: SharedSnapshot?

    var body: some View {
        if let snapshot, let level = snapshot.batteryLevel {
            Gauge(value: level) {
                Image(systemName: "battery.75percent")
            } currentValueLabel: {
                Text("\(Int((level * 100).rounded()))")
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .accessibilityLabel(Text("Batería: \(Int((level * 100).rounded())) %"))
        } else {
            // Sin nivel de batería (simulador o sin medición): se dice, no se inventa
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "gauge.with.dots.needle.67percent")
            }
            .accessibilityLabel(Text("Abre iOptimize para medir"))
        }
    }
}

/// Rectángulo de la pantalla bloqueada: batería, espacio libre y temperatura.
struct WidgetRectangularView: View {
    let snapshot: SharedSnapshot?

    var body: some View {
        if let snapshot {
            VStack(alignment: .leading, spacing: 1) {
                Label(snapshot.batteryLevel.map { "\(Int(($0 * 100).rounded())) %" } ?? String(localized: "Batería no disponible"),
                      systemImage: "battery.75percent")
                    .font(.headline)
                Label(freeText(snapshot), systemImage: "internaldrive")
                Label(thermalText(snapshot), systemImage: "thermometer.medium")
            }
            .font(.caption)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        } else {
            Label("Abre iOptimize para medir", systemImage: "gauge.with.dots.needle.67percent")
                .font(.caption)
        }
    }
}
