import XCTest

// Nur für die Prüfung auf GitHub: App starten, tippen, Bilder machen. Dazu der Weg über das Profil in Safari
final class UITests: XCTestCase {
    let dir = ProcessInfo.processInfo.environment["SHOTS"] ?? "/tmp/shots"
    override func setUp() { continueAfterFailure = true; try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true) }
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(n).png")) }
    func tree(_ a: XCUIApplication, _ n: String) { try? a.debugDescription.write(toFile: "\(dir)/\(n).txt", atomically: true, encoding: .utf8) }
    func tap(_ a: XCUIApplication, _ names: [String], _ t: TimeInterval = 6) -> Bool {
        let end = Date().addingTimeInterval(t)
        repeat {
            for n in names {
                for q in [a.buttons, a.links, a.staticTexts, a.cells, a.switches, a.icons] {
                    let e = q.matching(NSPredicate(format: "label ==[c] %@ OR label BEGINSWITH[c] %@", n, n)).firstMatch
                    if e.exists && e.isHittable { e.tap(); return true }
                }
            }
            usleep(300_000)
        } while Date() < end
        return false
    }

    func test1App() {
        let a = XCUIApplication(bundleIdentifier: "io.github.frontlessbeta.frontless")
        a.launch(); sleep(1); shot("app0"); sleep(14); shot("app1"); tree(a, "app1")
        _ = tap(a, ["Ride"]); sleep(6); shot("app2")
        a.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.72)).press(forDuration: 4); shot("app3")
        // Neu starten: Der Spielstand muss noch da sein
        a.terminate(); sleep(1); a.launch(); sleep(12); shot("app4"); tree(a, "app4")
    }
}

extension UITests {
    // Direkt-Download wie auf der Website: Profil laden, in den Einstellungen installieren, vom Home-Bildschirm starten
    func test2Profile() {
        let url = ProcessInfo.processInfo.environment["PROFILE"] ?? "http://localhost:8123/ios/FRONTLESS.mobileconfig"
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari"), board = XCUIApplication(bundleIdentifier: "com.apple.springboard"), set = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        XCUIDevice.shared.orientation = .portrait
        safari.launch(); sleep(5); shot("p0")
        XCUIDevice.shared.system.open(URL(string: url)!); sleep(7); shot("p1"); tree(safari, "p1")
        _ = tap(safari, ["Allow"]) || tap(board, ["Allow"], 2); sleep(4); shot("p2"); tree(safari, "p2")
        _ = tap(safari, ["Close"], 3) || tap(board, ["Close"], 2); sleep(1)
        set.launch(); sleep(4); shot("p3"); tree(set, "p3")
        _ = tap(set, ["Profile Downloaded"]); sleep(3); shot("p4"); tree(set, "p4")
        _ = tap(set, ["Install"]); sleep(2); shot("p5"); tree(set, "p5")
        _ = tap(set, ["Install"]); sleep(2); shot("p6"); tree(set, "p6")
        _ = tap(set, ["Install"], 3) || tap(board, ["Install"], 2); sleep(3); shot("p7")
        _ = tap(set, ["Done"], 4); XCUIDevice.shared.press(.home); sleep(2); shot("p8"); tree(board, "p8")
        if !board.icons["FRONTLESS"].isHittable { board.swipeLeft(); sleep(1) }
        _ = tap(board, ["FRONTLESS"]); sleep(12); shot("p9"); tree(board, "p9")
        XCUIDevice.shared.orientation = .landscapeLeft; sleep(3); shot("p10")
    }
}
