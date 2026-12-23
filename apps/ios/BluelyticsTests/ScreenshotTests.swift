// Renders the eight views of the Flutter screenshot test and more of the Today hero (another
// rate, price or second currency), in both languages, to PNG files:
//
//   TEST_RUNNER_SNAPSHOT_DIR=$PWD/build/screenshots xcodebuild test ... (see tool/ci.sh)
//
// The views are fed from the fixtures (no network) with the clock at the fixtures' capture time.
// Nothing is compared against stored images, so a font or OS update never fails the suite; without
// SNAPSHOT_DIR the test is skipped.
import BluelyticsCore
import SwiftUI
import UIKit
import XCTest
@testable import Bluelytics

private let fixtureNow = Date(timeIntervalSince1970: 1_795_645_260) // 2026-11-25T22:21:00Z

private func fixture(_ name: String) -> String {
    let bundle = Bundle(for: ScreenshotTests.self)
    let url = bundle.url(forResource: name, withExtension: "json")
        ?? bundle.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")
    guard let url, let text = try? String(contentsOf: url, encoding: .utf8) else {
        fatalError("missing fixture \(name).json")
    }
    return text
}

/// Answers every feed from the fixtures.
/// `missing` feeds answer 404, as `/data/extras.json` does in production today.
private final class FixtureClient: HTTPClient, @unchecked Sendable {
    let missing: Set<Feed>

    init(missing: Set<Feed> = []) { self.missing = missing }

    func get(_ url: URL, headers: [String: String], timeout: TimeInterval) async throws -> (status: Int, body: Data) {
        guard let feed = Feed.allCases.first(where: { $0.url == url.absoluteString }), !missing.contains(feed) else {
            return (404, Data("Not found".utf8))
        }
        return (200, Data(fixture(feed.rawValue).utf8))
    }
}

/// Alerts already on (saved in the preferences below).
@MainActor
private final class FakePush: PushBackend {
    var onMessage: ((AlertMessage) -> Void)?
    var supported: Bool { true }
    func enable() async throws -> Bool { true }
    func disable() async throws {}
    func resume() async throws {}
}

private struct Shot {
    let name: String
    let tab: AppTab
    var mode: ChartMode = .rates
    var range: RangePreset = .y1
    var picker = false
    var scroll: CGFloat = 0
    /// Today's hero: which rate and which price.
    var rate: Rate = .blue
    var side: Side = .sell
    var second = "EUR"
}

private let shots: [Shot] = [
    Shot(name: "1-today", tab: .today),
    Shot(name: "2-today-more", tab: .today, scroll: 620),
    Shot(name: "3-today-end", tab: .today, scroll: 1820),
    Shot(name: "4-history", tab: .history),
    Shot(name: "5-history-gap", tab: .history, mode: .gap, range: .max),
    Shot(name: "6-calculator", tab: .calculator),
    Shot(name: "7-currencies", tab: .calculator, picker: true),
    Shot(name: "8-alerts", tab: .alerts),
    Shot(name: "9-today-oficial-buy", tab: .today, rate: .oficial, side: .buy),
    Shot(name: "10-today-euro-average", tab: .today, rate: .blueSecond, side: .average),
    Shot(name: "11-today-real", tab: .today, rate: .blueSecond, second: "BRL"),
    Shot(name: "12-today-clp", tab: .today, rate: .blueSecond, second: "CLP"),
    Shot(name: "13-today-clp-more", tab: .today, scroll: 620, second: "CLP"),
]

@MainActor
final class ScreenshotTests: XCTestCase {
    func testScreens() async throws {
        let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] ?? ""
        try XCTSkipIf(dir.isEmpty, "set SNAPSHOT_DIR (TEST_RUNNER_SNAPSHOT_DIR for xcodebuild) to write screenshots")
        let out = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        for locale in AppLocale.allCases {
            let model = try await loadedModel(locale)
            for shot in shots {
                let png = try await render(shot, model)
                try png.write(to: out.appendingPathComponent("\(locale.rawValue)-\(shot.name).png"))
            }
        }
    }

    /// The bug seen on a real iPhone: with motion on (the device default, unlike the screenshots)
    /// the moving ticker reported its full tape width, the Today column grew to thousands of points
    /// and everything under the ticker was centred off screen. Here the launch is the real one too:
    /// an empty cache, then a refresh in which the extras feed is missing.
    func testTodayFitsTheScreenWithMotionOnAndExtrasMissing() async throws {
        try XCTSkipIf(UIAccessibility.isReduceMotionEnabled, "the simulator has Reduce Motion on")
        let prefs = MemoryPreferences()
        let store = AppStore(api: BluelyticsAPI(client: FixtureClient(missing: [.extras])), cache: MemoryCacheStore(), clock: { fixtureNow })
        let model = AppModel(
            store: store,
            settings: BluelyticsCore.Settings(prefs: prefs, deviceLocale: .es),
            alerts: AlertsController(backend: FakePush(), prefs: prefs)
        )
        await model.start()
        XCTAssertTrue(store.hasData)
        XCTAssertFalse(store.offline, "a missing extras feed is not being offline")
        XCTAssertTrue(store.extras.isEmpty)
        XCTAssertNotNil(store.snapshot)

        let scene = try await windowScene()
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.windowLevel = .alert + 1
        window.rootViewController = UIHostingController(rootView: AppShell(tab: .today).environmentObject(model).environment(\.motion, true))
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        try await settle(window, seconds: 1)
        let scroll = try XCTUnwrap(largestScrollView(in: window), "Today has no scroll view")
        XCTAssertLessThanOrEqual(scroll.contentSize.width, scroll.bounds.width + 1, "the Today column is wider than the screen")
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height, "Today has content below the ticker")
    }

    /// The moving ticker on its own: as wide as it is offered, whatever the length of its tape.
    func testTheMovingTickerTakesTheWidthItIsGiven() throws {
        try XCTSkipIf(UIAccessibility.isReduceMotionEnabled, "the simulator has Reduce Motion on")
        let items = (1...12).map { TapeItem(label: "Dólar \($0)", value: "$ 1.695", direction: .down, change: "-0,88 %") }
        let view = VStack(alignment: .leading, spacing: 0) {
            TickerTape(items: items, accessibilityName: "Cotizaciones")
            Color.red.frame(height: 20)
        }
        .environment(\.motion, true)
        let size = UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: 390, height: 2000))
        XCTAssertLessThanOrEqual(size.width, 390.5)
        XCTAssertEqual(size.height, 58, accuracy: 0.5)
    }

    private func loadedModel(_ locale: AppLocale) async throws -> AppModel {
        let prefs = MemoryPreferences(["alerts_enabled": true])
        let store = AppStore(api: BluelyticsAPI(client: FixtureClient()), cache: MemoryCacheStore(), clock: { fixtureNow })
        let model = AppModel(
            store: store,
            settings: BluelyticsCore.Settings(prefs: prefs, deviceLocale: locale),
            alerts: AlertsController(backend: FakePush(), prefs: prefs)
        )
        await store.refresh(force: true)
        await model.alerts.initialize()
        model.markRestored()
        XCTAssertTrue(store.hasData, "the fixtures did not load")
        return model
    }

    /// The app's scene. A window outside a scene is never put on screen, so it draws nothing
    /// (the first CI run wrote 16 white images that way).
    private func windowScene() async throws -> UIWindowScene {
        for _ in 0..<50 {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            if let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first { return scene }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTFail("the test host has no window scene")
        throw CancellationError()
    }

    private func render(_ shot: Shot, _ model: AppModel) async throws -> Data {
        model.settings.setSide(shot.side)
        model.settings.setSecond(shot.second)
        let root = AppShell(tab: shot.tab, historyMode: shot.mode, historyRange: shot.range, startOnPicker: shot.picker, todayRate: shot.rate)
            .environmentObject(model)
            .environment(\.motion, false)
        let scene = try await windowScene()
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        window.windowLevel = .alert + 1
        window.overrideUserInterfaceStyle = .dark
        window.rootViewController = UIHostingController(rootView: root)
        window.makeKeyAndVisible()
        defer {
            window.rootViewController?.dismiss(animated: false)
            window.isHidden = true
            window.rootViewController = nil
        }
        // Layout, fonts and (for the picker) the sheet's presentation; sleeping lets the main run
        // loop turn, so SwiftUI commits its frames.
        try await settle(window, seconds: shot.picker ? 1.5 : 0.8)
        if shot.scroll > 0 {
            guard let scroll = largestScrollView(in: window) else {
                XCTFail("\(shot.name): no scroll view to scroll")
                throw CancellationError()
            }
            let top = -scroll.adjustedContentInset.top
            let maxY = max(top, scroll.contentSize.height + scroll.adjustedContentInset.bottom - scroll.bounds.height)
            scroll.setContentOffset(CGPoint(x: 0, y: min(top + shot.scroll, maxY)), animated: false)
            try await settle(window, seconds: 0.4)
        }
        var image = capture(window, hierarchy: true)
        if !looksReal(image) {
            // Once more after another frame, then straight from the layer tree.
            try await settle(window, seconds: 1)
            image = capture(window, hierarchy: true)
            if !looksReal(image) { image = capture(window, hierarchy: false) }
        }
        let (colours, brightness) = measure(image)
        XCTAssertTrue(
            looksReal(image),
            "\(shot.name) looks blank: \(colours) distinct colours, mean brightness \(String(format: "%.2f", brightness))"
        )
        guard let png = image.pngData() else {
            XCTFail("could not encode \(shot.name)")
            throw CancellationError()
        }
        return png
    }

    private func settle(_ window: UIWindow, seconds: Double) async throws {
        let steps = max(1, Int(seconds / 0.1))
        for _ in 0..<steps {
            window.setNeedsLayout()
            window.layoutIfNeeded()
            try await Task.sleep(nanoseconds: 100_000_000)
        }
    }

    private func capture(_ window: UIWindow, hierarchy: Bool) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = window.windowScene?.screen.scale ?? UIScreen.main.scale
        format.opaque = true
        return UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { context in
            if hierarchy {
                _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            } else {
                window.layer.render(in: context.cgContext)
            }
        }
    }

    /// The app is dark and busy: a real screen has many colours and is mostly dark. A blank capture
    /// is one colour (white, or black).
    private func looksReal(_ image: UIImage) -> Bool {
        let (colours, brightness) = measure(image)
        return colours >= 12 && brightness < 0.6
    }

    /// Distinct colours and mean brightness (0–1) of the image shrunk to 36×78.
    private func measure(_ image: UIImage) -> (colours: Int, brightness: Double) {
        guard let cg = image.cgImage else { return (0, 1) }
        let width = 36, height = 78
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn: Bool = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { return false }
            context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return (0, 1) }
        var colours = Set<UInt32>()
        var total = 0.0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = UInt32(pixels[i]), g = UInt32(pixels[i + 1]), b = UInt32(pixels[i + 2])
            colours.insert(r << 16 | g << 8 | b)
            total += Double(r + g + b) / (3 * 255)
        }
        return (colours.count, total / Double(width * height))
    }

    private func largestScrollView(in view: UIView) -> UIScrollView? {
        var best: UIScrollView?
        func visit(_ view: UIView) {
            if let scroll = view as? UIScrollView, !scroll.isHidden, scroll.window != nil,
               scroll.contentSize.height > scroll.bounds.height,
               scroll.contentSize.height > (best?.contentSize.height ?? 0) {
                best = scroll
            }
            view.subviews.forEach(visit)
        }
        visit(view)
        return best
    }
}
