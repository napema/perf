//
//  FotoUITests.swift
//  PrismUITests
//

import XCTest

/// Opens every main page with invented data, and again with an empty Health
/// store, scrolls it and photographs it. The pictures land in `/tmp/perf-foto`
/// on the Mac that runs the simulator, for a person to look at.
final class FotoUITests: XCTestCase {

    private static let folder = URL(fileURLWithPath: "/tmp/perf-foto")

    /// Name, launch arguments, and how many times to scroll.
    private static let pages: [(name: String, arguments: [String], scrolls: Int)] = [
        ("pulse-today", ["-app.tab", "pulse"], 3),
        ("pulse-trends", ["-app.tab", "pulse", "-pulse.section", "trends"], 1),
        ("pulse-explore", ["-app.tab", "pulse", "-pulse.section", "explore"], 1),
        ("score-sleep", ["-app.tab", "pulse", "-pulse.score", "sleep"], 2),
        ("score-recovery", ["-app.tab", "pulse", "-pulse.score", "recovery"], 2),
        ("score-activity", ["-app.tab", "pulse", "-pulse.score", "activity"], 1),
        ("longevity-body", ["-app.tab", "longevity"], 2),
        ("longevity-mind", ["-app.tab", "longevity", "-longevity.section", "mind"], 1),
        ("longevity-environment", ["-app.tab", "longevity", "-longevity.section", "environment"], 1),
        ("track-journal", ["-app.tab", "track"], 1),
        ("track-rituals", ["-app.tab", "track", "-track.section", "rituals"], 1),
        ("ask", ["-app.tab", "ask"], 0),
    ]

    override func setUpWithError() throws {
        continueAfterFailure = true
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
    }

    @MainActor
    func testFotoPiene() throws { try shoot("pieno", ["-health.fixture", "YES"], Self.pages) }

    @MainActor
    func testFotoVuote() throws {
        try shoot("vuoto", ["-health.empty", "YES"], Self.pages.filter { $0.name != "pulse-explore" })
    }

    @MainActor
    func testFotoScure() throws {
        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = .light }
        try shoot("scuro", ["-health.fixture", "YES"], Self.pages.filter { ["pulse-today", "longevity-body", "track-journal"].contains($0.name) })
    }

    @MainActor
    func testFotoPrimoAvvio() throws {
        for (index, step) in ["focus", "about", "connect", "ready"].enumerated() {
            let app = XCUIApplication()
            app.launchArguments = ["-health.empty", "YES", "-onboarding.step", step,
                                   "-AppleLanguages", "(it)", "-AppleLocale", "it_IT"]
            app.launch()
            sleep(3)
            try save("avvio-\(index)-\(step)")
            app.terminate()
        }
    }

    @MainActor
    private func shoot(_ kind: String, _ base: [String], _ pages: [(name: String, arguments: [String], scrolls: Int)]) throws {
        for page in pages {
            let app = XCUIApplication()
            app.launchArguments = base + page.arguments + ["-onboarding.completed", "YES", "-checkin.quiet", "YES",
                                                       "-AppleLanguages", "(it)", "-AppleLocale", "it_IT"]
            app.launch()
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20), "\(page.name) did not open")
            sleep(5)
            try save("\(kind)-\(page.name)-0")
            for step in 0..<page.scrolls {
                app.swipeUp(velocity: .slow)
                sleep(1)
                try save("\(kind)-\(page.name)-\(step + 1)")
            }
            XCTAssertEqual(app.state, .runningForeground, "\(page.name) crashed")
            app.terminate()
        }
    }

    @MainActor
    private func save(_ name: String) throws {
        let picture = XCUIScreen.main.screenshot()
        try picture.pngRepresentation.write(to: Self.folder.appendingPathComponent("\(name).png"))
    }
}
