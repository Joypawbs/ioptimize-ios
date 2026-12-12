import Foundation
import SwiftData

enum DataStore {
    /// Todos los modelos de SwiftData de la app. Agregar un modelo nuevo aquí es una migración
    /// ligera: SwiftData crea la tabla sin tocar los datos que ya hay.
    static let schema = Schema([SessionSample.self, BenchmarkRun.self])

    /// Base en disco; si no se puede abrir (por ejemplo, un archivo dañado) se usa una en memoria
    /// para que la app abra igual: se pierde el historial, pero no se cierra al arrancar.
    @MainActor
    static func makeContainer() -> ModelContainer {
        if let container = try? ModelContainer(for: schema) { return container }
        return try! ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }
}
