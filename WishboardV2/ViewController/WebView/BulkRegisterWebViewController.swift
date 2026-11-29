//
//  BulkRegisterWebViewController.swift
//  WishboardV2
//

import Foundation
import UIKit
import WebKit
import SnapKit
import Then
import Core
import WBNetwork
import EchoKit

/// '위시리스트 한 번에 등록하기'(CSV) 전용 웹뷰.
///
/// **로그인 토큰을 페이지에 주입합니다.** 다른 웹 페이지를 띄울 일이 생기면 이 화면을 쓰지 말고,
/// 토큰을 주입하지 않는 `WebViewController` 를 쓰세요.
final class BulkRegisterWebViewController: UIViewController, Echoable {

    private static let webViewURL = "https://wishboard-app-web.vercel.app/"
    private static let bridgeName = "wishboard"

    // MARK: - Views

    private let navigationBar = UIView().then {
        $0.backgroundColor = .white
    }

    private let closeButton = UIButton().then {
        $0.setImage(.x, for: .normal)
    }

    private var webView: WKWebView!

    // MARK: - Init

    override func loadView() {
        super.loadView()
        view.backgroundColor = .white
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationController?.isNavigationBarHidden = true

        Task {
            await setupWebView()
            setupUI()
            setupActions()
            loadWebView()
        }
    }

    // MARK: - Setup

    private func setupWebView() async {
        let config = WKWebViewConfiguration()
        let userContentController = WKUserContentController()

        // Bridge 등록
        userContentController.add(self, name: Self.bridgeName)

        // 초기 토큰/디바이스 정보 주입 스크립트 (atDocumentStart)
        if let script = await makeInitialInjectionScript() {
            let userScript = WKUserScript(
                source: script,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: false
            )
            userContentController.addUserScript(userScript)
        }

        config.userContentController = userContentController
        
        // MARK: WebView LOG
        let scripts = config.userContentController.userScripts
        let userScriptsLog = scripts.enumerated().map { index, script in
            """
            [Script \(index)]
            injectionTime: \(script.injectionTime)
            mainFrameOnly: \(script.isForMainFrameOnly)
            source:
            \(script.source)
            """
        }.joined(separator: "\n\n")

        print("""
        ===== 🌐 WebView UserScripts (\(scripts.count)) =====

        \(userScriptsLog)

        ================================================
        """)

        webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self

        // User-Agent 커스텀 (기존 UA + Wishboard 환경 마커)
        webView.evaluateJavaScript("navigator.userAgent") { [weak self] result, _ in
            guard let self, let existingUA = result as? String else { return }
            #if DEBUG
            let marker = "wishboard-ios/dev"
            #else
            let marker = "wishboard-ios/prod"
            #endif
            self.webView.customUserAgent = "\(existingUA) \(marker)"
            
            print("""

                ===== 🌐 WebView User-Agent =====
                
                \(existingUA) \(marker)
                
                ===========================================

                """)
        }
    }

    private func setupUI() {
        view.backgroundColor = .white
        
        view.addSubview(navigationBar)
        view.addSubview(webView)

        navigationBar.addSubview(closeButton)

        navigationBar.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide)
            make.leading.trailing.equalToSuperview()
            make.height.equalTo(42)
        }

        closeButton.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(13)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(24)
        }

        webView.snp.makeConstraints { make in
            make.top.equalTo(navigationBar.snp.bottom)
            make.leading.trailing.equalToSuperview()
            make.bottom.equalTo(self.view.safeAreaLayoutGuide)
        }
    }

    private func setupActions() {
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
    }

    private func loadWebView() {
        guard let url = URL(string: Self.webViewURL) else { return }
        webView.load(URLRequest(url: url))
    }

    @objc private func closeTapped() {
        dismiss(animated: true)
    }

    // MARK: - Token Injection

    private func makeInitialInjectionScript() async -> String? {
        guard let deviceInfo = UserManager.deviceInfo else { return nil }

        do {
            let tokenResponse = try await AuthManager.shared.requestWebViewToken()
            let token = tokenResponse.token ?? ""
            return """
            window.__WISHBOARD_TOKEN__ = '\(token)';
            window.__WISHBOARD_DEVICE_INFO__ = '\(deviceInfo)';
            """
        } catch {
            return """
            window.__WISHBOARD_TOKEN__ = '';
            window.__WISHBOARD_DEVICE_INFO__ = '\(deviceInfo)';
            """
        }
    }

    // MARK: - Bridge Response

    private func resolveWebBridge(requestId: Int, token: String, deviceInfo: String) {
        let js = """
        window.__WISHBOARD_BRIDGE__.resolve(\(requestId), {
            token: "\(token)",
            deviceInfo: "\(deviceInfo)"
        });
        """
        
        print("""

            ===== 🌐 iOS → Web Bridge =====

            requestId: \(requestId)

            token: \(token.isEmpty ? "EMPTY" : "EXISTS")

            deviceInfo: \(deviceInfo)

            JS:

            \(js.replacingOccurrences(of: token, with: "[REDACTED]"))

            ==========================================

            """)
        
        DispatchQueue.main.async { [weak self] in
            self?.webView.evaluateJavaScript(js, completionHandler: nil)
        }
    }

    private func resolveWebBridgeWithError(requestId: Int, error: String) {
        let js = """
        window.__WISHBOARD_BRIDGE__.resolve(\(requestId), {
            error: "\(error)"
        });
        """
        
        print("""

            ===== 🌐 iOS → Web Bridge =====

            requestId: \(requestId)

            error: \(error)

            JS:

            \(js)

            ==========================================

            """)
        
        DispatchQueue.main.async { [weak self] in
            self?.webView.evaluateJavaScript(js, completionHandler: nil)
        }
    }
}

// MARK: - WKScriptMessageHandler

extension BulkRegisterWebViewController: WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        
        print("""
        ======= 🌐 WebView → iOS Bridge =====
        name: \(message.name)
        body:
        \(message.body)
        =========================================
        """)
        
        guard message.name == Self.bridgeName,
              let body = message.body as? [String: Any],
              let type = body["type"] as? String else { return }

        guard type == "REQUEST_WEBVIEW_TOKEN" else { return }

        let requestId = body["requestId"] as? Int ?? 0
        let reason = body["reason"] as? String ?? ""

        Task {
            do {
                let tokenResponse = try await AuthManager.shared.requestWebViewToken()
                guard let token = tokenResponse.token,
                      let deviceInfo = UserManager.deviceInfo else {
                    resolveWebBridgeWithError(requestId: requestId, error: "REAUTH_REQUIRED")
                    return
                }
                resolveWebBridge(requestId: requestId, token: token, deviceInfo: deviceInfo)
            } catch {
                resolveWebBridgeWithError(requestId: requestId, error: "REAUTH_REQUIRED")
            }
        }
    }
}

// MARK: - WKNavigationDelegate

extension BulkRegisterWebViewController: WKNavigationDelegate { }
