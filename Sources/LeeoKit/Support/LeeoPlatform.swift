//
//  LeeoPlatform.swift
//  LeeoKit
//
//  허브에 보내는 플랫폼 이름 — 사용 기록 · 피드백이 같은 값을 쓴다.
//  아이패드는 아이폰과 같은 바이너리라 컴파일 조건으로는 안 갈린다. 기기 모델명("iPad13,1")으로 가른다.
//  UIDevice 는 메인 액터라 어디서나 부를 수 있게 sysctl 로 읽는다.
//

import Foundation

enum LeeoPlatform {
    /// "iOS" · "iPadOS" · "macOS" · "macCatalyst" · "unknown".
    static var current: String {
        #if targetEnvironment(macCatalyst)
        return "macCatalyst"
        #elseif os(iOS)
        if ProcessInfo.processInfo.isiOSAppOnMac { return "macOS" }
        return name(forModel: model)
        #elseif os(macOS)
        return "macOS"
        #else
        return "unknown"
        #endif
    }

    /// 기기 모델명으로 iOS · iPadOS 를 가른다. 시뮬레이터는 흉내 내는 기기의 모델명을 본다.
    static func name(forModel model: String) -> String {
        model.hasPrefix("iPad") ? "iPadOS" : "iOS"
    }

    private static var model: String {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated }
        var size = 0
        sysctlbyname("hw.machine", nil, &size, nil, 0)
        guard size > 0 else { return "" }
        var bytes = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.machine", &bytes, &size, nil, 0)
        return String(cString: bytes)
    }
}
