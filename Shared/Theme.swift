import SwiftUI

/// Colores fijos de iOptimize 2.0: cada métrica tiene SU color y es el mismo en anillos,
/// gráficas y widgets, para reconocerla de un vistazo en cualquier pantalla.
enum Theme {
    static let cpu = Color(hex: 0xFF6B5B)
    static let memory = Color(hex: 0x8B7BFF)
    static let gpu = Color(hex: 0x3D7BFF)
    static let battery = Color(hex: 0x34E5C0)
    static let temperature = Color(hex: 0xFFC247)
    static let night = Color(hex: 0x0B1026)

    /// Malla del fondo. Es fija (sin animar): una animación pondría la GPU a trabajar todo el
    /// tiempo y la app terminaría midiendo su propio consumo.
    static let meshLight: [Color] = [
        Color(hex: 0xC8F5E4), Color(hex: 0xD6E6FF), Color(hex: 0xE4DCFF),
        Color(hex: 0xB9F0DC), Color(hex: 0xF4F7FF), Color(hex: 0xCFDDFF),
        Color(hex: 0xD3EEFF), Color(hex: 0xE2D8FF), Color(hex: 0xC2F2E2),
    ]
    static let meshDark: [Color] = [
        Color(hex: 0x0E3B2E), Color(hex: 0x10204F), Color(hex: 0x2A1650),
        Color(hex: 0x0B2A26), night, Color(hex: 0x14306A),
        Color(hex: 0x1A1046), Color(hex: 0x0F2347), Color(hex: 0x0D3328),
    ]
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

extension Font {
    /// Números de las métricas: SF Pro Rounded con cifras de ancho fijo (no bailan al cambiar).
    static func metric(_ style: Font.TextStyle, weight: Font.Weight = .bold) -> Font {
        .system(style, design: .rounded, weight: weight).monospacedDigit()
    }
}
