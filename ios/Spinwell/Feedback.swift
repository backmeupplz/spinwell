import SwiftUI
import UIKit

/// *Send feedback* (SPEC "Feedback"): the mail app with the email filled in. Where nothing opens `mailto:`, the address and
/// details go on the clipboard instead, and a toast says so.
enum Feedback {
    static let support = "support@borodutch.com"

    struct Mail: Equatable { var subject, body, url, text: String }

    /// Only the app and the system, never the server, the user or anything from the library: no account goes in.
    static func mail(platform: String, version: String, build: String, os: String, device: String, language: String) -> Mail {
        let subject = "Spinwell feedback (\(platform) \(version))"
        let details = [("App", "Spinwell \(platform) \(version) (\(build))"), ("System", os), ("Device", device), ("Language", language)]
            .filter { !$0.1.isEmpty }.map { "\($0.0): \($0.1)\n" }.joined()
        let body = "\n\n--\n\(details)"
        let url = "mailto:\(support)?subject=\(encode(subject))&body=\(encode(body.replacingOccurrences(of: "\n", with: "\r\n")))"
        return Mail(subject: subject, body: body, url: url, text: "To: \(support)\nSubject: \(subject)\n\n\(details)")
    }

    /// RFC 3986's unreserved characters stay, everything else is percent-encoded (`.urlQueryAllowed` would keep `&` and `=`).
    private static let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
    private static func encode(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: unreserved) ?? s }

    @MainActor static func send() {
        let info = Bundle.main.infoDictionary
        let d = UIDevice.current
        let m = mail(platform: d.userInterfaceIdiom == .pad ? "iPad" : "iPhone",
                     version: info?["CFBundleShortVersionString"] as? String ?? "", build: info?["CFBundleVersion"] as? String ?? "",
                     os: "\(d.systemName) \(d.systemVersion)", device: model, language: Locale.preferredLanguages.first ?? "")
        guard let url = URL(string: m.url) else { return }
        UIApplication.shared.open(url) { ok in
            guard !ok else { return }
            UIPasteboard.general.string = m.text
            app.flash(String(localized: "No mail app: address and details copied"))
        }
    }

    /// The hardware model (`iPhone17,1`), never the name the person gave the device.
    private static var model: String {
        if let sim = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return sim }
        var u = utsname()
        uname(&u)
        return withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }
}

/// The toolbar's *Feedback* button and the iPad sidebar's foot.
struct FeedbackButton: View {
    var body: some View {
        Button { Feedback.send() } label: { Label("Feedback", systemImage: "bubble.left") }
            .accessibilityIdentifier("feedback")
    }
}

/// A short message at the bottom of the screen that goes away by itself.
struct ToastView: View {
    var body: some View {
        if let t = app.toast {
            Label(t, systemImage: "doc.on.clipboard")
                .font(.subheadline).padding(.horizontal, 16).padding(.vertical, 12)
                .glassEffect(.regular, in: .capsule)
                .padding(.horizontal, 24).padding(.bottom, 100)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: t) {
                    AccessibilityNotification.Announcement(t).post()
                    try? await Task.sleep(for: .seconds(5))
                    withAnimation { if app.toast == t { app.toast = nil } }
                }
                .allowsHitTesting(false).accessibilityIdentifier("toast")
        }
    }
}
