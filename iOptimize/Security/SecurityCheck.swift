import LocalAuthentication
import SwiftUI
import UIKit

/// Revisión de seguridad con LAContext: solo pregunta si hay código de bloqueo y si Face ID o
/// Touch ID están configurados. No pide autenticarse ni ve ningún dato biométrico.
struct SecurityStatus: Equatable {
    enum Biometry: Equatable { case faceID, touchID, opticID, none }

    var hasPasscode: Bool
    var biometry: Biometry
    var biometryEnrolled: Bool

    static func read() -> SecurityStatus {
        let context = LAContext()
        var error: NSError?
        // .deviceOwnerAuthentication es posible solo si hay código de bloqueo
        let passcode = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
        let biometricContext = LAContext()
        var bioError: NSError?
        let enrolled = biometricContext.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &bioError)
        let type: Biometry = switch biometricContext.biometryType {
        case .faceID: .faceID
        case .touchID: .touchID
        case .opticID: .opticID
        default: .none
        }
        return SecurityStatus(hasPasscode: passcode, biometry: type, biometryEnrolled: enrolled)
    }

    var biometryName: String {
        switch biometry {
        case .faceID: "Face ID"
        case .touchID: "Touch ID"
        case .opticID: "Optic ID"
        case .none: String(localized: "Face ID o Touch ID")
        }
    }

    var allGood: Bool { hasPasscode && (biometry == .none || biometryEnrolled) }
}

struct SecurityCard: View {
    @State private var status = SecurityStatus.read()
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Seguridad", systemImage: status.allGood ? "lock.shield.fill" : "exclamationmark.shield.fill")
                .font(.headline)
            row("Código de bloqueo", ok: status.hasPasscode)
            if status.biometry != .none || !status.biometryEnrolled {
                row(LocalizedStringKey(status.biometryName), ok: status.biometryEnrolled)
            }
            if !status.allGood {
                (status.hasPasscode
                    ? Text("Configura \(status.biometryName) para desbloquear más rápido sin bajar la seguridad.")
                    : Text("Sin código, cualquiera que tome el iPhone puede ver tus datos, y Apple Pay y otras funciones no están protegidas."))
                    .font(.footnote).foregroundStyle(.secondary)
                Text("Ajustes › Face ID y código").font(.footnote.weight(.semibold))
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } label: {
                    Label("Abrir Ajustes", systemImage: "gear").frame(maxWidth: .infinity).padding(.vertical, 4)
                }
                .buttonStyle(.glass)
            } else {
                Text("El iPhone está protegido con código y \(status.biometry == .none ? String(localized: "código") : status.biometryName).")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .glassCard(tint: status.allGood ? .green : .orange)
        .onChange(of: phase) { _, newPhase in
            if newPhase == .active { status = SecurityStatus.read() } // por si volvió de Ajustes
        }
    }

    private func row(_ label: LocalizedStringKey, ok: Bool) -> some View {
        HStack {
            Text(label)
            Spacer()
            Label(ok ? String(localized: "Activado") : String(localized: "Falta"),
                  systemImage: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(ok ? .green : .orange)
                .fontWeight(.semibold)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}
