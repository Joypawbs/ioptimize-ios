import Contacts
import SwiftUI

// Contactos duplicados: se comparan nombre, teléfono y correo, y solo se unen si la persona lo
// confirma en cada grupo. Todo pasa en el iPhone con el framework Contacts.

/// Lo mínimo para comparar, separado de CNContact para poder probarlo.
struct ContactKey: Equatable {
    let id: String
    let name: String
    let phones: [String]
    let emails: [String]
}

enum ContactMatcher {
    /// Nombre sin mayúsculas, tildes ni espacios de más. Vacío no cuenta como coincidencia.
    static func normalizedName(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Solo los dígitos y los últimos 9: así «+1 809 555 1234» y «809-555-1234» coinciden.
    static func normalizedPhone(_ phone: String) -> String {
        String(phone.filter(\.isNumber).suffix(9))
    }

    /// Grupos de contactos que comparten nombre, algún teléfono o algún correo (unión de conjuntos).
    static func groups(_ contacts: [ContactKey]) -> [[String]] {
        var parent = Array(contacts.indices)
        func find(_ i: Int) -> Int {
            var root = i
            while parent[root] != root { root = parent[root] }
            return root
        }
        func union(_ a: Int, _ b: Int) { parent[find(a)] = find(b) }

        var seen: [String: Int] = [:]
        for (i, contact) in contacts.enumerated() {
            var keys: [String] = []
            let name = normalizedName(contact.name)
            if !name.isEmpty { keys.append("n:" + name) }
            keys += contact.phones.map(normalizedPhone).filter { $0.count >= 7 }.map { "t:" + $0 }
            keys += contact.emails.map { "e:" + $0.lowercased().trimmingCharacters(in: .whitespaces) }.filter { $0.count > 2 }
            for key in keys {
                if let other = seen[key] { union(i, other) } else { seen[key] = i }
            }
        }
        let grouped = Dictionary(grouping: contacts.indices, by: find)
        return grouped.values.filter { $0.count > 1 }
            .map { $0.sorted().map { contacts[$0].id } }
            .sorted { $0[0] < $1[0] }
    }
}

@MainActor
@Observable
final class ContactDuplicates {
    enum State: Equatable { case idle, denied, scanning, ready, failed }

    private(set) var state: State = .idle
    private(set) var groups: [[CNContact]] = []
    private let store = CNContactStore()

    nonisolated static var keys: [CNKeyDescriptor] {
        [CNContactFormatter.descriptorForRequiredKeys(for: .fullName)] + ([
        CNContactIdentifierKey, CNContactGivenNameKey, CNContactFamilyNameKey, CNContactMiddleNameKey,
        CNContactOrganizationNameKey, CNContactJobTitleKey, CNContactPhoneNumbersKey, CNContactEmailAddressesKey,
        CNContactPostalAddressesKey, CNContactUrlAddressesKey, CNContactBirthdayKey,
        CNContactImageDataKey, CNContactImageDataAvailableKey,
        ] as [CNKeyDescriptor])
    }

    func scan() async {
        let granted = (try? await store.requestAccess(for: .contacts)) ?? false
        guard granted else { state = .denied; return }
        state = .scanning
        let store = store
        let found: [[CNContact]]? = await Task.detached(priority: .userInitiated) {
            // Solo se comparan contactos de la misma cuenta (iCloud, Gmail…): unir entre cuentas no es fiable
            guard let containers = try? store.containers(matching: nil) else { return nil }
            var result: [[CNContact]] = []
            for container in containers {
                let request = CNContactFetchRequest(keysToFetch: ContactDuplicates.keys)
                request.predicate = CNContact.predicateForContactsInContainer(withIdentifier: container.identifier)
                var contacts: [CNContact] = []
                try? store.enumerateContacts(with: request) { contact, _ in contacts.append(contact) }
                let byID = Dictionary(uniqueKeysWithValues: contacts.map { ($0.identifier, $0) })
                let keys = contacts.map {
                    ContactKey(id: $0.identifier, name: CNContactFormatter.string(from: $0, style: .fullName) ?? "",
                               phones: $0.phoneNumbers.map(\.value.stringValue), emails: $0.emailAddresses.map { String($0.value) })
                }
                result += ContactMatcher.groups(keys).map { $0.compactMap { byID[$0] } }
            }
            return result
        }.value
        guard let found else { state = .failed; return }
        groups = found
        state = .ready
    }

    /// Une el grupo en el primer contacto: suma teléfonos, correos, direcciones y webs sin repetir,
    /// completa lo que falte (empresa, cargo, cumpleaños, foto) y borra los demás.
    func merge(_ group: [CNContact]) -> Bool {
        guard let first = group.first, let keep = first.mutableCopy() as? CNMutableContact else { return false }
        let request = CNSaveRequest()
        for other in group.dropFirst() {
            let phones = Set(keep.phoneNumbers.map { ContactMatcher.normalizedPhone($0.value.stringValue) })
            keep.phoneNumbers += other.phoneNumbers.filter { !phones.contains(ContactMatcher.normalizedPhone($0.value.stringValue)) }
            let emails = Set(keep.emailAddresses.map { String($0.value).lowercased() })
            keep.emailAddresses += other.emailAddresses.filter { !emails.contains(String($0.value).lowercased()) }
            let currentAddresses = keep.postalAddresses.map(\.value)
            let newAddresses = other.postalAddresses.filter { address in !currentAddresses.contains(address.value) }
            keep.postalAddresses += newAddresses
            let urls = Set(keep.urlAddresses.map { String($0.value) })
            keep.urlAddresses += other.urlAddresses.filter { !urls.contains(String($0.value)) }
            if keep.givenName.isEmpty { keep.givenName = other.givenName }
            if keep.familyName.isEmpty { keep.familyName = other.familyName }
            if keep.organizationName.isEmpty { keep.organizationName = other.organizationName }
            if keep.jobTitle.isEmpty { keep.jobTitle = other.jobTitle }
            if keep.birthday == nil { keep.birthday = other.birthday }
            if keep.imageData == nil, other.imageDataAvailable { keep.imageData = other.imageData }
            if let remove = other.mutableCopy() as? CNMutableContact { request.delete(remove) }
        }
        request.update(keep)
        do {
            try store.execute(request)
            groups.removeAll { $0.first?.identifier == first.identifier }
            return true
        } catch {
            return false
        }
    }
}

struct ContactDuplicatesView: View {
    @State private var model = ContactDuplicates()
    @State private var pending: [CNContact]?
    @State private var mergeFailed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Contactos duplicados", systemImage: "person.2.badge.gearshape").font(.headline)
                    Text("Busca contactos de la misma cuenta que comparten nombre, teléfono o correo. Nada se une sin que lo confirmes en cada grupo.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Button {
                        Task { await model.scan() }
                    } label: {
                        Label("Buscar duplicados", systemImage: "magnifyingglass").frame(maxWidth: .infinity).padding(.vertical, 4)
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(model.state == .scanning)
                }
                .glassCard()

                switch model.state {
                case .idle: EmptyView()
                case .scanning: ProgressView().frame(maxWidth: .infinity)
                case .denied:
                    ContentUnavailableView("Sin acceso a Contactos", systemImage: "person.crop.circle.badge.exclamationmark",
                                           description: Text("Actívalo en Ajustes › iOptimize › Contactos para buscar duplicados."))
                case .failed:
                    Text("No se pudieron leer los contactos.").foregroundStyle(.orange)
                case .ready:
                    if model.groups.isEmpty {
                        Text("No se encontraron contactos duplicados.").font(.subheadline).foregroundStyle(.secondary).glassCard()
                    }
                    ForEach(model.groups, id: \.first!.identifier) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(group, id: \.identifier) { contact in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(CNContactFormatter.string(from: contact, style: .fullName) ?? String(localized: "Sin nombre"))
                                        .fontWeight(.semibold)
                                    Text((contact.phoneNumbers.map(\.value.stringValue) + contact.emailAddresses.map { String($0.value) }).joined(separator: " · "))
                                        .font(.footnote).foregroundStyle(.secondary)
                                }
                                .accessibilityElement(children: .combine)
                            }
                            Button {
                                pending = group
                            } label: {
                                Label("Unir \(group.count) en uno", systemImage: "arrow.triangle.merge")
                            }
                            .buttonStyle(.glass)
                        }
                        .glassCard()
                    }
                    if mergeFailed {
                        Text("No se pudo unir: puede que la cuenta de ese contacto no permita cambios.").font(.footnote).foregroundStyle(.orange)
                    }
                }
                Text("La app Contactos de iOS también detecta duplicados (arriba en la lista, «Duplicados encontrados»).")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .background { AppBackground() }
        .navigationTitle("Contactos")
        .confirmationDialog("¿Unir estos contactos?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                            titleVisibility: .visible, presenting: pending) { group in
            Button("Unir \(group.count) contactos", role: .destructive) {
                mergeFailed = !model.merge(group)
                pending = nil
            }
        } message: { _ in
            Text("Se quedará el primero con todos los teléfonos, correos, direcciones y webs; los demás se borran. Las notas de los que se borran no se pueden copiar, porque iOS no deja leerlas.")
        }
    }
}
