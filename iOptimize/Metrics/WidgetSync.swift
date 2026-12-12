import Foundation
import UIKit
import WidgetKit

/// Copia la medición al App Group y avisa al widget. iOS limita cuántas veces al día se puede
/// recargar un widget, así que solo se pide cuando algo cambió de verdad o pasaron 15 minutos.
@MainActor
final class WidgetSync {
    private var lastReload: Date = .distantPast
    private var lastShown: SharedSnapshot?

    func update(battery: BatteryReading, storage: StorageReading?, now: Date = Date()) {
        let snapshot = SharedSnapshot(
            date: now,
            batteryLevel: battery.level,
            batteryState: battery.state.rawValue,
            storageFree: storage?.available,
            storageTotal: storage?.total,
            thermal: battery.thermal.rawValue)
        snapshot.save()

        let changed: Bool = {
            guard let old = lastShown else { return true }
            let levelJump = abs((old.batteryLevel ?? -1) - (snapshot.batteryLevel ?? -1)) >= 0.05
            return levelJump || old.thermal != snapshot.thermal || old.batteryState != snapshot.batteryState
        }()
        if changed || now.timeIntervalSince(lastReload) >= 15 * 60 {
            lastReload = now
            lastShown = snapshot
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
