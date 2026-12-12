import Testing
@testable import iOptimize

struct ContactMatcherTests {
    @Test func normalizaNombreYTelefono() {
        #expect(ContactMatcher.normalizedName("  José   PÉREZ ") == "jose perez")
        #expect(ContactMatcher.normalizedPhone("+1 (809) 555-1234") == ContactMatcher.normalizedPhone("809.555.1234"))
    }

    @Test func uneEnCadenaPorNombreTelefonoYCorreo() {
        let contacts = [
            ContactKey(id: "1", name: "Ana Díaz", phones: ["809 555 1234"], emails: []),
            ContactKey(id: "2", name: "ana diaz", phones: [], emails: ["ana@correo.com"]),
            ContactKey(id: "3", name: "Ani", phones: [], emails: ["ANA@correo.com"]),
            ContactKey(id: "4", name: "Luis", phones: ["809 555 9999"], emails: []),
            ContactKey(id: "5", name: "", phones: [], emails: []),
            ContactKey(id: "6", name: "", phones: [], emails: []), // dos sin nombre no son duplicados
        ]
        #expect(ContactMatcher.groups(contacts) == [["1", "2", "3"]])
    }
}
