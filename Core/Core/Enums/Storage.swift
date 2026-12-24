//
//  Storage.swift
//  Core
//
//  Created by gomin on 7/27/24.
//

import Foundation

public enum Storage: String {
    case ShareExtension = "group.gomin.Wishboard.Share"
    
    // 위시보드 이용 방법
    case howToUseLink = "https://youngjinc.notion.site/1fb5fba5448941c7bac0dd72b1a51871?pvs=4"
    // 개인정보 처리 방침
    case privacyTermURL = "https://youngjinc.notion.site/5c3da8efa7744e08a94d06fca2eecfc6?pvs=4"
    // 이용약관
    case useTermURL = "https://youngjinc.notion.site/f0e9dae6172b47659a9e01e55db8e2e3?pvs=4"
    // 오픈소스 라이브러리
    case openSourceLibraryURL = "https://youngjinc.notion.site/48d95a3554074db8af829bf5af28c842?pvs=4"

    // 구독 화면에서 쓰는 약관. 마이페이지의 약관과는 다른 문서라 따로 둡니다.
    //
    // TODO: 주소를 공개용으로 바꿔야 합니다.
    // 이슈에 적힌 주소가 노션 앱 주소(app.notion.com/p/...)라, 로그인하지 않은 사용자에게는
    // 문서 대신 로그인 화면이 뜰 수 있습니다. 위의 다른 약관들처럼 youngjinc.notion.site/...
    // 형태의 공개 주소인지 확인하고, 아니면 그 주소로 교체해 주세요.
    case plusUseTermURL = "https://app.notion.com/p/youngjinc/430a68933e3b80b49508fbe4408258ef?source=copy_link"
    case plusPrivacyTermURL = "https://app.notion.com/p/youngjinc/430a68933e3b80d4a141e8aa20eb4aa5?source=copy_link"
}
