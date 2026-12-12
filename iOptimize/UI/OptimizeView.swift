import SwiftUI

struct OptimizeView: View {
    @Environment(Monitor.self) private var monitor
    @State private var freedMessage: String?

    var body: some View {
        @Bindable var monitor = monitor
        let items = Advisor.recommendations(for: monitor)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    summary(items)

                    GlassEffectContainer(spacing: 12) {
                        VStack(spacing: 12) {
                            ForEach(items) { RecommendationCard(item: $0) }
                        }
                    }
                    .animation(.smooth, value: items.map(\.id))

                    NavigationLink { PhotoReviewView() } label: {
                        HStack {
                            Label("Fotos que podrías borrar", systemImage: "photo.stack").font(.headline)
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(.secondary)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .glassCard()

                    NavigationLink { ContactDuplicatesView() } label: {
                        HStack {
                            Label("Contactos duplicados", systemImage: "person.2.badge.gearshape").font(.headline)
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(.secondary)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .glassCard()

                    SecurityCard()

                    NavigationLink {
                        BenchmarkView()
                    } label: {
                        HStack {
                            Label("Prueba de rendimiento", systemImage: "speedometer").font(.headline)
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(.secondary)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .glassCard(tint: .purple)

                    VStack(alignment: .leading, spacing: 14) {
                        Label("Esta app", systemImage: "app.badge").font(.headline)
                        Picker("Frecuencia de medición", selection: $monitor.speed) {
                            ForEach(SamplingSpeed.allCases) { Text($0.label).tag($0) }
                        }
                        .pickerStyle(.menu)
                        Text("Medir menos seguido hace que iOptimize gaste menos batería.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Divider()
                        RestartReminderSettings()
                        Divider()
                        ICloudSettings()
                        Divider()
                        Button {
                            let freed = Advisor.clearOwnCaches()
                            let size = ByteCountFormatter.string(fromByteCount: freed, countStyle: .file)
                            freedMessage = String(localized: "Se liberaron \(size) de iOptimize.")
                        } label: {
                            Label("Vaciar la caché de iOptimize", systemImage: "trash")
                                .frame(maxWidth: .infinity).padding(.vertical, 4)
                        }
                        .buttonStyle(.glass)
                        if let freedMessage {
                            Text(freedMessage).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .glassCard()

                    Label("Todo se mide y se queda en tu iPhone. Solo sale algo si tú inicias la prueba de internet o activas la copia en iCloud.", systemImage: "hand.raised.fill")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)

                    Text("Ninguna app de iOS puede cerrar otras apps ni liberar su memoria: por eso iOptimize te dice qué está frenando el iPhone y dónde arreglarlo, en vez de prometer un «acelerador».")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .background { AppBackground() }
            .navigationTitle("Optimizar")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { ReportShareMenu() }
            }
        }
    }

    private func summary(_ items: [Recommendation]) -> some View {
        let worst = items.map(\.severity).max() ?? .ok
        let issues = items.filter { $0.severity >= .warning }.count
        return HStack(spacing: 16) {
            Image(systemName: worst >= .warning ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.largeTitle)
                .imageScale(.large)
                .accessibilityHidden(true)
                .foregroundStyle(worst.tint)
                .symbolEffect(.bounce, value: issues)
            VStack(alignment: .leading, spacing: 4) {
                Group {
                    if issues == 0 { Text("Rendimiento bien") }
                    else if issues == 1 { Text("1 cosa por revisar") }
                    else { Text("\(issues) cosas por revisar") }
                }
                .font(.title3.weight(.bold))
                Text("Se revisa solo con cada medición.").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .glassCard(tint: worst.tint)
    }
}

private struct RecommendationCard: View {
    let item: Recommendation

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: item.icon)
                .font(.title2)
                .foregroundStyle(item.severity.tint)
                .frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(item.title).font(.headline)
                Text(item.detail).font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let path = item.path {
                    Label(path, systemImage: "gear")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .adaptiveGlass(tint: item.severity.tint)
                }
            }
        }
        .glassCard(tint: item.severity == .ok ? nil : item.severity.tint)
        .accessibilityElement(children: .combine)
    }
}
