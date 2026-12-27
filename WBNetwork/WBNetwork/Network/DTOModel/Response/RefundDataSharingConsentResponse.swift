//
//  RefundDataSharingConsentResponse.swift
//  WBNetwork
//
//  Created by gomin on 12/27/26.
//

import Foundation

/// 환불 심사용 이용 기록 제공에 대한 동의 상태.
///
/// 결제를 마친 사용자에게 동의 시트를 띄울지 서버가 정해 줍니다.
/// 시트에 보여 줄 콜아웃 문구도 서버가 내려 주고, 나머지 문구와 버튼은 앱이 들고 있습니다.
public struct RefundDataSharingConsentResponse: Decodable {

    /// 동의했는지 여부. 아직 고르지 않았으면 `false` 입니다.
    ///
    /// 이 값만으로 시트를 띄울지 정하면 안 됩니다. '동의 안 함' 을 고른 사람도 `false` 라
    /// 아직 안 고른 사람과 구분되지 않습니다. 띄울지 말지는 `needsConsent` 가 정합니다.
    public let agreed: Bool?

    /// 사용자가 마지막으로 답한 콜아웃 버전.
    public let agreedVersion: String?

    /// 지금 동의를 받아야 하는지.
    ///
    /// 아직 고르지 않았거나, 콜아웃 버전이 올라가 다시 물어봐야 할 때 `true` 입니다.
    /// 시트를 띄울지는 **이 값 하나로** 정합니다.
    public let needsConsent: Bool?

    /// 지금 콜아웃의 버전. 답을 보낼 때 이 값을 그대로 돌려줍니다.
    public let version: String?

    /// 콜아웃 안에 초록 체크와 함께 한 줄씩 보여 줄 문구들.
    ///
    /// 개수는 정해져 있지 않습니다. 비어 있으면 콜아웃 상자째로 감춥니다.
    public let calloutMessages: [String]?
}
