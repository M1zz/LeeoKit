//
//  HolidayLanguage.swift
//  LeeoHolidays
//

import Foundation

/// 공휴일 이름의 언어. 그 나라 공휴일에 그 언어 이름이 없으면 영어 이름이 나온다.
public enum HolidayLanguage: String, CaseIterable, Sendable {
    case korean = "ko"
    case english = "en"
    case japanese = "ja"
    case chinese = "zh"
    case german = "de"
    case french = "fr"
    case spanish = "es"
    case italian = "it"
    case portuguese = "pt"
    case chineseTraditional = "zh-Hant"
    case dutch = "nl"
    case swedish = "sv"
    case norwegian = "nb"
    case danish = "da"
    case finnish = "fi"
    case polish = "pl"
    case czech = "cs"
    case greek = "el"
    case turkish = "tr"
    case russian = "ru"
    case indonesian = "id"
    case thai = "th"
    case vietnamese = "vi"
    case arabic = "ar"

    /// 지금 셈하는 언어. `PublicHolidays` 가 부를 때마다 정해 준다.
    @TaskLocal static var current: HolidayLanguage = .english

    /// 앱이 지금 쓰는 언어 (번들이 고른 말).
    public static var app: HolidayLanguage { matching(Bundle.main.preferredLocalizations.first ?? "en") }

    /// "zh-Hans-CN" · "pt-BR" 같은 언어 코드 → 언어. 모르면 영어.
    static func matching(_ identifier: String) -> HolidayLanguage {
        let language = Locale.Language(identifier: identifier)
        let code = language.languageCode?.identifier ?? "en"
        if code == "zh" { return language.maximalIdentifier.contains("Hant") ? .chineseTraditional : .chinese }
        return HolidayLanguage(rawValue: code) ?? .english
    }
}
