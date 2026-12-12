import SwiftUI
import WidgetKit

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: SharedSnapshot?
}

/// El widget no mide: lee la última medición que la app dejó en el App Group.
/// La app pide recargarlo cuando guarda una medición nueva (ver WidgetSync).
struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry {
        SnapshotEntry(date: Date(), snapshot: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(SnapshotEntry(date: Date(), snapshot: SharedSnapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        // .never: solo cambia cuando la app guarda algo nuevo. El «hace X min» se actualiza solo.
        completion(Timeline(entries: [SnapshotEntry(date: Date(), snapshot: SharedSnapshot.load())], policy: .never))
    }
}

struct StatusWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    var body: some View {
        Group {
            switch family {
            case .systemMedium: WidgetMediumView(snapshot: entry.snapshot)
            case .accessoryCircular: WidgetCircularView(snapshot: entry.snapshot)
            case .accessoryRectangular: WidgetRectangularView(snapshot: entry.snapshot)
            default: WidgetSmallView(snapshot: entry.snapshot)
            }
        }
        .containerBackground(for: .widget) {
            LinearGradient(colors: [.indigo.opacity(0.35), .teal.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

struct StatusWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "EstadoDelIPhone", provider: SnapshotProvider()) { entry in
            StatusWidgetView(entry: entry)
        }
        .configurationDisplayName("Estado del iPhone")
        .description("Batería, espacio libre y temperatura de la última medición de iOptimize.")
        // En StandBy y en la pantalla bloqueada el sistema quita el fondo; el contenido no depende de él
        .containerBackgroundRemovable(true)
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

@main
struct iOptimizeWidgetBundle: WidgetBundle {
    var body: some Widget {
        StatusWidget()
        OpenTodayControl()
        StartBenchmarkControl()
        TestLiveActivity()
    }
}
