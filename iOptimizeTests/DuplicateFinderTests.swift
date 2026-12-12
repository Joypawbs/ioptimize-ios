import Testing
@testable import iOptimize

struct DuplicateFinderTests {
    @Test func agrupaHuellasParecidasDeIgualTamano() {
        let items: [DuplicateFinder.Item] = [
            .init(id: "a", hash: 0b1111_0000, width: 100, height: 100),
            .init(id: "b", hash: 0b1111_0001, width: 100, height: 100), // 1 bit distinto
            .init(id: "c", hash: 0b1111_0000, width: 200, height: 100), // otro tamaño
            .init(id: "d", hash: 0b0000_1111, width: 100, height: 100), // muy distinta
        ]
        #expect(DuplicateFinder.groups(items) == [["a", "b"]])
    }

    @Test func sinParejasNoHayGrupos() {
        #expect(DuplicateFinder.groups([.init(id: "a", hash: 1, width: 1, height: 1)]).isEmpty)
    }
}
