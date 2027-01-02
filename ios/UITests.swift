import XCTest

// Nur für die Prüfung auf GitHub: App starten, tippen, Bilder machen. Dazu der Weg über das Profil in Safari
final class UITests: XCTestCase {
    let env = ProcessInfo.processInfo.environment
    var dir: String { env["SHOTS"] ?? "/tmp/shots" }
    let app = XCUIApplication(bundleIdentifier: "io.github.frontlessbeta.frontless"), board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    override func setUp() { continueAfterFailure = true; try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true) }
    func say(_ s: String) { let f = "\(dir)/log.txt"; let o = (try? String(contentsOfFile: f, encoding: .utf8)) ?? ""; try? (o + s + "\n").write(toFile: f, atomically: true, encoding: .utf8) }
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(n).png")) }
    func tree(_ a: XCUIApplication, _ n: String) { try? a.debugDescription.write(toFile: "\(dir)/\(n).txt", atomically: true, encoding: .utf8) }
    func find(_ a: XCUIApplication, _ names: [String], _ t: TimeInterval) -> XCUIElement? {
        let end = Date().addingTimeInterval(t), p = NSCompoundPredicate(orPredicateWithSubpredicates: names.map { NSPredicate(format: "label ==[c] %@ OR label BEGINSWITH[c] %@", $0, $0) })
        repeat {
            for q in [a.buttons, a.links, a.cells, a.icons, a.switches, a.radioButtons, a.staticTexts] { let e = q.matching(p).firstMatch; if e.exists { return e } }
            usleep(700_000)
        } while Date() < end
        return nil
    }
    @discardableResult func tap(_ a: XCUIApplication, _ names: [String], _ t: TimeInterval = 20) -> Bool {
        guard let e = find(a, names, t) else { say("FEHLT \(names[0])"); return false }
        say("tippe \(e.label)"); e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); return true
    }

    // Das oberste „Install“ zählt: Über dem Fenster liegt noch eine Rückfrage
    func tapLast(_ a: XCUIApplication, _ n: String) {
        let L = a.buttons.matching(NSPredicate(format: "label == %@", n)).allElementsBoundByIndex; say("\(n): \(L.count)")
        L.last?.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    func test1App() {
        app.launch(); say("Start: \(find(app, ["Ride"], 120) != nil)"); shot("1menu")
        tap(app, ["With friends"]); sleep(4); shot("2freunde"); tree(app, "freunde")
        let f = app.textFields.firstMatch; say("Namensfeld: \(f.waitForExistence(timeout: 8))"); f.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); sleep(6); say("Tastatur: \(app.keyboards.count)"); shot("2tast"); tree(app, "tast"); for k in ["T", "o", "m"] { let q = app.keys[k].exists ? app.keys[k] : app.keys[k.lowercased()]; if q.exists { q.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); usleep(600_000) } }; shot("2name")
        tap(app, ["Create room"], 8); say("Raum offen: \(find(app, ["Leave room"], 25) != nil)"); shot("3raum"); tree(app, "raum")
        app.terminate(); app.launch(); _ = find(app, ["Ride"], 120)
        tap(app, ["Settings"]); sleep(4); shot("4einst"); tree(app, "einst")
        tap(app, ["Deutsch"], 15); say("Deutsch nach Neuladen: \(find(app, ["Losfahren"], 120) != nil)"); shot("5deutsch")
        // Komplett neu starten: Der Spielstand und die Sprache müssen noch da sein
        app.terminate(); app.launch(); say("Deutsch nach Neustart: \(find(app, ["Losfahren"], 120) != nil)")
        tap(app, ["Losfahren"]); sleep(8); shot("6fahrt"); tree(app, "fahrt")
        if let g = find(app, ["Gas"], 10) { g.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 9) }
        shot("7gas")
    }

    func test3Update() {
        app.launch(); say("Start: \(find(app, ["Ride"], 120) != nil)"); shot("1alt")
        say("vorher alt: \(find(app, ["What's new in v1.14.24"], 5) != nil)")
        let b = find(app, ["Start now"], 150); say("Hinweis da: \(b != nil)"); shot("2hinweis"); tree(app, "hinweis")
        b?.tap(); say("nachher neu: \(find(app, ["What's new in v1.14.25", "What's new in v1.14.26", "What's new in v1.15"], 120) != nil)"); shot("3neu")
        app.terminate(); app.launch(); say("nach Neustart neu: \(find(app, ["What's new in v1.14.25", "What's new in v1.14.26", "What's new in v1.15"], 120) != nil)"); shot("4neustart")
    }

    // Direkt-Download wie auf der Website: Profil laden, in den Einstellungen installieren, vom Home-Bildschirm starten
    func test2Profile() {
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari"), set = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        XCUIDevice.shared.orientation = .portrait
        safari.activate(); sleep(8); shot("p0")
        XCUIDevice.shared.system.open(URL(string: env["PROFILE"] ?? "http://localhost:8123/ios/FRONTLESS.mobileconfig")!); sleep(12); shot("p1"); tree(safari, "p1")
        if !tap(safari, ["Allow"], 15) { tap(board, ["Allow"], 5) }
        sleep(6); shot("p2"); tree(safari, "p2"); tree(board, "p2b")
        if !tap(safari, ["Close"], 5) { tap(board, ["Close"], 3) }
        set.activate(); sleep(8); shot("p3"); tree(set, "p3")
        tap(set, ["Profile Downloaded"]); sleep(6); shot("p4"); tree(set, "p4")
        tap(set, ["Install"]); sleep(5); shot("p5"); tree(set, "p5")
        tapLast(set, "Install"); sleep(5); shot("p6"); tree(set, "p6")
        tapLast(set, "Install")
        sleep(5); shot("p7"); tree(set, "p7"); tap(set, ["Done"], 6)
        sleep(2); shot("p7b"); XCUIDevice.shared.press(.home); sleep(4); shot("p8"); tree(board, "p8")
        if find(board, ["FRONTLESS"], 3) == nil { board.swipeLeft(); sleep(2); shot("p8b") }
        tap(board, ["FRONTLESS"]); sleep(40); shot("p9")
        XCUIDevice.shared.orientation = .landscapeLeft; sleep(8); shot("p10")
        let web = XCUIApplication(bundleIdentifier: "com.apple.webapp"); tree(web, "p10")
    }
}
