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
    // TODO: 약관 주소를 최종 주소로 교체해야 합니다.
    // 지금은 노션 페이지를 그대로 보여 주고 있습니다. 옮길 곳이 정해지면 바꿔 주세요.
    //
    // 노션을 계속 쓴다면 **공개 주소(`notion.site`)여야 합니다.** 노션 앱에서 '링크 복사'
    // 로 따면 앱 주소(`app.notion.com/p/...`)가 나오는데, 그대로 넣으면 로그인하지 않은
    // 사용자에게 문서 대신 '외부 사이트로 이동하기' 안내가 먼저 뜹니다.
    case plusUseTermURL = "https://youngjinc.notion.site/430a68933e3b80b49508fbe4408258ef"
    case plusPrivacyTermURL = "https://youngjinc.notion.site/430a68933e3b80d4a141e8aa20eb4aa5"
}
