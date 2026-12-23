import SwiftUI
import WebKit
import StoreKit

@main
struct LittleBirdyApp: App {
    var body: some Scene { WindowGroup { GameView().ignoresSafeArea() } }
}

struct GameView: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController.add(context.coordinator, name: "storeKit")
        let web = WKWebView(frame: .zero, configuration: config)
        web.scrollView.isScrollEnabled = false
        web.scrollView.bounces = false
        if let url = Bundle.main.url(forResource: "game", withExtension: "html") {
            web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
        context.coordinator.web = web
        return web
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, WKScriptMessageHandler {
        weak var web: WKWebView?
        func userContentController(_ c: WKUserContentController, didReceive msg: WKScriptMessage) {
            guard let body = msg.body as? [String: Any],
                  let action = body["action"] as? String else { return }
            if action == "purchase", let id = body["productId"] as? String {
                Task { await purchase(id) }
            } else if action == "restore" {
                Task { try? await AppStore.sync() }
            }
        }
        func purchase(_ id: String) async {
            do {
                let products = try await Product.products(for: [id])
                guard let product = products.first else { callback(id, false); return }
                let result = try await product.purchase()
                switch result {
                case .success(let verification):
                    if case .verified(let txn) = verification { await txn.finish(); callback(id, true) }
                    else { callback(id, false) }
                default: callback(id, false)
                }
            } catch { callback(id, false) }
        }
        func callback(_ id: String, _ ok: Bool) {
            DispatchQueue.main.async {
                self.web?.evaluateJavaScript("window.onStoreKitResult && window.onStoreKitResult('\(id)', \(ok))")
            }
        }
    }
}
