import SwiftData
import XCTest
@testable import LeeoKit

final class LeeoStoreFallbackTests: XCTestCase {
    @Model final class Note {
        var text: String
        init(text: String) { self.text = text }
    }

    /// 못 연 날에도 읽고 쓸 수 있고, 디스크에는 아무것도 남기지 않고, 임시임을 안다.
    func testOpensInMemoryAndSaysSo() throws {
        let container = LeeoStoreFallback.memoryContainer(schema: Schema([Note.self]), after: CocoaError(.fileReadCorruptFile))
        XCTAssertTrue(LeeoStoreFallback.isActive)
        XCTAssertTrue(container.configurations.allSatisfy(\.isStoredInMemoryOnly))
        let context = ModelContext(container)
        context.insert(Note(text: "한 줄"))
        try context.save()
        XCTAssertEqual(try context.fetch(FetchDescriptor<Note>()).map(\.text), ["한 줄"])
    }
}
