import AppIntents
import SwiftUI
import WidgetKit

/// Botón del Centro de control (y de la pantalla bloqueada o el botón de Acción): abre Hoy.
struct OpenTodayControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.joypawbs.ioptimize.control.hoy") {
            ControlWidgetButton(action: OpenIOptimizeIntent(destination: .hoy)) {
                Label("Estado del iPhone", systemImage: "gauge.with.dots.needle.67percent")
            }
        }
        .displayName("Abrir Hoy")
        .description("Abre iOptimize en Hoy.")
    }
}

/// Botón que abre iOptimize y empieza la prueba de rendimiento.
struct StartBenchmarkControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.joypawbs.ioptimize.control.prueba") {
            ControlWidgetButton(action: OpenIOptimizeIntent(destination: .prueba)) {
                Label("Prueba de rendimiento", systemImage: "speedometer")
            }
        }
        .displayName("Empezar prueba")
        .description("Abre iOptimize y empieza la prueba de rendimiento.")
    }
}
