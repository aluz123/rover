// Rover — Copyright (c) 2026 Alex Towfigh. MIT License.
// Self-update. Once a day Rover reads getrover.dev/update.json:
//   {"version": "1.1.3", "url": "https://github.com/…/Rover-1.1.3.zip", "sha256": "…", "sig": "…", "notes": "…"}
// `sig` is an Ed25519 signature over "rover-update|<version>|<sha256>" made with the release key, so a hijacked
// download or a tampered update.json is refused. Installing swaps the app in place and relaunches it.
import AppKit
import CryptoKit
import UserNotifications

final class Updater {
    static let shared = Updater()
    /// Public half of the release signing key (the private half never ships).
    static let publicKey = "thT7EyZT53Jb+n9QvR9CWb/zgI3zg0MCPkDK13ImJJg="
    static var feed: URL { URL(string: ProcessInfo.processInfo.environment["ROVER_UPDATE_FEED"] ?? "https://getrover.dev/update.json")! }

    struct Release: Equatable { let version: String, url: URL, sha256: String, notes: String }
    private(set) var available: Release?
    private(set) var installing = false
    private var timer: Timer?

    static var current: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }

    func start() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { self.check() }
        timer = Timer.scheduledTimer(withTimeInterval: 24 * 3600, repeats: true) { _ in self.check() }
    }

    /// "1.10.0" > "1.9.2"
    static func newer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) { let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0; if p != q { return p > q } }
        return false
    }

    static func verified(_ j: [String: Any]) -> Release? {
        guard let v = j["version"] as? String, let u = (j["url"] as? String).flatMap(URL.init(string:)), u.scheme == "https",
              let sha = j["sha256"] as? String, sha.count == 64, let sigS = j["sig"] as? String,
              let sig = Data(base64Encoded: sigS.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/").padding(toLength: (sigS.count + 3) / 4 * 4, withPad: "=", startingAt: 0)),
              let pk = Data(base64Encoded: publicKey).flatMap({ try? Curve25519.Signing.PublicKey(rawRepresentation: $0) }),
              pk.isValidSignature(sig, for: Data("rover-update|\(v)|\(sha)".utf8)) else { return nil }
        return Release(version: v, url: u, sha256: sha.lowercased(), notes: j["notes"] as? String ?? "")
    }

    func check(done: ((Release?) -> Void)? = nil) {
        var r = URLRequest(url: Self.feed, timeoutInterval: 20); r.cachePolicy = .reloadIgnoringLocalCacheData
        URLSession.shared.dataTask(with: r) { d, _, _ in
            let rel = d.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }.flatMap(Self.verified)
            DispatchQueue.main.async {
                let newer = rel.flatMap { Self.newer($0.version, than: Self.current) ? $0 : nil }
                if let n = newer, n != self.available {
                    self.available = n
                    if UserDefaults.standard.string(forKey: "updateNotified") != n.version {
                        UserDefaults.standard.set(n.version, forKey: "updateNotified")
                        Self.notify("Rover \(n.version) is ready", n.notes.isEmpty ? "Choose “Update to Rover \(n.version)” in Rover's menu." : n.notes)
                    }
                }
                done?(newer)
            }
        }.resume()
    }

    static func notify(_ title: String, _ body: String) {
        let c = UNUserNotificationCenter.current()
        c.requestAuthorization(options: [.alert]) { ok, _ in
            guard ok else { return }
            let n = UNMutableNotificationContent(); n.title = title; n.body = body
            c.add(UNNotificationRequest(identifier: "rover-update", content: n, trigger: nil))
        }
    }

    enum Failure: Error { case download, checksum, unzip, badApp, notWritable }

    /// Downloads, checks and unpacks the update; returns the new Rover.app, ready to swap in.
    func prepare(_ rel: Release, completion: @escaping (Result<URL, Failure>) -> Void) {
        URLSession.shared.downloadTask(with: rel.url) { tmp, resp, _ in
            func fail(_ f: Failure) { DispatchQueue.main.async { completion(.failure(f)) } }
            guard let tmp = tmp, (resp as? HTTPURLResponse)?.statusCode == 200, let data = try? Data(contentsOf: tmp, options: .mappedIfSafe) else { return fail(.download) }
            guard SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == rel.sha256 else { return fail(.checksum) }
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("rover-update-\(rel.version)-\(UUID().uuidString.prefix(6))")
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let unzip = Process(); unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto"); unzip.arguments = ["-x", "-k", tmp.path, dir.path]
            guard (try? unzip.run()) != nil else { return fail(.unzip) }; unzip.waitUntilExit()
            let app = dir.appendingPathComponent("Rover.app")
            guard unzip.terminationStatus == 0, let b = Bundle(url: app), b.bundleIdentifier == "com.alextowfigh.rover",
                  (b.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) == rel.version else { return fail(.badApp) }
            let cs = Process(); cs.executableURL = URL(fileURLWithPath: "/usr/bin/codesign"); cs.arguments = ["--verify", "--deep", "--strict", app.path]
            guard (try? cs.run()) != nil else { return fail(.badApp) }; cs.waitUntilExit()
            guard cs.terminationStatus == 0 else { return fail(.badApp) }
            DispatchQueue.main.async { completion(.success(app)) }
        }.resume()
    }

    /// Swaps `newApp` in for the app at `target` after this process exits, then opens it. The old copy goes to the Trash.
    static func swapScript(newApp: URL, target: URL, pid: Int32, relaunch: Bool) -> String {
        let q = { (s: String) in "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
        return """
        while kill -0 \(pid) 2>/dev/null; do sleep 0.2; done
        old=$(mktemp -d)/Rover.app
        mv \(q(target.path)) "$old" && mv \(q(newApp.path)) \(q(target.path)) || { [ -e "$old" ] && mv "$old" \(q(target.path)); exit 1; }
        osascript -e 'tell application "Finder" to delete POSIX file "'"$old"'"' >/dev/null 2>&1 || rm -rf "$old"
        \(relaunch ? "open \(q(target.path))" : "true")
        """
    }

    /// The menu item: download, verify, swap and relaunch.
    func install(_ rel: Release) {
        guard !installing else { return }
        let target = Bundle.main.bundleURL
        guard FileManager.default.isWritableFile(atPath: target.deletingLastPathComponent().path) else {
            NSWorkspace.shared.open(URL(string: "https://getrover.dev/#install")!); return
        }
        installing = true
        prepare(rel) { r in
            self.installing = false
            switch r {
            case .success(let app):
                let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/sh")
                p.arguments = ["-c", Self.swapScript(newApp: app, target: target, pid: ProcessInfo.processInfo.processIdentifier, relaunch: true)]
                try? p.run()
                NSApp.terminate(nil)
            case .failure(let f):
                let a = NSAlert(); a.messageText = "Rover couldn't update itself"
                a.informativeText = f == .checksum || f == .badApp ? "The download didn't check out, so nothing was changed. Get the new version from getrover.dev." : "The download didn't finish. Try again, or get the new version from getrover.dev."
                a.addButton(withTitle: "Open getrover.dev"); a.addButton(withTitle: "OK")
                if a.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(URL(string: "https://getrover.dev")!) }
            }
        }
    }
}
