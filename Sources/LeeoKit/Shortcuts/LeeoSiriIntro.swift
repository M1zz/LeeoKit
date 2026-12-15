//
//  LeeoSiriIntro.swift
//  LeeoKit
//
//  Siri 에게 할 말은 **설정에서만** 안내한다. 앱 위에 띄우지 않는다.
//
//  예전에는 두 번째 실행 8초 뒤 화면을 어둡게 덮는 카드로 띄웠다. 하던 일을 가로막고,
//  닫기 단추도 누르기 어려워 다들 읽지 않고 닫았다(2026-12-15). 이제 Siri와 단축어는
//  `LeeoSupportSection` 의 'Siri와 단축어' 줄 → `LeeoShortcutsView` 에서만 보인다.
//

import SwiftUI

#if !os(watchOS)
public extension View {
    /// 더는 아무것도 띄우지 않는다. 예전 코드가 컴파일되도록 이름만 남겨 둔다.
    @available(*, deprecated, message: "Siri 안내는 설정의 'Siri와 단축어' 줄에서만 보인다. 지워도 된다.")
    func leeoSiriIntro(appName: String) -> some View { self }
}
#endif
