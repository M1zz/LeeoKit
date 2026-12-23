//
//  PublicHolidays.swift
//  LeeoHolidays
//
//  **그날이 쉬는 날인가, 무슨 날인가.** 캘린더 권한도 인터넷도 없이 셈한다. 43개 나라와 그 지역.
//  대체공휴일 · 정해진 선거일은 든다. 임시공휴일은 정해진 뒤 이 표를 고쳐야 든다.
//
//      PublicHolidays.name(on: day)                       // 기기 지역의 나라, 앱 언어로
//      PublicHolidays.all(in: 2027, country: .korea)
//

import Foundation

/// 공휴일 하루.
public struct PublicHoliday: Sendable, Equatable {
    /// 그날 0시.
    public let date: Date
    public let name: String
    /// 대체공휴일.
    public let isSubstitute: Bool
    /// 정부가 정한 공동 휴가 (인도네시아 cuti bersama).
    public internal(set) var isCollective = false

    init(date: Date, name: String, isSubstitute: Bool = false) {
        self.date = date
        self.name = name
        self.isSubstitute = isSubstitute
    }
}

/// 사는 나라와 상관없이 지키는 명절.
public enum HolidayFestival: String, CaseIterable, Sendable {
    case islamic, jewish, hindu, lunar
}

public enum PublicHolidays {
    /// 한 해의 공휴일, 날짜 차례로. `region` 은 ISO 3166-2 (예: "DE-BY") — 없으면 전국 공휴일.
    public static func all(in year: Int, country: HolidayCountry, region: String? = nil,
                           language: HolidayLanguage = .app, calendar: Calendar = .current) -> [PublicHoliday] {
        HolidayLanguage.$current.withValue(language) {
            HolidayTables(calendar: gregorian(calendar)).holidays(for: year, country: country, region: region)
        }
    }

    /// 그날의 공휴일 이름. 기기 지역의 나라를 모르거나, 그해 날짜가 아직 어림이면 nil.
    public static func name(on date: Date, country: HolidayCountry? = HolidayCountry(region: Locale.current.region),
                            language: HolidayLanguage = .app, calendar: Calendar = .current) -> String? {
        let calendar = gregorian(calendar)
        let year = calendar.component(.year, from: date)
        guard let country, isReliable(year, country: country) else { return nil }
        return all(in: year, country: country, language: language, calendar: calendar)
            .first { calendar.isDate($0.date, inSameDayAs: date) }?.name
    }

    /// 그해 날짜를 믿어도 되는가. 정부 발표나 음력 표가 있는 해까지만 true — 그 뒤는 어림이다.
    public static func isReliable(_ year: Int, country: HolidayCountry) -> Bool {
        HolidayTables.isReliable(year, country: country)
    }

    /// 그해 **지역** 공휴일도 믿어도 되는가. 스페인 자치주는 해마다 관보로 정해져, 관보가 나온 해만 true.
    public static func isRegionReliable(_ year: Int, country: HolidayCountry) -> Bool {
        country == .spain ? HolidayTables.spainOfficialRegional[year] != nil : isReliable(year, country: country)
    }

    /// 주말인데 일하는 날 (중국 补班 · 러시아 рабочая суббота).
    public static func makeupWorkdays(in year: Int, country: HolidayCountry) -> [(month: Int, day: Int)] {
        HolidayTables.makeupTable(country)[year] ?? []
    }

    /// 그해의 문화별 명절.
    public static func festivals(_ festivals: Set<HolidayFestival>, in year: Int,
                                 language: HolidayLanguage = .app, calendar: Calendar = .current) -> [PublicHoliday] {
        HolidayLanguage.$current.withValue(language) {
            HolidayTables(calendar: gregorian(calendar)).culturalFestivalHolidays(for: year, festivals)
        }
    }

    /// 셈은 언제나 양력으로. 태국(불기) · 일본(연호) 달력을 쓰는 기기에서도 해가 어긋나지 않게.
    private static func gregorian(_ calendar: Calendar) -> Calendar {
        guard calendar.identifier != .gregorian else { return calendar }
        var result = Calendar(identifier: .gregorian)
        result.locale = calendar.locale
        result.timeZone = calendar.timeZone
        return result
    }
}
