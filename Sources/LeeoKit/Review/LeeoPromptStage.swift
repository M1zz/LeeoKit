//
//  LeeoPromptStage.swift
//  LeeoKit
//
//  앱이 사용자에게 먼저 꺼내는 것은 한 번에 하나다.
//
//  LeeoKit 은 여러 곳에서 먼저 말을 건다 — 개발자의 답장, 새 버전 카드, 만족도 · 리뷰, 한 문장 질문
//  (쓸모 · 아쉬움 · 바람 · 유료를 안 산 이유), 함께 쓰기 좋은 앱 카드. 각자 때를 재면 한자리에서 둘이
//  겹치거나 연달아 뜬다. 그래서 띄우기 직전에 여기서 자리를 받는다.
//
//  - 화면에는 늘 하나만. 축하(`LeeoCelebration`)가 떠 있어도 기다린다.
//  - 묻는 것(`.ask` — 리뷰 · 질문 · 앱 추천)은 앱을 한 번 켤 때 하나까지. 알림(`.notice` — 답장 ·
//    새 버전)은 사용자가 기다리던 소식이라 이 한도에 들지 않지만, 겹치지는 않는다.
//  - 앱이 스스로 띄운 화면(온보딩 · 업데이트 소식 · 페이월 같은 시트나 전체 화면)이 이번 실행에 한 번이라도
//    섰으면 그 실행에는 묻지 않는다. 처음 보는 화면 바로 뒤에 "이 앱이 언제 쓸모 있었나요?" 가 이어지면
//    둘 다 읽히지 않는다. 묻기 직전에 화면을 보고 알아채므로 앱이 할 일은 없다. 화면을 갈아 끼우는
//    온보딩(`if 처음 { 온보딩 } else { 본 화면 }`)처럼 알아챌 수 없는 것만 `quietAsks()` 를 부른다.
//

import Foundation
#if canImport(UIKit) && !os(watchOS)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

@MainActor
public final class LeeoPromptStage {
    public static let shared = LeeoPromptStage()

    public enum Kind: Sendable {
        /// 사용자에게 무언가를 묻거나 권한다 — 켤 때 하나까지.
        case ask
        /// 사용자가 기다리던 소식을 알린다 — 한도는 없지만 겹치지 않는다.
        case notice
    }

    /// 지금 떠 있는 것.
    public private(set) var showing: String?
    private var askedThisLaunch = false
    /// 이번 실행에 무엇이든 하나라도 사용자 앞에 섰는가(자리를 받은 것 + `note` 로 알린 것).
    public private(set) var anythingThisLaunch = false

    /// 켠 뒤 묻기까지 기다리는 시간(초). 온보딩 · 업데이트 소식은 켜자마자 뜨므로 이만큼 기다리면 먼저 서 있고,
    /// 묻기 직전에 그것을 알아채 이번 실행에는 묻지 않는다.
    nonisolated public static let askDelay: Double = 4
    /// 이번 실행에 앱의 다른 화면(온보딩 · 업데이트 소식 · 시트)이 섰나 — 섰으면 이번 실행에는 묻지 않는다.
    public private(set) var appScreenThisLaunch = false
    /// 지금 앱이 무언가를 띄워 두었나. 시험은 갈아 끼운다.
    var isAppPresenting: @MainActor () -> Bool = LeeoPromptStage.systemIsPresenting
    init() {}

    /// 이번 실행에는 묻지 않는다 — LeeoKit 이 알아챌 수 없는 온보딩(화면을 통째로 갈아 끼우는 것)이 떴을 때
    /// 앱이 부른다. 시트 · 전체 화면으로 뜨는 온보딩은 저절로 알아채므로 부를 필요가 없다.
    public func quietAsks() {
        appScreenThisLaunch = true
    }

    /// 띄워도 되면 자리를 잡고 true. 무언가 떠 있거나, 이번 실행에 이미 물었으면 false.
    public func begin(_ id: String, _ kind: Kind) -> Bool {
        guard showing == nil, LeeoCelebration.shared.current == nil else { return false }
        if kind == .ask {
            if isAppPresenting() { appScreenThisLaunch = true }
            guard !askedThisLaunch, !appScreenThisLaunch else { return false }
            askedThisLaunch = true
        }
        showing = id
        anythingThisLaunch = true
        return true
    }

    /// 자리를 받지 않고 뜨는 것(축하 · 페이월 · 시스템 리뷰 창)이 떴다고 알린다.
    /// 응원 부탁(`LeeoSupportAsk`)은 이번 실행에 아무것도 뜨지 않았을 때만 묻는다.
    public func note(_ id: String) {
        anythingThisLaunch = true
    }

    /// 걷혔다. 잡은 쪽만 놓을 수 있다.
    public func end(_ id: String) {
        if showing == id { showing = nil }
    }

    /// 시험용 — 새 실행처럼.
    func reset() {
        appScreenThisLaunch = false
        showing = nil
        askedThisLaunch = false
        anythingThisLaunch = false
    }

    /// 앱이 지금 시트 · 전체 화면을 띄워 두었나 — 앞에 나와 있는 창 어디든.
    static func systemIsPresenting() -> Bool {
        #if canImport(UIKit) && !os(watchOS)
        return UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }
            .flatMap(\.windows)
            .contains { !$0.isHidden && $0.rootViewController?.presentedViewController != nil }
        #elseif canImport(AppKit)
        return NSApp?.windows.contains { $0.isVisible && $0.attachedSheet != nil } ?? false
        #else
        return false
        #endif
    }
}
