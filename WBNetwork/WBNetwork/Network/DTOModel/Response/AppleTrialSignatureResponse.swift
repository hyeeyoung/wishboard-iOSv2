//
//  AppleTrialSignatureResponse.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 무료 체험을 막는 구매 옵션 서명.
///
/// 무료 체험은 계정당 한 번입니다. 이미 쓴 계정이 Apple 계정만 바꿔 다시 받는 것을
/// 막으려고, 서버가 "이 사람에게는 체험을 주지 마라"를 Apple 키로 서명해 줍니다.
public struct AppleTrialSignatureResponse: Decodable {

    /// 구매 옵션 `introductoryOfferEligibility(compactJWS:)` 에 넣을 값.
    ///
    /// 체험을 쓴 적이 없는 계정이면 **nil** 입니다. 그때는 옵션 없이 구매해서
    /// Apple 이 알아서 판단하게 둡니다.
    ///
    /// 한 번의 구매에만 쓰고 **저장하지 않습니다.** 구매할 때마다 새로 받습니다.
    public let signature: String?
}
