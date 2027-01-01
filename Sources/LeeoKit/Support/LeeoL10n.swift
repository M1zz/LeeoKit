//
//  LeeoL10n.swift
//  LeeoKit
//
//  LeeoKit 화면 문구를 LeeoKit 번들에서 꺼낸다.
//
//  ⚠️ 예전에는 LeeoFeedbackService.swift 끝에 있었다. 문구를 쓰는 파일 50여 개가 이 함수 하나 때문에
//     피드백 서비스(CloudKit 포함)에 묶여 보였다. 다른 것에 기대지 않는 이 파일에 둔다.
//

import Foundation

/// 패키지 리소스 번들에서 문자열을 찾는다 (LeeoKit 내부 공용).
func L(_ key: String, comment: String) -> String {
    // 앱이 화면 언어를 스스로 바꾸면(`LeeoAppLanguage.displayLocale`) 그 언어로. 아니면 번들이 고른 언어로.
    if let locale = LeeoAppLanguage.displayLocale() {
        return LeeoShareCardText.localized(key, comment: comment, locale: locale)
    }
    return NSLocalizedString(key, bundle: .module, comment: comment)
}
