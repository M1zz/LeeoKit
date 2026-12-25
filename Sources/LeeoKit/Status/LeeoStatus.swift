//
//  LeeoStatus.swift
//  LeeoKit
//
//  **화면의 한 구역이 내용 대신 보여 주는 것 — 불러오는 중 · 비어 있음 · 실패 · 오프라인.**
//
//  앱마다 "불러오는 중", "불러오는 중...", "네트워크 연결을 확인해주세요", "인터넷 연결을 확인한 뒤…" 를
//  따로 쓰고, 다시 시도 단추도 따로 그렸다(문구 변형 열 가지 넘게). 이제 문구 · 모양 · 단추가 한 곳에 있다.
//
//      List { … }
//          .leeoStatus(status, retry: { await load() })     // nil 이면 내용 그대로
//
//      // 실패는 오류를 그대로 넘기면 된다 — 인터넷이 없어 난 오류는 스스로 오프라인으로 바뀐다
//      catch { status = LeeoStatus(error: error) }
//
//  · 오프라인이면 "연결되면 다시 불러올게요" 로 보이고, **연결되면 스스로 `retry` 를 부른다.** 단추도 그대로 둔다.
//  · 비어 있음의 글은 앱마다 다르므로 앱이 준다: `.empty(title:message:symbol:)`.
//  · 목록의 한 줄 · 카드 안처럼 좁은 자리에는 `LeeoStatusView(status, layout: .row)`.
//  · 알림창으로 알리는 오류는 `.leeoErrorAlert($message, retry:)`.
//

import SwiftUI
import Network

// MARK: - 상태

public enum LeeoStatus: Equatable {
    /// 글을 주지 않으면 "불러오는 중…".
    case loading(String? = nil)
    case empty(title: String, message: String? = nil, symbol: String = "tray")
    /// 글을 주지 않으면 "잠시 후 다시 시도해 주세요."
    case failed(String? = nil)
    case offline

    /// 오류에서 만든다. 인터넷이 없어서 난 오류는 `.offline`, 나머지는 `.failed()`.
    /// 시스템 오류 글(`localizedDescription`)은 사용자 말이 아니라서 보이지 않는다 — 보일 글이 있으면 `.failed("…")` 로 직접 준다.
    public init(error: Error) {
        self = Self.isOffline(error) ? .offline : .failed()
    }

    /// 인터넷이 끊긴 것을 알면 실패를 오프라인으로 바꿔 보인다.
    func resolved(online: Bool) -> LeeoStatus {
        if case .failed = self, !online { return .offline }
        return self
    }

    /// 다시 불러 볼 수 있는 상태인지.
    var canRetry: Bool {
        switch self {
        case .failed, .offline: return true
        case .loading, .empty: return false
        }
    }

    static func isOffline(_ error: Error) -> Bool {
        let error = error as NSError
        switch (error.domain, error.code) {
        case (NSURLErrorDomain, NSURLErrorNotConnectedToInternet),
             (NSURLErrorDomain, NSURLErrorNetworkConnectionLost),
             (NSURLErrorDomain, NSURLErrorDataNotAllowed),
             (NSURLErrorDomain, NSURLErrorInternationalRoamingOff),
             ("CKErrorDomain", 3), ("CKErrorDomain", 4):   // networkUnavailable · networkFailure
            return true
        default:
            return false
        }
    }
}

enum LeeoStatusText {
    static var loading: String { L("불러오는 중…", comment: "Status: content is loading") }
    static var failedTitle: String { L("불러오지 못했어요", comment: "Status: title when loading content failed") }
    static var failedMessage: String { L("잠시 후 다시 시도해 주세요.", comment: "Status: default message when loading failed") }
    static var offlineTitle: String { L("인터넷에 연결되어 있지 않아요", comment: "Status: title when the device is offline") }
    static var offlineWaiting: String { L("연결되면 다시 불러올게요.", comment: "Status: offline, the app will reload by itself once online") }
    static var offlineCheck: String { L("인터넷 연결을 확인해 주세요.", comment: "Status: offline, ask the user to check the connection") }
    static var retry: String { L("다시 시도", comment: "Status: retry button") }
    static var alertTitle: String { L("문제가 생겼어요", comment: "Error alert title") }
    static var ok: String { L("확인", comment: "Alert: OK button") }
}

// MARK: - 네트워크

/// 인터넷에 이어져 있는지. 알기 전까지는 이어져 있다고 본다 — 멀쩡한 화면에 오프라인을 띄우지 않으려고.
@MainActor
public final class LeeoNetwork: ObservableObject {
    public static let shared = LeeoNetwork()

    @Published public private(set) var isOnline = true
    private let monitor = NWPathMonitor()

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status != .unsatisfied
            Task { @MainActor in
                guard let self, self.isOnline != online else { return }
                self.isOnline = online
            }
        }
        monitor.start(queue: DispatchQueue(label: "LeeoKit.network"))
    }
}

// MARK: - 화면

public struct LeeoStatusView: View {
    public enum Layout {
        /// 구역을 가득 채워 가운데에. 화면 · 탭 · 큰 칸.
        case page
        /// 한 줄. 목록의 줄 · 카드 안.
        case row
    }

    private let status: LeeoStatus
    private let layout: Layout
    private let retry: (() async -> Void)?

    @ObservedObject private var network = LeeoNetwork.shared
    @Environment(\.leeoStyle) private var theme
    @State private var isRetrying = false

    public init(_ status: LeeoStatus, layout: Layout = .page, retry: (() async -> Void)? = nil) {
        self.status = status
        self.layout = layout
        self.retry = retry
    }

    public var body: some View {
        let shown = status.resolved(online: network.isOnline)
        Group {
            switch layout {
            case .page: page(shown)
            case .row: row(shown)
            }
        }
        // 끊겼다가 이어진 순간, 실패 · 오프라인으로 서 있었다면 스스로 다시 부른다.
        // 지금 보이는 꼴(`shown`)로 가리면 안 된다 — 이어진 뒤에 다시 셈한 값이라 실패로 돌아가 있다.
        .onChange(of: network.isOnline) { wasOnline, online in
            if online, !wasOnline, status.canRetry { runRetry() }
        }
    }

    // MARK: 꼴

    private func page(_ shown: LeeoStatus) -> some View {
        VStack(spacing: 12) {
            if isBusy(shown) {
                ProgressView().controlSize(.large)
                Text(title(shown)).font(.body).foregroundStyle(theme.textMuted)
            } else {
                Image(systemName: symbol(shown))
                    .font(.system(size: 40))
                    .foregroundStyle(theme.textMuted)
                    .accessibilityHidden(true)
                Text(title(shown))
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(theme.text)
                if let message = message(shown) {
                    Text(message).font(.body).foregroundStyle(theme.textMuted)
                }
                if showsRetry(shown) {
                    Button(LeeoStatusText.retry, action: runRetry)
                        .font(.body.weight(.semibold))
                        .buttonStyle(.bordered)
                        .tint(theme.accent)
                        .padding(.top, 4)
                }
            }
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func row(_ shown: LeeoStatus) -> some View {
        HStack(spacing: 12) {
            if isBusy(shown) {
                ProgressView()
                Text(title(shown)).font(.body).foregroundStyle(theme.textMuted)
                Spacer(minLength: 0)
            } else {
                Image(systemName: symbol(shown))
                    .font(.body)
                    .foregroundStyle(theme.textMuted)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title(shown)).font(.body).foregroundStyle(theme.text)
                    if let message = message(shown) {
                        Text(message).font(.body).foregroundStyle(theme.textMuted)
                    }
                }
                Spacer(minLength: 0)
                if showsRetry(shown) {
                    Button(LeeoStatusText.retry, action: runRetry)
                        .font(.body.weight(.semibold))
                        .buttonStyle(.borderless)
                        .tint(theme.accent)
                }
            }
        }
    }

    // MARK: 글

    /// 다시 시도하는 동안에는 불러오는 중으로 보인다.
    private func isBusy(_ shown: LeeoStatus) -> Bool {
        if isRetrying { return true }
        if case .loading = shown { return true }
        return false
    }

    private func title(_ shown: LeeoStatus) -> String {
        if isRetrying { return LeeoStatusText.loading }
        switch shown {
        case .loading(let text): return text ?? LeeoStatusText.loading
        case .empty(let title, _, _): return title
        case .failed: return LeeoStatusText.failedTitle
        case .offline: return LeeoStatusText.offlineTitle
        }
    }

    private func message(_ shown: LeeoStatus) -> String? {
        switch shown {
        case .loading: return nil
        case .empty(_, let message, _): return message
        case .failed(let message): return message ?? LeeoStatusText.failedMessage
        case .offline: return waitsForNetwork ? LeeoStatusText.offlineWaiting : LeeoStatusText.offlineCheck
        }
    }

    private func symbol(_ shown: LeeoStatus) -> String {
        switch shown {
        case .loading: return "hourglass"
        case .empty(_, _, let symbol): return symbol
        case .failed: return "exclamationmark.triangle"
        case .offline: return "wifi.slash"
        }
    }

    /// 끊긴 것을 알고 다시 부를 것이 있으면, 이어질 때 스스로 다시 부른다.
    private var waitsForNetwork: Bool { retry != nil && !network.isOnline }

    /// 단추는 끊겨 있어도 둔다 — 끊겼다는 판정이 틀렸을 때 빠져나갈 길이다.
    private func showsRetry(_ shown: LeeoStatus) -> Bool { retry != nil && shown.canRetry }

    private func runRetry() {
        guard let retry, !isRetrying else { return }
        isRetrying = true
        Task {
            await retry()
            isRetrying = false
        }
    }
}

// MARK: - 붙이는 한 줄

public extension View {
    /// 상태가 있으면 내용 대신 그 상태를 보인다. `nil` 이면 내용 그대로.
    ///
    /// 내용은 지우지 않고 가려 둔다 — 내용에 붙인 `.task` 가 그대로 돌고, 스크롤 위치 · 입력하던 글이 남는다.
    func leeoStatus(_ status: LeeoStatus?, retry: (() async -> Void)? = nil) -> some View {
        opacity(status == nil ? 1 : 0)
            .allowsHitTesting(status == nil)
            .accessibilityHidden(status != nil)
            .overlay {
                if let status { LeeoStatusView(status, retry: retry) }
            }
    }

    /// 오류를 알림창으로. 글이 들어오면 뜨고, 닫으면 `nil` 로 돌아간다.
    func leeoErrorAlert(_ message: Binding<String?>, retry: (() async -> Void)? = nil) -> some View {
        alert(
            LeeoStatusText.alertTitle,
            isPresented: Binding(get: { message.wrappedValue != nil },
                                 set: { if !$0 { message.wrappedValue = nil } }),
            presenting: message.wrappedValue
        ) { _ in
            if let retry {
                Button(LeeoStatusText.retry) { Task { await retry() } }
            }
            Button(LeeoStatusText.ok, role: .cancel) {}
        } message: { text in
            Text(text)
        }
    }
}
