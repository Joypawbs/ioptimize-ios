import Foundation
import SwiftData
import SwiftUI

enum DataStore {
    /// Todos los modelos de SwiftData de la app. Agregar un modelo nuevo aquí es una migración
    /// ligera: SwiftData crea la tabla sin tocar los datos que ya hay.
    static let schema = Schema([SessionSample.self, BenchmarkRun.self])

    static let iCloudContainer = "iCloud.com.joypawbs.ioptimize"
    static let iCloudKey = "sincronizarICloud"

    enum CloudState: Equatable { case off, on, unavailable }
    /// Cómo arrancó la base en esta apertura de la app.
    @MainActor private(set) static var cloudState: CloudState = .off

    /// Base en disco. Si la persona activó iCloud, la misma base se copia a su base privada de
    /// CloudKit (solo ella puede verla). Si iCloud no está disponible (sin cuenta, o una
    /// instalación sin ese permiso), se usa la base local sin más.
    /// Si ni la local abre (archivo dañado), una en memoria para que la app no se cierre.
    @MainActor
    static func makeContainer() -> ModelContainer {
        if UserDefaults.standard.bool(forKey: iCloudKey) {
            let cloud = ModelConfiguration(schema: schema, cloudKitDatabase: .private(iCloudContainer))
            if FileManager.default.ubiquityIdentityToken != nil, let container = try? ModelContainer(for: schema, configurations: cloud) {
                cloudState = .on
                return container
            }
            cloudState = .unavailable
        }
        let local = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        if let container = try? ModelContainer(for: schema, configurations: local) { return container }
        return try! ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }
}

/// Ajuste de la copia en iCloud, en Optimizar. Apagado por defecto.
struct ICloudSettings: View {
    @AppStorage(DataStore.iCloudKey) private var enabled = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: $enabled) {
                Label("Copia en iCloud", systemImage: "icloud")
            }
            Text("Opcional. Copia el historial y las pruebas a tu iCloud privado para verlos en tus otros iPhone con iOptimize. Solo tú puedes verlos; el desarrollador no tiene acceso. Se aplica al volver a abrir la app.")
                .font(.footnote).foregroundStyle(.secondary)
            switch DataStore.cloudState {
            case .on:
                Label("Activa en esta apertura", systemImage: "checkmark.icloud").font(.footnote).foregroundStyle(.green)
            case .unavailable:
                Label("iCloud no está disponible: revisa tu cuenta en Ajustes, o esta instalación no tiene permiso de iCloud.", systemImage: "xmark.icloud")
                    .font(.footnote).foregroundStyle(.orange)
            case .off:
                EmptyView()
            }
        }
    }
}
