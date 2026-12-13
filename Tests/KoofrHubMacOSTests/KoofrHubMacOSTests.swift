import XCTest
@testable import KoofrHubMacOS

final class KoofrHubMacOSTests: XCTestCase {
    func testByteFormatter() {
        XCTAssertEqual(Formatters.bytes(0), "0 B")
        XCTAssertEqual(Formatters.bytes(1024), "1.0 KB")
    }
}
