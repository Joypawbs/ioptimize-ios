import SwiftUI

@main
struct iOptimizeApp: App {
    @State private var monitor = Monitor()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(monitor)
        }
        // Solo se mide con la app abierta: en segundo plano iOS no deja usar la GPU
        // y seguir leyendo gastaría la batería que se está midiendo.
        .onChange(of: phase, initial: true) { _, newPhase in
            if newPhase == .active { monitor.start() } else { monitor.stop() }
        }
    }
}

struct RootView: View {
    var body: some View {
        // El TabView de iOS 26+ ya trae la barra de pestañas de cristal líquido flotante.
        TabView {
            Tab("Panel", systemImage: "gauge.with.dots.needle.67percent") {
                DashboardView()
            }
            Tab("Optimizar", systemImage: "wand.and.sparkles") {
                OptimizeView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
    }
}
