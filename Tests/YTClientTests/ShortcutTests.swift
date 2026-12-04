import XCTest
@testable import YTClient

final class ShortcutTests: XCTestCase {
    func testNumberShortcutsOpenTheMatchingScreens() {
        XCTAssertEqual(NavigationShortcut(rawValue: 1)?.route, .desk)
        XCTAssertEqual(NavigationShortcut(rawValue: 2)?.route, .review)
        XCTAssertEqual(NavigationShortcut(rawValue: 3)?.route, .history)
    }

    func testOnlyThreeNavigationShortcutsExist() {
        XCTAssertNil(NavigationShortcut(rawValue: 0))
        XCTAssertNil(NavigationShortcut(rawValue: 4))
        XCTAssertEqual(NavigationShortcut.allCases.count, 3)
    }

    func testEachShortcutHasADistinctRoute() {
        let routes = NavigationShortcut.allCases.map(\.route)
        XCTAssertEqual(Set(routes).count, routes.count)
    }
}
