//
//  HolidayCountry.swift
//  LeeoHolidays
//

import Foundation

/// 공휴일을 아는 나라.
public enum HolidayCountry: String, CaseIterable, Sendable, Codable {
    case korea = "korea"
    case japan = "japan"
    case china = "china"
    case usa = "usa"
    case germany = "germany"   // Brückentag 문화 — Goldweek 핵심 타깃 시장
    case france = "france"     // Faire le pont 문화 — Goldweek 핵심 타깃 시장
    case uk = "uk"
    case canada = "canada"
    case australia = "australia"
    case spain = "spain"       // Puente 문화
    case italy = "italy"       // Ponte 문화
    case brazil = "brazil"     // Enforcado(징검다리) 문화
    case taiwan = "taiwan"
    case hongKong = "hongkong"
    case uae = "uae"                   // 주말 토·일 (2022~)
    case saudiArabia = "saudiarabia"   // 주말 금·토
    case qatar = "qatar"               // 주말 금·토
    case peru = "peru"
    case netherlands = "netherlands"
    case belgium = "belgium"
    case austria = "austria"
    case switzerland = "switzerland"
    case ireland = "ireland"
    case portugal = "portugal"
    case sweden = "sweden"
    case norway = "norway"
    case denmark = "denmark"
    case finland = "finland"
    case poland = "poland"
    case czechia = "czechia"
    case greece = "greece"
    case turkey = "turkey"
    case egypt = "egypt"
    case southAfrica = "southafrica"
    case morocco = "morocco"         // 이슬람 명절은 모로코가 직접 달을 보고 정한다
    case mexico = "mexico"
    case argentina = "argentina"
    case chile = "chile"
    case colombia = "colombia"
    case newZealand = "newzealand"
    case russia = "russia"           // 정부가 해마다 휴일을 옮긴다 (перенос выходных)
    case indonesia = "indonesia"     // 공휴일·공동 휴가를 해마다 SKB 로 정한다
    case singapore = "singapore"     // 이슬람·힌두 명절 날짜를 인력부(MOM)가 해마다 발표한다

    /// ISO 3166-1 지역 코드 — 기기 지역(`Locale.current.region`)과 맞춰 본다
    public var regionCode: String {
        switch self {
        case .korea: return "KR"
        case .japan: return "JP"
        case .china: return "CN"
        case .usa: return "US"
        case .germany: return "DE"
        case .france: return "FR"
        case .uk: return "GB"
        case .canada: return "CA"
        case .australia: return "AU"
        case .spain: return "ES"
        case .italy: return "IT"
        case .brazil: return "BR"
        case .taiwan: return "TW"
        case .hongKong: return "HK"
        case .uae: return "AE"
        case .saudiArabia: return "SA"
        case .qatar: return "QA"
        case .peru: return "PE"
        case .netherlands: return "NL"
        case .belgium: return "BE"
        case .austria: return "AT"
        case .switzerland: return "CH"
        case .ireland: return "IE"
        case .portugal: return "PT"
        case .sweden: return "SE"
        case .norway: return "NO"
        case .denmark: return "DK"
        case .finland: return "FI"
        case .poland: return "PL"
        case .czechia: return "CZ"
        case .greece: return "GR"
        case .turkey: return "TR"
        case .egypt: return "EG"
        case .southAfrica: return "ZA"
        case .morocco: return "MA"
        case .mexico: return "MX"
        case .argentina: return "AR"
        case .chile: return "CL"
        case .colombia: return "CO"
        case .newZealand: return "NZ"
        case .russia: return "RU"
        case .indonesia: return "ID"
        case .singapore: return "SG"
        }
    }

    /// 기기 지역 → 나라. 모르는 곳이면 nil — 남의 나라 공휴일을 보여 주지 않는다.
    public init?(region: Locale.Region?) {
        guard let code = region?.identifier,
              let match = Self.allCases.first(where: { $0.regionCode == code }) else { return nil }
        self = match
    }
}
