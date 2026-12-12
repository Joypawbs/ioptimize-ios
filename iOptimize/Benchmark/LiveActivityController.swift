import ActivityKit
import Foundation

/// Inicia, actualiza y termina la actividad en vivo de una prueba. Si la persona apagó las
/// actividades en vivo para iOptimize (Ajustes › iOptimize), no hace nada.
@MainActor
final class LiveActivityController {
    private var activity: Activity<TestActivityAttributes>?

    func start(name: String, phase: String) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled, activity == nil else { return }
        let state = TestActivityAttributes.ContentState(progress: 0, phase: phase, finished: false)
        activity = try? Activity.request(attributes: TestActivityAttributes(testName: name),
                                         content: ActivityContent(state: state, staleDate: nil))
    }

    func update(progress: Double, phase: String) {
        guard let activity else { return }
        let state = TestActivityAttributes.ContentState(progress: min(max(progress, 0), 1), phase: phase, finished: false)
        Task { await activity.update(ActivityContent(state: state, staleDate: nil)) }
    }

    /// Deja el resultado visible un momento y luego la quita.
    func end(summary: String) {
        guard let activity else { return }
        self.activity = nil
        let state = TestActivityAttributes.ContentState(progress: 1, phase: summary, finished: true)
        Task { await activity.end(ActivityContent(state: state, staleDate: nil), dismissalPolicy: .after(.now + 60)) }
    }
}
