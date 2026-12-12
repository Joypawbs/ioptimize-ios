import SwiftData
import SwiftUI

@main
struct iOptimizeApp: App {
    private let container: ModelContainer
    @State private var monitor: Monitor

    init() {
        let container = DataStore.makeContainer()
        self.container = container
        let history = HistoryStore(container: container)
        history.purgeIfDue()
        _monitor = State(initialValue: Monitor(history: history))
    }
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(monitor)
                .modelContainer(container)
        }
        // Solo se mide con la app abierta: en segundo plano iOS no deja usar la GPU
        // y seguir leyendo gastaría la batería que se está midiendo.
        .onChange(of: phase, initial: true) { _, newPhase in
            if newPhase == .active {
                monitor.start()
                Task { await RestartReminder.reschedule() }
            } else {
                monitor.stop()
            }
        }
    }
}

struct RootView: View {
    // Se guarda en UserDefaults: la bienvenida no vuelve a salir. (En el CI se salta con el
    // argumento de arranque «-bienvenidaVista YES», que UserDefaults lee solo.)
    @AppStorage("bienvenidaVista") private var welcomeSeen = false
    @State private var route = ScreenshotRoute.requested
    @State private var tab = AppTab.hoy
    @State private var benchmarkFromControl = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        // El TabView de iOS 26+ ya trae la barra de pestañas de cristal líquido flotante.
        TabView(selection: $tab) {
            Tab("Hoy", systemImage: "gauge.with.dots.needle.67percent", value: AppTab.hoy) {
                DashboardView { tab = .consejos }
            }
            Tab("Pruebas", systemImage: "checklist", value: AppTab.pruebas) {
                TestsView()
            }
            Tab("Historial", systemImage: "clock.arrow.circlepath", value: AppTab.historial) {
                NavigationStack { HistoryView() }
            }
            Tab("Consejos", systemImage: "lightbulb", value: AppTab.consejos) {
                OptimizeView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .sheet(isPresented: Binding(get: { !welcomeSeen }, set: { if !$0 { welcomeSeen = true } })) {
            WelcomeView { welcomeSeen = true }
        }
        .fullScreenCover(item: $route) { $0.view }
        // Lo que pidió el control del Centro de control (se lee al abrir la app)
        .onChange(of: phase, initial: true) { _, newPhase in
            guard newPhase == .active, let destination = ControlRequest.take() else { return }
            switch destination {
            case .hoy: tab = .hoy
            case .prueba:
                tab = .pruebas
                benchmarkFromControl = true
            }
        }
        .sheet(isPresented: $benchmarkFromControl) {
            NavigationStack { BenchmarkView(autoStart: true) }
        }
    }
}

enum AppTab: Hashable { case hoy, pruebas, historial, consejos }
