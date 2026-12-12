import ActivityKit
import SwiftUI
import WidgetKit

/// Cómo se ve la prueba en la pantalla bloqueada y en la Dynamic Island.
struct TestLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TestActivityAttributes.self) { context in
            HStack(spacing: 14) {
                ProgressRing(progress: context.state.progress, finished: context.state.finished)
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.testName).font(.headline)
                    Text(context.state.phase).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding()
            .accessibilityElement(children: .combine)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    ProgressRing(progress: context.state.progress, finished: context.state.finished)
                        .frame(width: 36, height: 36)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.testName).font(.headline).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.state.phase).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                }
            } compactLeading: {
                Image(systemName: context.state.finished ? "checkmark.circle.fill" : "speedometer")
            } compactTrailing: {
                Text("\(Int((context.state.progress * 100).rounded())) %").font(.metric(.body, weight: .semibold))
            } minimal: {
                ProgressRing(progress: context.state.progress, finished: context.state.finished)
            }
        }
    }
}

private struct ProgressRing: View {
    let progress: Double
    let finished: Bool

    var body: some View {
        ZStack {
            Circle().stroke(.secondary.opacity(0.3), lineWidth: 4)
            Circle().trim(from: 0, to: progress)
                .stroke(finished ? Color.green : Color.purple, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .accessibilityLabel(Text("Progreso: \(Int((progress * 100).rounded())) %"))
    }
}
