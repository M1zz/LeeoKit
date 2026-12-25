//
//  LeeoPriceLadder.swift
//  LeeoKit
//
//  요금제 화면의 사다리 셈 — 월보다 연이 싸고, 연보다 평생이 이득이라는 것을 실제 값으로 보여 준다.
//  값은 모두 App Store 가 준 값이다. 지어낸 정가 · 지어낸 할인율은 없다.
//
//      월    1년이면 ₩39,600
//      연    월 ₩642꼴 · 월 구독 2.3달 치 값      -81%   (₩39,600 을 긋는다)
//      평생  연 구독 2.2년 치 값 · 3년째부터 ₩0    한 번만
//
//  화면(`LeeoPaywallView`)은 여기서 셈한 값만 적는다. 값이 뒤집혀 사다리가 서지 않으면 그 줄의 말이 저절로 빠진다.
//

import Foundation

public struct LeeoPriceLadder: Equatable, Sendable {
    public let monthly: Decimal?
    public let yearly: Decimal?
    public let lifetime: Decimal?

    public init(monthly: Decimal? = nil, yearly: Decimal? = nil, lifetime: Decimal? = nil) {
        self.monthly = monthly.flatMap { $0 > 0 ? $0 : nil }
        self.yearly = yearly.flatMap { $0 > 0 ? $0 : nil }
        self.lifetime = lifetime.flatMap { $0 > 0 ? $0 : nil }
    }

    /// 월 구독으로 열두 달 낼 값. 연 값 옆에 긋는 값이자 월 줄의 "1년이면".
    public var yearOfMonthly: Decimal? { monthly.map { $0 * 12 } }

    /// 연 구독이 한 달에 얼마꼴인지.
    public var yearlyPerMonth: Decimal? { yearly.map { $0 / 12 } }

    /// 연이 월 열두 달보다 몇 % 싼지(내림). 5% 미만이면 nil — 딱지를 세우지 않는다.
    public var yearlySavingPercent: Int? {
        guard let yearly, let full = yearOfMonthly else { return nil }
        guard yearly < full else { return nil }
        // Decimal 로 셈한 뒤 내린다 — Double 로 하면 딱 20% 가 19.99…가 되어 19 로 적힌다.
        var exact = (full - yearly) * 100 / full
        var floored = Decimal()
        NSDecimalRound(&floored, &exact, 0, .down)
        let percent = NSDecimalNumber(decimal: floored).intValue
        return percent >= 5 ? percent : nil
    }

    /// 연 값이 월 구독 몇 달 치인지(소수 한 자리). 연이 싸게 읽힐 때만 — 할인 딱지가 서는 때와 같다.
    public var yearlyAsMonths: Double? {
        guard yearlySavingPercent != nil, let yearly, let monthly else { return nil }
        return Self.oneDecimal(Self.ratio(yearly, monthly))
    }

    /// 평생 값이 연 구독 몇 년 치인지(소수 한 자리). 1년 치보다 많고 5년 치 이하일 때만 이득으로 읽힌다.
    public var lifetimeAsYears: Double? {
        guard let lifetime, let yearly else { return nil }
        let years = Self.oneDecimal(Self.ratio(lifetime, yearly))
        return years > 1 && years <= 5 ? years : nil
    }

    /// 평생을 사면 몇 년째부터 더 내지 않는 셈인지. 2.2년 치면 3년째, 딱 2년 치여도 3년째.
    public var lifetimeFreeFromYear: Int? {
        lifetimeAsYears.map { Int($0.rounded(.down)) + 1 }
    }

    /// 사다리가 뒤집혔는지 — 연이 월 열두 달보다 싸지 않거나, 평생이 연보다 비싸지 않다. 값을 다시 정해야 한다.
    public var isInverted: Bool {
        if let yearly, let full = yearOfMonthly, yearly >= full { return true }
        if let lifetime, let yearly, lifetime <= yearly { return true }
        return false
    }

    private static func ratio(_ a: Decimal, _ b: Decimal) -> Double {
        NSDecimalNumber(decimal: a / b).doubleValue
    }

    private static func oneDecimal(_ value: Double) -> Double {
        (value * 10).rounded() / 10
    }
}
