//
//  LeeoStoreFallback.swift
//  LeeoKit
//
//  저장소(SwiftData)를 열지 못한 날에도 앱이 켜지게 한다.
//
//  여기서 죽으면 마이그레이션이 한 번 어긋난 사용자는 켤 때마다 죽고, 할 수 있는 일이 앱을 지우는 것뿐이라
//  기기 안에 멀쩡히 있는 기록까지 사라진다. 그래서 디스크의 기록은 건드리지 않고 이번 실행만 메모리에서 열고,
//  지금 적는 것은 저장되지 않는다고 알린다. 다음 실행이나 고친 업데이트에서 저장소가 열리면 기록은 그대로다.
//
//      do { return try ModelContainer(for: schema, configurations: configuration) }
//      catch { return LeeoStoreFallback.memoryContainer(schema: schema, after: error) }
//
//      WindowGroup { RootView().leeoStoreFallbackNotice() }
//

import OSLog
import SwiftData
import SwiftUI

public enum LeeoStoreFallback {
    /// 이번 실행이 임시 저장소로 열렸는가. 빈 저장소를 백업하거나 알림을 지우는 일은 이것을 보고 멈춘다.
    public static var isActive: Bool { lock.withLock { active } }

    // 저장소는 앱의 `init` 이나 `static let` 에서 열려 메인 스레드라는 보장이 없다.
    private static let lock = NSLock()
    nonisolated(unsafe) private static var active = false

    /// 이번 실행만 쓰는 메모리 저장소. iCloud 와 잇지 않는다 — 빈 저장소가 다른 기기로 퍼지지 않게.
    public static func memoryContainer(schema: Schema, after error: Error) -> ModelContainer {
        markActive()
        Logger(subsystem: "LeeoKit", category: "Store")
            .error("저장소를 열지 못해 이번 실행은 메모리에서 엽니다: \(String(describing: error), privacy: .public)")
        do {
            return try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            )
        } catch {
            // 메모리에서도 안 열리면 스키마가 잘못된 것이다 — 개발 중에 바로 드러난다.
            fatalError("메모리 저장소도 열지 못함: \(error)")
        }
    }

    /// 임시 저장소를 앱이 직접 연 경우(되찾은 기록을 임시 파일에 담는 등) 이번 실행이 임시임을 알린다.
    public static func markActive() {
        lock.withLock { active = true }
    }
}

public enum LeeoStoreFallbackText {
    public static var title: String { L("기록을 열지 못했어요", comment: "Alert title: the app's saved data could not be opened this time") }
    public static var message: String {
        L("저장된 기록은 지워지지 않았어요. 다만 지금 적는 내용은 저장되지 않으니, 앱을 껐다 켜 보세요.",
          comment: "Alert message: saved data is safe, but anything added now will not be saved; close and reopen the app")
    }
}

public extension View {
    /// 임시 저장소로 열렸으면 앱을 켤 때 한 번 알린다. 앱의 맨 바깥 화면에 붙인다.
    func leeoStoreFallbackNotice() -> some View {
        modifier(LeeoStoreFallbackNotice())
    }
}

private struct LeeoStoreFallbackNotice: ViewModifier {
    @State private var isPresented = LeeoStoreFallback.isActive

    func body(content: Content) -> some View {
        content.alert(Text(verbatim: LeeoStoreFallbackText.title), isPresented: $isPresented) {
        } message: {
            Text(verbatim: LeeoStoreFallbackText.message)
        }
    }
}
