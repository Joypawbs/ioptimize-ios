import SwiftUI

/// Hoja de bienvenida de 2 pantallas. Solo se muestra la primera vez (ver `RootView`).
struct WelcomeView: View {
    var onFinish: () -> Void
    @State private var page = 0

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                measures.tag(0)
                limits.tag(1)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            Button {
                if page == 0 { withAnimation { page = 1 } } else { onFinish() }
            } label: {
                (page == 0 ? Text("Siguiente") : Text("Empezar"))
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .background { AppBackground() }
        .interactiveDismissDisabled()
    }

    private var measures: some View {
        screen(icon: "gauge.with.dots.needle.67percent", title: "Qué mide iOptimize") {
            item("cpu", "CPU", "Uso total y por núcleo, y cuánto usa esta app.")
            item("square.stack.3d.up.fill", "GPU", "El chip, cuadros por segundo y una prueba de rendimiento.")
            item("battery.75percent", "Batería", "Nivel, ritmo de descarga, tiempo restante y temperatura.")
            item("memorychip", "Memoria y espacio", "Memoria en uso y almacenamiento libre.")
            item("power.circle", "Tiempo sin reiniciar", "Cuántos días lleva encendido el iPhone.")
        }
    }

    private var limits: some View {
        screen(icon: "lock.shield", title: "Qué no puede medir iOS") {
            Text("Ninguna app de la App Store puede ver el consumo por app, el % de GPU del sistema, la salud o los ciclos de la batería, ni cerrar apps, liberar su RAM o activar el Modo de bajo consumo.")
            Text("Por eso **Optimizar** revisa los datos y te dice qué está frenando el iPhone y en qué parte de Ajustes se arregla. No hay botones de «acelerar» falsos.")
            Label("Todo se mide y se queda en tu iPhone. Solo sale algo si tú inicias la prueba de internet o activas la copia en iCloud.", systemImage: "hand.raised.fill")
                .font(.subheadline.weight(.semibold))
        }
    }

    private func screen<Content: View>(icon: String, title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Image(systemName: icon)
                    .font(.largeTitle)
                    .imageScale(.large)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Text(title).font(.largeTitle.bold())
                VStack(alignment: .leading, spacing: 14) { content() }
                    .glassCard()
            }
            .padding(24)
            .padding(.bottom, 40)
        }
    }

    private func item(_ icon: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .frame(width: 30)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}
