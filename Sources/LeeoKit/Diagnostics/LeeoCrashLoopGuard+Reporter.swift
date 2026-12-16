//
//  LeeoCrashLoopGuard+Reporter.swift
//  LeeoKit
//
//  가드 본체는 LeeoCore 에 있다(익스텐션이 LeeoKit 전체 없이 쓰게). 허브로 보내는 길만 여기서 잇는다.
//

import Foundation

extension LeeoCrashLoopGuard {

    /// 끝나지 못한 실행을 허브로 보낸다. 자세한 규칙은 `reportIncompleteLaunches(using:)`.
    /// - Returns: 실제로 보낸 건수.
    @discardableResult
    public func reportIncompleteLaunches(to reporter: LeeoUsageReporter) async -> Int {
        await reportIncompleteLaunches(using: { await reporter.logEvent($0) })
    }
}
