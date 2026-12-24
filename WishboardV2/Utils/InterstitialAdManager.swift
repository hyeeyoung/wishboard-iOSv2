//
//  InterstitialAdManager.swift
//  WishboardV2
//
//  Created by gomin on 12/24/26.
//

import Foundation
import UIKit
import GoogleMobileAds

/// 전면광고를 미리 받아 두고, 필요한 순간에 한 번 띄웁니다.
///
/// 전면광고는 받아 오는 데 1~3초가 걸립니다. 띄울 때 받기 시작하면 사용자는 빈 화면을
/// 기다리게 되므로, 아이템 등록 화면에 들어올 때 미리 받아 두고 저장이 끝나면 준비된
/// 것을 바로 띄웁니다. 준비된 광고가 없으면 기다리지 않고 원래 흐름으로 넘어갑니다.
final class InterstitialAdManager: NSObject {

    static let shared = InterstitialAdManager()

    /// 구글이 공개해 둔 iOS 전면광고 테스트 단위입니다. 실제 수익과는 무관합니다.
    private static let testAdUnitID = "ca-app-pub-3940256099942544/4411468910"

    /// 운영 광고 단위 ID.
    ///
    /// TODO: AdMob 콘솔에 전면광고 단위를 만든 뒤 여기에 채웁니다.
    ///
    /// 비어 있는 동안 운영 빌드에서는 광고를 아예 띄우지 않습니다. 단위 ID 를 채우는 걸
    /// 잊은 채로 배포됐을 때, 테스트 광고가 실제 사용자에게 보이는 쪽이 더 나쁘기 때문입니다.
    private static let productionAdUnitID: String? = nil

    private static var adUnitID: String? {
        #if DEBUG
        return testAdUnitID
        #else
        return productionAdUnitID
        #endif
    }

    private var loadedAd: InterstitialAd?
    private var isLoading = false
    private var onAdFinished: (() -> Void)?

    private override init() {
        super.init()
    }

    /// 구독한 사용자에게는 광고를 띄우지 않습니다.
    ///
    /// TODO: 구독 기능(#228) 이 들어오면 실제 구독 상태를 보도록 바꿉니다.
    /// 지금은 구독 자체가 없어 모든 사용자가 광고 대상입니다.
    private var isSubscribed: Bool { false }

    /// 광고를 미리 받아 둡니다. 이미 받아 뒀거나 받는 중이면 아무것도 하지 않습니다.
    func preload() {
        guard !isSubscribed,
              let adUnitID = Self.adUnitID,
              loadedAd == nil,
              !isLoading else { return }

        isLoading = true
        // 프로젝트에 `Task` 모델 타입이 따로 있어 동시성 쪽을 명시합니다.
        _Concurrency.Task { @MainActor in
            defer { self.isLoading = false }
            do {
                let ad = try await InterstitialAd.load(with: adUnitID, request: Request())
                ad.fullScreenContentDelegate = self
                self.loadedAd = ad
            } catch {
                // 못 받으면 이번에는 광고 없이 넘어가고, 다음 기회에 다시 받습니다.
                self.loadedAd = nil
            }
        }
    }

    /// 준비된 광고가 있으면 띄우고, 닫힌 뒤에 `completion` 을 부릅니다.
    ///
    /// 준비된 광고가 없거나 띄우지 못하면 기다리지 않고 바로 `completion` 을 부릅니다.
    /// 광고 때문에 원래 흐름이 멈추는 일은 없어야 합니다.
    func show(completion: @escaping () -> Void) {
        guard !isSubscribed,
              let ad = loadedAd,
              let presenter = Self.topViewController else {
            completion()
            return
        }

        // 같은 광고를 두 번 띄우지 않도록 먼저 비웁니다.
        loadedAd = nil
        onAdFinished = completion
        ad.present(from: presenter)
    }

    /// 지금 화면에 떠 있는 컨트롤러.
    ///
    /// 광고는 등록 화면이 닫힌 뒤에 띄우기 때문에, 띄우는 시점에는 등록 화면이 이미
    /// 화면에서 빠져 있습니다. 그래서 그때그때 최상단을 다시 찾습니다.
    private static var topViewController: UIViewController? {
        let keyWindow = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }

        var top = keyWindow?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }

    private func finishAndPreloadNext() {
        let completion = onAdFinished
        onAdFinished = nil
        completion?()

        // 다음 등록을 위해 미리 받아 둡니다.
        preload()
    }
}

extension InterstitialAdManager: FullScreenContentDelegate {

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        finishAndPreloadNext()
    }

    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        // 띄우지 못했으면 광고 없이 원래 흐름을 이어 갑니다.
        finishAndPreloadNext()
    }
}
