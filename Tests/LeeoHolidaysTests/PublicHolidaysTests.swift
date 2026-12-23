import XCTest
@testable import LeeoHolidays

final class PublicHolidaysTests: XCTestCase {
    private let seoul: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return c
    }()

    private func day(_ y: Int, _ m: Int, _ d: Int) -> Date { seoul.date(from: DateComponents(year: y, month: m, day: d, hour: 13))! }

    private func list(_ year: Int, _ country: HolidayCountry, _ language: HolidayLanguage = .korean) -> [String] {
        PublicHolidays.all(in: year, country: country, language: language, calendar: seoul).map {
            let c = seoul.dateComponents([.month, .day], from: $0.date)
            return "\(c.month!).\(c.day!) \($0.name)"
        }
    }

    /// 우주항공청 2027년 월력요항과 같은 24일.
    func testKorea2027MatchesTheOfficialAlmanac() {
        XCTAssertEqual(list(2027, .korea), [
            "1.1 신정", "2.6 설날 연휴", "2.7 설날", "2.8 설날 연휴", "2.9 설날 대체공휴일", "3.1 삼일절",
            "5.1 노동절", "5.3 노동절 대체공휴일", "5.5 어린이날", "5.13 부처님오신날", "6.6 현충일",
            "7.17 제헌절", "7.19 제헌절 대체공휴일", "8.15 광복절", "8.16 광복절 대체공휴일",
            "9.14 추석 연휴", "9.15 추석", "9.16 추석 연휴", "10.3 개천절", "10.4 개천절 대체공휴일",
            "10.9 한글날", "10.11 한글날 대체공휴일", "12.25 크리스마스", "12.27 크리스마스 대체공휴일",
        ])
    }

    /// 선거일 (2026 지방선거).
    func testKoreanElectionDay() {
        XCTAssertEqual(PublicHolidays.name(on: day(2026, 6, 3), country: .korea, language: .korean, calendar: seoul), "지방선거일")
    }

    func testNameFollowsCountryAndLanguage() {
        let christmas = day(2026, 12, 25)
        XCTAssertEqual(PublicHolidays.name(on: christmas, country: .korea, language: .english, calendar: seoul), "Christmas")
        XCTAssertEqual(PublicHolidays.name(on: christmas, country: .germany, language: .german, calendar: seoul), "1. Weihnachtstag")
        XCTAssertNil(PublicHolidays.name(on: christmas, country: .japan, calendar: seoul))
        XCTAssertNil(PublicHolidays.name(on: christmas, country: nil, calendar: seoul), "모르는 나라에는 아무것도 말하지 않는다")
        XCTAssertNil(PublicHolidays.name(on: day(2031, 1, 1), country: .korea, calendar: seoul), "어림인 해도 말하지 않는다")
    }

    /// 태국 · 일본 달력을 쓰는 기기에서도 해가 어긋나지 않는다.
    func testOtherCalendarsStillCountInGregorianYears() {
        for identifier in [Calendar.Identifier.buddhist, .japanese] {
            var calendar = Calendar(identifier: identifier)
            calendar.timeZone = seoul.timeZone
            XCTAssertEqual(PublicHolidays.name(on: day(2026, 10, 9), country: .korea, language: .korean, calendar: calendar), "한글날")
        }
    }

    func testRegionAndCountryLookup() {
        XCTAssertEqual(HolidayCountry(region: .southKorea), .korea)
        XCTAssertNil(HolidayCountry(region: Locale.Region("KW")))
        let bavaria = PublicHolidays.all(in: 2026, country: .germany, region: "DE-BY", language: .german, calendar: seoul)
        XCTAssertGreaterThan(bavaria.count, PublicHolidays.all(in: 2026, country: .germany, language: .german, calendar: seoul).count)
    }

    func testLanguageMatching() {
        let expected: [String: HolidayLanguage] = [
            "ko": .korean, "zh-Hans": .chinese, "zh-Hant": .chineseTraditional, "zh-TW": .chineseTraditional,
            "pt-BR": .portuguese, "nb": .norwegian, "xx": .english,
        ]
        for (code, language) in expected { XCTAssertEqual(HolidayLanguage.matching(code), language, code) }
    }

    /// 정부가 해마다 발표하는 나라는 발표 철이 지나면 다음 해 표가 있어야 한다. 없으면 실패해서 알려 준다.
    func testNextYearTablesAreFilledAfterAnnouncementSeason() {
        let now = seoul.dateComponents([.year, .month], from: Date())
        let deadlines: [(HolidayCountry, month: Int)] = [(.singapore, 8), (.indonesia, 11), (.russia, 11), (.spain, 11), (.china, 12)]
        for (country, month) in deadlines where now.month! >= month {
            XCTAssertTrue(PublicHolidays.isRegionReliable(now.year! + 1, country: country), "\(country) \(now.year! + 1)년 표가 없다")
        }
    }

    /// 모든 나라가 올해와 내년 공휴일을 갖고, 이름이 비지 않는다.
    func testEveryCountryHasHolidays() {
        for country in HolidayCountry.allCases { for year in 2026...2027 {
            let days = PublicHolidays.all(in: year, country: country, calendar: seoul)
            XCTAssertGreaterThan(days.count, 4, "\(country) \(year)")
            XCTAssertFalse(days.contains { $0.name.isEmpty }, "\(country) \(year)")
        } }
    }
}
