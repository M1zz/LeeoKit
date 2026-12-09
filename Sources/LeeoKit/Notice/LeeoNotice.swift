//
//  LeeoNotice.swift
//  LeeoKit
//
//  **개발자가 피드백 허브에서 쓴 공지를 앱에서 한 번 보여 준다.** 점검 안내 · 알려진 문제 · 새 소식처럼
//  심사 없이 사용자에게 알려야 할 때. 앱이 할 일은 없다 — `LeeoKit.bootstrap` 이 컨테이너를 알려 주고,
//  `.leeoCelebrations` 가 카드를 띄운다. LeeoKit 만 올리면 모든 앱이 받는다.
//
//  기록 (피드백 허브 `OperationsCenter` 와의 계약 — 이름을 바꾸지 않는다)
//   · 레코드 타입 `Notices`, 피드백과 같은 공개 DB.
//   · `notices-all`            모든 앱에 보이는 공지
//   · `notices-<appIdentifier>` 그 앱에만 보이는 공지 (appIdentifier = 피드백 설정의 앱 구분값, 보통 번들 ID)
//   · 필드 `items` (String) — 공지 배열 JSON. 날짜는 ISO 8601.
//  이름으로 집어 읽으므로 쿼리 인덱스가 필요 없다. Production 에 타입이 없으면 조용히 아무것도 안 뜬다.
//
//  설계 원칙
//   ⚠️ 실행을 막지 않는다 — 카드는 화면이 뜬 뒤에 읽고, 읽기에 실패하면 남겨 둔 것을 쓴다.
//   ⚠️ 한 공지는 한 번만. 띄운 순간 본 것으로 적는다.
//   ⚠️ 처음 깐 실행(온보딩)에는 띄우지 않고, 다른 LeeoKit 카드와 겹치지 않는다(`LeeoPromptStage`).
//

import Foundation
#if canImport(CloudKit)
import CloudKit
#endif

/// 공지 하나.
public struct LeeoNotice: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var body: String
    /// "자세히 보기" 로 열 주소. http(s) 만 쓴다.
    public var link: String?
    /// 이때부터 보인다.
    public var start: Date
    /// 이때까지 보인다. 없으면 끝없이.
    public var end: Date?
    /// 언어 코드(`en`, `ja`, `zh-Hans` …) → 그 언어의 글. 없는 언어는 영어, 그것도 없으면 기본 글.
    public var translations: [String: Text]?

    public struct Text: Codable, Equatable, Sendable {
        public var title: String
        public var body: String
        public init(title: String, body: String) {
            self.title = title
            self.body = body
        }
    }

    public init(id: String = UUID().uuidString, title: String, body: String, link: String? = nil,
                start: Date, end: Date? = nil, translations: [String: Text]? = nil) {
        self.id = id
        self.title = title
        self.body = body
        self.link = link
        self.start = start
        self.end = end
        self.translations = translations
    }

    /// 지금 보이는 기간인가.
    public func isActive(at now: Date) -> Bool {
        start <= now && (end.map { now < $0 } ?? true)
    }

    /// 기기 언어 순서대로 맞는 글. `zh-Hans-KR` 처럼 긴 코드는 `zh-Hans` · `zh` 로 줄여 가며 찾는다.
    public func text(for languages: [String]) -> Text {
        let base = Text(title: title, body: body)
        guard let translations, !translations.isEmpty else { return base }
        for language in languages {
            var parts = language.split(separator: "-").map(String.init)
            while !parts.isEmpty {
                if let found = translations[parts.joined(separator: "-")] { return found }
                parts.removeLast()
            }
        }
        return translations["en"] ?? base
    }

    /// 열어도 되는 링크.
    public var linkURL: URL? {
        guard let link, let url = URL(string: link.trimmingCharacters(in: .whitespaces)),
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" else { return nil }
        return url
    }
}

// MARK: - 게시판 (레코드와의 계약)

public enum LeeoNoticeBoard {
    public static let recordType = "Notices"
    public static let itemsField = "items"
    public static let allRecordName = "notices-all"

    public static func recordName(appIdentifier: String) -> String { "notices-\(appIdentifier)" }

    /// 이 앱이 읽는 게시판 — 모든 앱 것과 이 앱 것.
    public static func recordNames(appIdentifier: String?) -> [String] {
        guard let appIdentifier, !appIdentifier.isEmpty else { return [allRecordName] }
        return [allRecordName, recordName(appIdentifier: appIdentifier)]
    }

    public static func decode(_ text: String?) -> [LeeoNotice] {
        guard let data = text?.data(using: .utf8) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        // 한 칸이 깨져도 나머지는 읽는다.
        return ((try? decoder.decode([Lenient].self, from: data)) ?? []).compactMap(\.notice)
    }

    public static func encode(_ notices: [LeeoNotice]) -> String {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(notices) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }

    private struct Lenient: Decodable {
        let notice: LeeoNotice?
        init(from decoder: Decoder) throws {
            notice = try? decoder.singleValueContainer().decode(LeeoNotice.self)
        }
    }
}

// MARK: - 고르기 (순수 함수 — 시험이 여기를 본다)

public enum LeeoNoticePolicy {

    /// 서버를 이보다 자주 읽지 않는다.
    public static let refreshInterval: TimeInterval = 60 * 60

    /// 지금 보여 줄 공지 — 기간 안이고 아직 안 본 것 중 가장 늦게 시작한 것.
    public static func pick(_ notices: [LeeoNotice], seen: Set<String>, now: Date) -> LeeoNotice? {
        notices
            .filter { $0.isActive(at: now) && !seen.contains($0.id) }
            .max { $0.start < $1.start }
    }

    public static func isDue(lastFetch: Date?, now: Date = Date(), interval: TimeInterval = refreshInterval) -> Bool {
        guard let lastFetch else { return true }
        return now.timeIntervalSince(lastFetch) >= interval
    }
}

// MARK: - 받아 오기 · 기억

@MainActor
public enum LeeoNotices {

    // 앱 시작에 한 번 적고 그 뒤로는 읽기만 한다.
    nonisolated(unsafe) private static var containerIdentifier: String?
    nonisolated(unsafe) private static var appIdentifier: String?

    private static let cacheKey = "leeo.notices.cache"
    private static let fetchedAtKey = "leeo.notices.fetchedAt"
    private static let seenKey = "leeo.notices.seen"

    /// `LeeoKit.bootstrap` 이 부른다. 피드백과 같은 컨테이너 · 앱 구분값을 쓴다.
    nonisolated public static func configure(_ config: LeeoFeedbackConfig) {
        containerIdentifier = config.containerIdentifier
        appIdentifier = config.appIdentifier ?? Bundle.main.bundleIdentifier
    }

    static var isConfigured: Bool { containerIdentifier != nil }

    /// 남겨 둔 공지.
    static func cached(_ defaults: UserDefaults = .standard) -> [LeeoNotice] {
        LeeoNoticeBoard.decode(defaults.string(forKey: cacheKey))
    }

    static func seen(_ defaults: UserDefaults = .standard) -> Set<String> {
        Set(defaults.stringArray(forKey: seenKey) ?? [])
    }

    /// 본 것으로 적는다. 오래된 것은 200개까지만 남긴다.
    static func markSeen(_ id: String, _ defaults: UserDefaults = .standard) {
        var list = defaults.stringArray(forKey: seenKey) ?? []
        guard !list.contains(id) else { return }
        list.append(id)
        defaults.set(Array(list.suffix(200)), forKey: seenKey)
    }

    /// 보여 줄 공지. 때가 됐으면 서버를 읽고, 실패하면 남겨 둔 것으로 고른다.
    static func next(now: Date = Date()) async -> LeeoNotice? {
        await refreshIfDue(now: now)
        return LeeoNoticePolicy.pick(cached(), seen: seen(), now: now)
    }

    private static func refreshIfDue(now: Date) async {
        #if canImport(CloudKit)
        let defaults = UserDefaults.standard
        guard let containerIdentifier,
              LeeoNoticePolicy.isDue(lastFetch: defaults.object(forKey: fetchedAtKey) as? Date, now: now) else { return }
        let ids = LeeoNoticeBoard.recordNames(appIdentifier: appIdentifier).map { CKRecord.ID(recordName: $0) }
        let database = CKContainer(identifier: containerIdentifier).publicCloudDatabase
        guard let results = try? await database.records(for: ids, desiredKeys: [LeeoNoticeBoard.itemsField]) else {
            return  // 네트워크 · 계정 문제 — 남겨 둔 것을 그대로 쓴다.
        }
        var notices: [LeeoNotice] = []
        for id in ids {
            switch results[id] {
            case .success(let record)?:
                notices += LeeoNoticeBoard.decode(record[LeeoNoticeBoard.itemsField] as? String)
            case .failure(let error as CKError)? where error.code == .unknownItem:
                continue  // 그 게시판이 아직 없다 — 정상.
            default:
                return  // 일부만 실패했으면 남겨 둔 것을 지우지 않는다.
            }
        }
        defaults.set(LeeoNoticeBoard.encode(notices), forKey: cacheKey)
        defaults.set(now, forKey: fetchedAtKey)
        #endif
    }
}
