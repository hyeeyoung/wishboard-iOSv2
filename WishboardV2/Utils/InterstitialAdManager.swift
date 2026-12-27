//
//  InterstitialAdManager.swift
//  WishboardV2
//
//  Created by gomin on 12/24/26.
//

import Foundation
import UIKit
import GoogleMobileAds
import Core

/// 전면광고를 미리 받아 두고, 필요한 순간에 한 번 띄웁니다.
///
/// 전면광고는 받아 오는 데 1~3초가 걸립니다. 띄울 때 받기 시작하면 사용자는 빈 화면을
/// 기다리게 되므로, 아이템 등록 화면에 들어올 때 미리 받아 두고 저장이 끝나면 준비된
/// 것을 바로 띄웁니다. 준비된 광고가 없으면 기다리지 않고 원래 흐름으로 넘어갑니다.
///
/// 받아 오는 건 구글의 전면광고(Interstitial)가 아니라 **네이티브 광고**입니다.
/// 구글이 그려 주는 화면 대신 우리가 만든 화면(`NativeAdFullScreenViewController`)에
/// 재료를 끼워 전면 크기로 보여 줍니다. '네이티브 전면광고' 라는 별도 형식이 있는 게
/// 아니라, Native Advanced 를 전면으로 배치하는 것입니다.
final class InterstitialAdManager: NSObject {

    static let shared = InterstitialAdManager()

    /// 구글이 공개해 둔 iOS **네이티브** 광고 테스트 단위입니다. 실제 수익과는 무관합니다.
    ///
    /// 전면광고 때 쓰던 값과 다릅니다. 형식이 다르면 단위도 달라야 하고, 섞어 쓰면
    /// 광고가 내려오지 않습니다.
    private static let testAdUnitID = "ca-app-pub-3940256099942544/3986624511"

    /// 운영 광고 단위 ID.
    ///
    /// TODO: AdMob 콘솔에 **네이티브** 광고 단위를 만든 뒤 여기에 채웁니다.
    /// 전에 만들려던 전면광고 단위로는 안 되고, 네이티브로 새로 만들어야 합니다.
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

    /// 광고를 받아 오는 쪽. 받는 동안 사라지면 결과를 못 받으므로 들고 있어야 합니다.
    private var adLoader: AdLoader?
    private var loadedAd: NativeAd?
    private var isLoading = false
    private var onAdFinished: (() -> Void)?

    private override init() {
        super.init()
    }

    /// 구독한 사용자에게는 광고를 띄우지 않습니다.
    private var isSubscribed: Bool { UserManager.isPlusSubscriber }

    /// 광고를 미리 받아 둡니다. 이미 받아 뒀거나 받는 중이면 아무것도 하지 않습니다.
    func preload() {
        guard !isSubscribed,
              let adUnitID = Self.adUnitID,
              loadedAd == nil,
              !isLoading else { return }

        isLoading = true

        // 누르면 열리는 화면의 주인은 여기서 정하지 않습니다. 광고를 띄우는 건 등록 화면이
        // 닫힌 뒤라, 지금 넘겨 봐야 그때는 이미 사라진 화면입니다. 실제 주인은 광고를
        // 띄우기 직전에 `NativeAd.rootViewController` 로 넘겨 줍니다.
        let loader = AdLoader(adUnitID: adUnitID,
                              rootViewController: nil,
                              adTypes: [.native],
                              options: nil)
        loader.delegate = self
        adLoader = loader
        loader.load(Request())
    }

    /// 광고가 준비될 때까지 잠깐 기다립니다.
    ///
    /// 미리 받아 두긴 하지만 받아 오는 데 1~3초가 걸립니다. 등록 화면을 열자마자
    /// 저장하면 아직 안 왔을 수 있고, 그대로 두면 미구독 사용자인데도 광고가 그냥
    /// 지나갑니다. 저장이 끝난 뒤 이 메서드로 잠깐 기다렸다가 띄웁니다.
    ///
    /// 저장 로딩뷰가 떠 있는 동안 부르세요. 기다리는 티가 따로 나지 않습니다.
    ///
    /// 끝까지 안 오면 그냥 돌아옵니다. 광고를 못 받는 날(노출 물량이 없는 경우)까지
    /// 붙잡아 두면 저장이 끝나도 화면이 안 닫힙니다.
    func waitUntilReady(timeout: TimeInterval = 3) async {
        guard !isSubscribed,
              Self.adUnitID != nil,
              loadedAd == nil else { return }

        // 앞서 받다가 실패했을 수도 있습니다. 그때는 여기서 한 번 더 시작합니다.
        if !isLoading { preload() }

        let deadline = Date().addingTimeInterval(timeout)
        while loadedAd == nil, isLoading, Date() < deadline {
            // 프로젝트에 `Task` 모델 타입이 따로 있어 동시성 쪽을 명시합니다.
            try? await _Concurrency.Task.sleep(nanoseconds: 50_000_000)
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

        let adViewController = NativeAdFullScreenViewController(nativeAd: ad) { [weak self] in
            self?.finishAndPreloadNext()
        }
        presenter.present(adViewController, animated: true)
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

extension InterstitialAdManager: NativeAdLoaderDelegate {

    func adLoader(_ adLoader: AdLoader, didReceive nativeAd: NativeAd) {
        isLoading = false
        loadedAd = nativeAd
    }

    func adLoader(_ adLoader: AdLoader, didFailToReceiveAdWithError error: Error) {
        // 못 받으면 이번에는 광고 없이 넘어가고, 다음 기회에 다시 받습니다.
        isLoading = false
        loadedAd = nil
    }
}
