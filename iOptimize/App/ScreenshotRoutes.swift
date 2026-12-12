import SwiftUI

/// Pantallas que el CI abre con el argumento de arranque «-abrir <nombre>» para sacar capturas
/// (un usuario no puede pasar argumentos de arranque, así que en la app normal no hace nada).
enum ScreenshotRoute: String, Identifiable {
    case historial, widget
    var id: String { rawValue }

    static var requested: ScreenshotRoute? {
        UserDefaults.standard.string(forKey: "abrir").flatMap(ScreenshotRoute.init(rawValue:))
    }

    @MainActor @ViewBuilder
    var view: some View {
        switch self {
        case .historial:
            NavigationStack { HistoryView() }
        case .widget:
            WidgetGallery()
        }
    }
}

/// Los dos tamaños del widget dibujados con la última medición, como los vería el inicio.
private struct WidgetGallery: View {
    var body: some View {
        let snapshot = SharedSnapshot.load()
        VStack(spacing: 24) {
            Text("Widget").font(.title.bold())
            WidgetSmallView(snapshot: snapshot)
                .padding(16)
                .frame(width: 170, height: 170)
                .background(widgetBackground, in: .rect(cornerRadius: 22))
            WidgetMediumView(snapshot: snapshot)
                .padding(16)
                .frame(width: 360, height: 170)
                .background(widgetBackground, in: .rect(cornerRadius: 22))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { AppBackground() }
    }

    private var widgetBackground: some ShapeStyle {
        LinearGradient(colors: [.indigo.opacity(0.35), .teal.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}
