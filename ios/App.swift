// FRONTLESS fürs iPhone: Das komplette Spiel steckt in der App und läuft ohne Internet.
// Beim Start schaut die App auf der Website nach einer neueren Version, lädt sie im Hintergrund und startet sie ab dann selbst.
import CryptoKit
import UIKit
import WebKit

private let site = URL(string: "https://frontless-beta.github.io/")!
private let dark = UIColor(red: 0x1c / 255, green: 0x21 / 255, blue: 0x27 / 255, alpha: 1)
private let yellow = UIColor(red: 0xf0 / 255, green: 0xb5 / 255, blue: 0x1f / 255, alpha: 1)

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ app: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool { true }
    func application(_ app: UIApplication, configurationForConnecting s: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let c = UISceneConfiguration(name: "Main", sessionRole: s.role)
        c.delegateClass = SceneDelegate.self
        return c
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private let game = GameController()
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let s = scene as? UIWindowScene else { return }
        let w = UIWindow(windowScene: s)
        w.backgroundColor = dark
        w.rootViewController = game
        w.makeKeyAndVisible()
        window = w
    }
    func sceneDidBecomeActive(_ scene: UIScene) {
        UIApplication.shared.isIdleTimerDisabled = true
        game.check()
    }
    func sceneWillResignActive(_ scene: UIScene) { UIApplication.shared.isIdleTimerDisabled = false }
}

// MARK: - Welche Version läuft

struct Version: Comparable, CustomStringConvertible {
    let n: [Int], description: String
    init?(_ s: String) {
        let p = s.split(separator: ".").map { Int($0) }
        guard (2...4).contains(p.count), !p.contains(where: { $0 == nil }) else { return nil }
        n = p.compactMap { $0 }
        description = s
    }
    static func < (a: Version, b: Version) -> Bool { a.n.lexicographicallyPrecedes(b.n) }
    static func == (a: Version, b: Version) -> Bool { a.n == b.n }
}

enum Library {
    // In der App eingebaut. Diese Version ist immer da, auch ohne Internet
    static let built = Version(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0") ?? Version("1.0")!
    static let dir: URL = {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("game", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        var v = URLResourceValues(); v.isExcludedFromBackup = true
        var u = d; try? u.setResourceValues(v)
        return d
    }()
    private static let mem = UserDefaults.standard
    static func file(_ v: Version) -> URL { dir.appendingPathComponent("\(v).html") }
    static func loaded() -> [Version] {
        ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".html") }.compactMap { Version(String($0.dropLast(5))) }
    }
    /// Neueste spielbare Version. Ist eine geladene zweimal nicht gestartet, gilt wieder die eingebaute
    static func newest() -> Version {
        var best = built
        for v in loaded() {
            if v <= built || bad(v) { try? FileManager.default.removeItem(at: file(v)); continue }
            best = max(best, v)
        }
        return best
    }
    static func data(_ v: Version) -> Data? {
        if v == built { return Bundle.main.url(forResource: "game", withExtension: "html").flatMap { try? Data(contentsOf: $0, options: .mappedIfSafe) } }
        return try? Data(contentsOf: file(v), options: .mappedIfSafe)
    }
    static func starts(_ v: Version) { if v != built { mem.set(mem.integer(forKey: "try.\(v)") + 1, forKey: "try.\(v)") } }
    static func works(_ v: Version) {
        mem.removeObject(forKey: "try.\(v)")
        for o in loaded() where o < v { try? FileManager.default.removeItem(at: file(o)) }
    }
    static func bad(_ v: Version) -> Bool { mem.integer(forKey: "try.\(v)") >= 2 }
}

// MARK: - Neue Version von der Website

enum Updater {
    struct Broken: Error {}
    private struct Entry: Decodable { let v: String; let file: String? }

    static func get(_ path: String) async throws -> Data {
        guard let u = URL(string: path, relativeTo: site) else { throw Broken() }
        var q = URLRequest(url: u, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 40)
        q.setValue("FRONTLESS-iOS/\(Library.built)", forHTTPHeaderField: "User-Agent")
        let (d, r) = try await URLSession.shared.data(for: q)
        guard (r as? HTTPURLResponse)?.statusCode == 200 else { throw Broken() }
        return d
    }

    static func find(_ s: String, _ pattern: String) -> String? {
        guard let r = try? NSRegularExpression(pattern: pattern), let m = r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let k = Range(m.range(at: 1), in: s) else { return nil }
        return String(s[k])
    }

    /// Gibt die neue Version zurück, sobald sie komplett und geprüft auf dem iPhone liegt
    static func run(newerThan now: Version) async throws -> Version? {
        let list = try JSONDecoder().decode([Entry].self, from: await get("versions.json?t=\(Int(Date().timeIntervalSince1970))"))
        guard let e = list.last(where: { $0.file != nil }), let v = Version(e.v), v > now, !Library.bad(v) else { return nil }
        // Der Lader der Website nennt Anzahl, Größe und Prüfsumme der Teile
        let l = String(decoding: try await get("games/v\(v).html"), as: UTF8.self)
        guard let n = find(l, "const N=(\\d+)").flatMap({ Int($0) }), (1...40).contains(n), let size = find(l, "S=(\\d+)").flatMap({ Int($0) }), let sum = find(l, "\\.txt\\?([0-9a-f]{8})'") else { throw Broken() }
        var all = Data(capacity: size)
        for i in 1...n { all.append(try await get("games/v\(v).\(i).txt?\(sum)")) }
        let h = SHA256.hash(data: all).map { String(format: "%02x", $0) }.joined()
        guard all.count == size, h.hasPrefix(sum) else { throw Broken() }
        try all.write(to: Library.file(v), options: .atomic)
        return v
    }
}

// MARK: - Bildschirm

final class GameController: UIViewController, WKNavigationDelegate, WKUIDelegate {
    private var web: WKWebView!
    private var now = Library.newest()
    private var ready: Version?
    private var checked = Date.distantPast
    private var busy = false
    private var bar: UIView?
    private let cover = UIView()
    private var expected = false
    // Die App tut so, als läge das Spiel auf der Website. So klappen Spielstand und „Mit Freunden“
    private let page = site.appendingPathComponent("app/")

    override var prefersStatusBarHidden: Bool { true }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = dark
        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []
        c.applicationNameForUserAgent = "FRONTLESS-iOS/\(Library.built)"
        // Das Spiel erkennt daran, dass es als App läuft, und fragt nicht nach dem Gerät
        c.userContentController.addUserScript(WKUserScript(source: "try{Object.defineProperty(navigator,'standalone',{get:()=>true,configurable:true})}catch(e){}window.FRONTLESS_APP='ios'", injectionTime: .atDocumentStart, forMainFrameOnly: false))
        web = WKWebView(frame: view.bounds, configuration: c)
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        web.isOpaque = false
        web.backgroundColor = dark
        web.scrollView.backgroundColor = dark
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.scrollView.isScrollEnabled = false
        web.scrollView.bounces = false
        web.scrollView.pinchGestureRecognizer?.isEnabled = false
        web.allowsLinkPreview = false
        web.allowsBackForwardNavigationGestures = false
        web.navigationDelegate = self
        web.uiDelegate = self
        #if DEBUG
        if #available(iOS 16.4, *) { web.isInspectable = true }
        #endif
        view.addSubview(web)
        // Startbild mit Symbol, bis das Spiel fertig geladen ist
        let logo = UIImageView(image: UIImage(named: "AppIcon60x60") ?? UIImage(named: "AppIcon76x76"))
        logo.layer.cornerRadius = 20
        logo.layer.cornerCurve = .continuous
        logo.clipsToBounds = true
        logo.translatesAutoresizingMaskIntoConstraints = false
        cover.frame = view.bounds
        cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        cover.backgroundColor = dark
        cover.isUserInteractionEnabled = false
        cover.addSubview(logo)
        view.addSubview(cover)
        NSLayoutConstraint.activate([logo.centerXAnchor.constraint(equalTo: cover.centerXAnchor), logo.centerYAnchor.constraint(equalTo: cover.centerYAnchor), logo.widthAnchor.constraint(equalToConstant: 88), logo.heightAnchor.constraint(equalToConstant: 88)])
        start()
    }

    private func start() {
        now = Library.newest()
        var d = Library.data(now)
        if d == nil { now = Library.built; d = Library.data(now) }
        guard let data = d, let r = HTTPURLResponse(url: page, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "text/html; charset=utf-8"]) else { return }
        Library.starts(now)
        cover.alpha = 1
        expected = true
        web.loadSimulatedRequest(URLRequest(url: page), response: r, responseData: data)
    }

    // Läuft das Spiel wirklich? Erst dann gilt eine geladene Version als gut
    private func probe(_ v: Version, _ left: Int = 120) {
        web.evaluateJavaScript("typeof Game==='object'&&typeof Store==='object'&&!!document.querySelector('canvas')") { [weak self] r, _ in
            guard let self, self.now == v else { return }
            if r as? Bool == true {
                Library.works(v); self.log("ok \(v)")
                // Erst wenn das fertige Bild wirklich da ist, geht das Startbild weg
                self.web.callAsyncJavaScript("await new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(()=>setTimeout(r,80))))", in: nil, in: .page) { [weak self] _ in
                    UIView.animate(withDuration: 0.25) { self?.cover.alpha = 0 }
                }
                return
            }
            if left > 0 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { self.probe(v, left - 1) } } else { self.cover.alpha = 0; self.log("kein Start \(v)") }
        }
    }

    private func log(_ s: String) { NSLog("FRONTLESS %@", s) }

    /// Höchstens alle 10 Minuten nachsehen
    func check() {
        guard !busy, ready == nil, Date().timeIntervalSince(checked) > 600 else { return }
        busy = true; checked = Date()
        Task { @MainActor in
            defer { busy = false }
            do {
                if let v = try await Updater.run(newerThan: Library.newest()) { ready = v; log("neu \(v)"); await offer(v) } else { log("aktuell \(now)") }
            } catch { checked = Date().addingTimeInterval(-540); log("Update später: \(error)") }
        }
    }

    private func offer(_ v: Version) async {
        let de = (try? await web.evaluateJavaScript("(localStorage.getItem('frontless.lang')||localStorage.getItem('skyfender.lang'))==='de'")) as? Bool ?? false
        bar?.removeFromSuperview()
        let t = UILabel()
        t.text = de ? "v\(v) ist da" : "v\(v) is ready"
        t.font = .systemFont(ofSize: 15, weight: .bold); t.textColor = .white
        let go = UIButton(type: .system), no = UIButton(type: .system)
        go.setTitle(de ? "Jetzt starten" : "Start now", for: .normal)
        go.setTitleColor(UIColor(red: 0.08, green: 0.1, blue: 0.11, alpha: 1), for: .normal)
        go.backgroundColor = yellow
        no.setTitle(de ? "Später" : "Later", for: .normal)
        no.setTitleColor(.white, for: .normal)
        no.backgroundColor = UIColor(white: 1, alpha: 0.12)
        for b in [go, no] {
            b.titleLabel?.font = .systemFont(ofSize: 15, weight: .heavy)
            b.layer.cornerRadius = 9
            b.heightAnchor.constraint(equalToConstant: 44).isActive = true
            b.widthAnchor.constraint(equalToConstant: b === go ? 128 : 88).isActive = true
        }
        go.addAction(UIAction { [weak self] _ in self?.hideBar(); self?.ready = nil; self?.restart() }, for: .touchUpInside)
        no.addAction(UIAction { [weak self] _ in self?.hideBar() }, for: .touchUpInside)
        let s = UIStackView(arrangedSubviews: [t, no, go])
        s.spacing = 10; s.alignment = .center
        s.isLayoutMarginsRelativeArrangement = true
        s.layoutMargins = UIEdgeInsets(top: 8, left: 16, bottom: 8, right: 8)
        s.setCustomSpacing(18, after: t)
        s.backgroundColor = UIColor(red: 0.1, green: 0.12, blue: 0.14, alpha: 0.96)
        s.layer.cornerRadius = 14
        s.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(s)
        NSLayoutConstraint.activate([s.centerXAnchor.constraint(equalTo: view.centerXAnchor), s.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8)])
        s.alpha = 0
        UIView.animate(withDuration: 0.25) { s.alpha = 1 }
        bar = s
        // Wer nichts tippt, bekommt die neue Version beim nächsten Start
        DispatchQueue.main.asyncAfter(deadline: .now() + 14) { [weak self, weak s] in if let s, self?.bar === s { self?.hideBar() } }
    }

    private func hideBar() {
        guard let b = bar else { return }
        bar = nil
        UIView.animate(withDuration: 0.2, animations: { b.alpha = 0 }, completion: { _ in b.removeFromSuperview() })
    }

    // Erst speichern lassen, dann die neue Version laden
    private func restart() {
        web.evaluateJavaScript("try{Challenges.flush();Store.save()}catch(e){}") { [weak self] _, _ in self?.start() }
    }

    // MARK: WebKit

    func webView(_ w: WKWebView, didFinish n: WKNavigation!) { expected = false; probe(now) }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { log("neu gestartet"); start() }

    // Links wie Discord oder die Website öffnen sich in Safari, das Spiel bleibt offen
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler done: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let u = a.request.url, a.targetFrame?.isMainFrame != false else { return done(.allow) }
        if u.scheme == "about" { return done(.allow) }
        if u.absoluteString.hasPrefix(page.absoluteString) {
            if expected { expected = false; return done(.allow) }
            if u.fragment != nil, a.navigationType != .reload { return done(.allow) }
            // Das Spiel will neu laden, zum Beispiel nach einem Sprachwechsel. Unter der Adresse liegt nichts, also von hier neu starten
            done(.cancel)
            return start()
        }
        if u.scheme == "https" || u.scheme == "mailto" { UIApplication.shared.open(u) }
        done(.cancel)
    }
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures f: WKWindowFeatures) -> WKWebView? {
        if let u = a.request.url, u.scheme == "https" { UIApplication.shared.open(u) }
        return nil
    }
    func webView(_ w: WKWebView, runJavaScriptAlertPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo, completionHandler done: @escaping () -> Void) {
        let a = UIAlertController(title: nil, message: m, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in done() })
        present(a, animated: true)
    }
    func webView(_ w: WKWebView, runJavaScriptConfirmPanelWithMessage m: String, initiatedByFrame f: WKFrameInfo, completionHandler done: @escaping (Bool) -> Void) {
        let a = UIAlertController(title: nil, message: m, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in done(false) })
        a.addAction(UIAlertAction(title: "OK", style: .default) { _ in done(true) })
        present(a, animated: true)
    }
}
