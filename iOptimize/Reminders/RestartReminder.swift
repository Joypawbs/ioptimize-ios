import Foundation
import SwiftUI
import UserNotifications

/// Aviso local para reiniciar el iPhone cuando lleva muchos días encendido.
/// Se calcula con la hora de arranque (systemUptime / kern.boottime) y se vuelve a programar
/// cada vez que se abre la app, porque tras un reinicio la cuenta empieza de cero.
/// Es una notificación local: no pasa por ningún servidor.
@MainActor
enum RestartReminder {
    static let enabledKey = "recordatorioReinicio"
    static let daysKey = "recordatorioReinicioDias"
    private static let id = "reinicio"

    static var enabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }
    static var days: Int {
        let value = UserDefaults.standard.integer(forKey: daysKey)
        return value > 0 ? value : 7
    }

    /// Pide permiso (solo al activar el recordatorio) y programa el aviso. Devuelve false si se negó.
    static func enable() async -> Bool {
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        UserDefaults.standard.set(granted, forKey: enabledKey)
        if granted { await reschedule() }
        return granted
    }

    static func disable() {
        UserDefaults.standard.set(false, forKey: enabledKey)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }

    /// La fecha del aviso: arranque + N días. Si ya pasó, mañana a las 10:00.
    nonisolated static func fireDate(uptime: TimeInterval, days: Int, now: Date = Date(), calendar: Calendar = .current) -> Date {
        let target = now.addingTimeInterval(-uptime + Double(days) * 86_400)
        if target > now.addingTimeInterval(60) { return target }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        return calendar.date(bySettingHour: 10, minute: 0, second: 0, of: tomorrow) ?? tomorrow
    }

    static func reschedule() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard enabled else { return }
        let date = fireDate(uptime: timeSinceBoot(), days: days)
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Toca reiniciar el iPhone")
        content.body = String(localized: "Lleva \(days) días o más encendido. Reiniciarlo vacía la memoria y cierra procesos trabados. Si ya lo reiniciaste, abre iOptimize y el aviso se reprograma.")
        content.sound = .default
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let request = UNNotificationRequest(identifier: id, content: content,
                                            trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
        try? await center.add(request)
    }
}

/// Ajuste del recordatorio en Optimizar.
struct RestartReminderSettings: View {
    @AppStorage(RestartReminder.enabledKey) private var enabled = false
    @AppStorage(RestartReminder.daysKey) private var days = 7
    @State private var denied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding(get: { enabled }, set: { newValue in
                Task {
                    if newValue { denied = !(await RestartReminder.enable()) } else { RestartReminder.disable() }
                }
            })) {
                Label("Recordarme reiniciar", systemImage: "bell.badge")
            }
            if enabled {
                Picker("Avisar a los", selection: $days) {
                    Text("7 días").tag(7)
                    Text("14 días").tag(14)
                    Text("30 días").tag(30)
                }
                .pickerStyle(.menu)
                .onChange(of: days) { Task { await RestartReminder.reschedule() } }
            }
            if denied {
                Text("Sin permiso de notificaciones: actívalo en Ajustes › Notificaciones › iOptimize.")
                    .font(.footnote).foregroundStyle(.orange)
            }
            Text("Es un aviso local según el tiempo encendido; no pasa por internet.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}
