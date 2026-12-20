//
//  WebViewController.swift
//  WishboardV2
//
//  Created by gomin on 8/24/24.
//

import Foundation
import UIKit
import SnapKit
import Then
import WebKit
import Core

// MARK: 링크 이동 후 보이는 페이지
final class WebViewController: UIViewController, WKUIDelegate {
    // MARK: - Views
    let backView = UIView().then{
        $0.backgroundColor = .white
    }
    let navigationBar = UIView().then{
        $0.backgroundColor = .white
    }
    let operatorLine = UIView().then{
        $0.backgroundColor = .gray_100
    }
    let titleLabel = UILabel().then{
        $0.setTypoStyleWithSingleLine(typoStyle: .SuitH3)
        $0.textAlignment = .center
        $0.lineBreakMode = .byTruncatingTail
    }
    let backButton = UIButton().then{
        $0.setImage(Image.goBack, for: .normal)
    }
    
    // Properties
    var webView: WKWebView!
    var webURL: String!

    /// 호출한 쪽이 정해 준 제목. 없으면 웹페이지 제목을 씁니다.
    private var fixedTitle: String?
    private var titleObservation: NSKeyValueObservation?
    
    // MARK: - Life Cycles
    override func loadView() {
        let webConfiguration = WKWebViewConfiguration()
        webView = WKWebView(frame: .zero, configuration: webConfiguration)
        webView.uiDelegate = self
        view = backView
    }
    override func viewDidLoad() {
        super.viewDidLoad()
        self.navigationController?.isNavigationBarHidden = true
        self.tabBarController?.tabBar.isHidden = true
        
        guard let url = self.webURL else {return}
        let myURL = URL(string: url)
        let myRequest = URLRequest(url: myURL!)
        webView.load(myRequest)
        
        setUpView()
        observePageTitle()
        backButton.addTarget(self, action: #selector(goBackButtonDidTap), for: .touchUpInside)
    }

    deinit {
        titleObservation?.invalidate()
    }
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        self.navigationController?.isNavigationBarHidden = true
    }
    // MARK: - Actions
    @objc func goBackButtonDidTap() {
        self.navigationController?.popViewController(animated: true)
    }
    
    // MARK: - Functions
    func setUpView() {
        self.backView.addSubview(navigationBar)
        self.backView.addSubview(operatorLine)
        self.backView.addSubview(webView)
        
        navigationBar.addSubview(titleLabel)
        navigationBar.addSubview(backButton)
        
        navigationBar.snp.makeConstraints { make in
            make.height.equalTo(51)
            make.leading.trailing.equalToSuperview()
            make.top.equalTo(self.view.safeAreaLayoutGuide)
        }
        operatorLine.snp.makeConstraints { make in
            make.height.equalTo(0.5)
            make.leading.trailing.equalToSuperview()
            make.top.equalTo(navigationBar.snp.bottom)
        }
        titleLabel.snp.makeConstraints { make in
            make.centerY.equalToSuperview()
            make.centerX.equalToSuperview().priority(.high)
            // 뒤로가기 버튼과 겹치지 않도록 양쪽을 막아 둡니다. 길면 말줄임 됩니다.
            make.leading.greaterThanOrEqualTo(backButton.snp.trailing).offset(8)
            make.trailing.lessThanOrEqualToSuperview().offset(-16)
        }
        backButton.snp.makeConstraints { make in
            make.centerY.equalToSuperview()
            make.width.equalTo(18)
            make.height.equalTo(14)
            make.leading.equalToSuperview().offset(16)
        }
        webView.snp.makeConstraints { make in
            make.leading.trailing.bottom.equalToSuperview()
            make.top.equalTo(operatorLine.snp.bottom)
        }
    }
    
    /// 화면 제목을 직접 정합니다. 정하지 않으면 웹페이지 제목이 들어갑니다.
    func setUpTitle(_ titleStr: String) {
        self.fixedTitle = titleStr
        self.titleLabel.text = titleStr
    }

    /// 제목을 따로 받지 않았으면 웹페이지가 알려 주는 제목을 씁니다. (사파리와 같은 동작)
    private func observePageTitle() {
        guard fixedTitle == nil else { return }
        titleObservation = webView.observe(\.title, options: [.initial, .new]) { [weak self] webView, _ in
            guard let self = self, self.fixedTitle == nil else { return }
            let pageTitle = webView.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            self.titleLabel.text = pageTitle
        }
    }
    
}
