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
//

import Foundation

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

    init() {}

    /// 띄워도 되면 자리를 잡고 true. 무언가 떠 있거나, 이번 실행에 이미 물었으면 false.
    public func begin(_ id: String, _ kind: Kind) -> Bool {
        guard showing == nil, LeeoCelebration.shared.current == nil else { return false }
        if kind == .ask {
            guard !askedThisLaunch else { return false }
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
        showing = nil
        askedThisLaunch = false
        anythingThisLaunch = false
    }
}
