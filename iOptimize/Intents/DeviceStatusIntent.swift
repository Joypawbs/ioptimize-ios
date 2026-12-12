import AppIntents

/// «¿Cómo está mi iPhone?» en Siri, Atajos y Spotlight. Lee batería, temperatura, memoria,
/// espacio y tiempo encendido en ese momento y responde con el resumen del Advisor.
/// No abre la app ni guarda nada.
struct DeviceStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "Estado del iPhone"
    static let description = IntentDescription("Resume cómo está el iPhone según iOptimize.")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let summary = Advisor.summary(for: .current())
        return .result(value: summary, dialog: "\(summary)")
    }
}

/// Frases para Siri. Deben nombrar la app; las versiones en inglés están en AppShortcuts.xcstrings.
struct iOptimizeShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: DeviceStatusIntent(),
            phrases: [
                "Cómo está mi iPhone en \(.applicationName)",
                "Estado del iPhone en \(.applicationName)",
                "Revisa mi iPhone con \(.applicationName)",
            ],
            shortTitle: "Estado del iPhone",
            systemImageName: "gauge.with.dots.needle.67percent")
    }
}
