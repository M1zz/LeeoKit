//
//  LeeoTranslationAudit.swift
//  LeeoKit
//
//  번역 빈칸 · 서식 어긋남 — 배포 전에 잡는다 (`LeeoPreflight` 가 부른다).
//
//  번역이 빠진 줄은 앱이 기준 언어(대개 영어)로 보여 준다. 화면 하나에 두 언어가 섞여도
//  아무 오류가 나지 않아서, 스토어 스크린샷을 다시 찍을 때야 사람 눈에 띄었다.
//  서식 칸(%lld · %@)의 수나 종류가 기준과 다르면 숫자가 엉뚱한 자리에 들어가거나("96 of 5") 앱이 죽는다.
//
//  보는 것: 앱 번들의 `Localizable.strings` · `.stringsdict` (xcstrings 가 빌드되면 이 둘이 된다).
//  기준 언어와 같은 말의 지역판(en 기준일 때 en-GB)은 빈칸이 곧 기준 글이라 보지 않는다.
//

import Foundation

enum LeeoTranslationAudit {

    /// 한 언어의 빈칸.
    struct Gap: Equatable {
        let language: String
        let missing: [String]
    }

    /// 서식 칸이 기준 언어와 다른 줄.
    struct FormatMismatch: Equatable {
        let language: String
        let key: String
    }

    static func issues(in bundle: Bundle) -> [LeeoPreflightIssue] {
        guard bundle.bundleURL.pathExtension == "app" else { return [] }
        var issues: [LeeoPreflightIssue] = []
        let mismatches = formatMismatches(in: bundle)
        if !mismatches.isEmpty {
            let sample = mismatches.prefix(5).map { "\($0.language): '\($0.key)'" }.joined(separator: ", ")
            issues.append(.init(.error, "translation.format",
                "번역의 서식 칸(%lld · %@)이 기준 언어와 다른 줄이 \(mismatches.count)개 있습니다 — "
                + "숫자가 엉뚱한 자리에 들어가거나 앱이 죽습니다. 예: \(sample)"))
        }
        let gaps = self.gaps(in: bundle)
        if !gaps.isEmpty {
            let worst = gaps.sorted { $0.missing.count > $1.missing.count }
            let summary = worst.prefix(6).map { "\($0.language) \($0.missing.count)" }.joined(separator: ", ")
            let sample = worst[0].missing.prefix(3).map { "'\($0)'" }.joined(separator: ", ")
            issues.append(.init(.warning, "translation.gaps",
                "번역이 빠져 기준 언어로 나오는 줄이 있습니다 — \(summary)"
                + (gaps.count > 6 ? " 외 \(gaps.count - 6)개 언어" : "")
                + ". 예(\(worst[0].language)): \(sample)"))
        }
        return issues
    }

    // MARK: - 빈칸

    static func gaps(in bundle: Bundle) -> [Gap] {
        guard let base = baseLanguage(of: bundle) else { return [] }
        let reference = Set(keys(bundle, base).filter(isWorded))
        guard !reference.isEmpty else { return [] }
        let source = sourceLanguage(of: bundle)
        return otherLanguages(of: bundle, base: base).compactMap { language in
            // 번역 원본의 언어는 키가 곧 그 언어 글이라 빠진 줄이 빈칸이 아니다.
            guard !sameLanguage(language, source) else { return nil }
            let missing = reference.subtracting(keys(bundle, language)).sorted()
            return missing.isEmpty ? nil : Gap(language: language, missing: missing)
        }
    }

    // MARK: - 서식

    static func formatMismatches(in bundle: Bundle) -> [FormatMismatch] {
        guard let base = baseLanguage(of: bundle) else { return [] }
        let reference = strings(bundle, base)
        return otherLanguages(of: bundle, base: base).flatMap { language in
            strings(bundle, language).compactMap { key, value -> FormatMismatch? in
                guard let source = reference[key], specifiers(source) != specifiers(value) else { return nil }
                return FormatMismatch(language: language, key: key)
            }.sorted { $0.key < $1.key }
        }
    }

    /// 서식 칸의 종류를 자리 순서대로. `%2$@ %1$lld` 와 `%lld %@` 는 같다.
    /// 퍼센트 뒤에 빈칸이 오면 서식이 아니라 글이다 — "60% of the way" · "60 % des Weges" 를 칸으로 읽지 않는다.
    static func specifiers(_ text: String) -> [String] {
        let pattern = #"%(?:(\d+)\$)?[-+0#']*\d*(?:\.\d+)?(hh|h|ll|l|q|z|t|j)?([@dDiuUxXoOfFeEgGcCsSp])"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let cleaned = text.replacingOccurrences(of: "%%", with: "")
        let range = NSRange(cleaned.startIndex..., in: cleaned)
        var next = 1
        var slots: [(Int, String)] = []
        for match in regex.matches(in: cleaned, range: range) {
            let position = Range(match.range(at: 1), in: cleaned).flatMap { Int(cleaned[$0]) } ?? next
            next = position + 1
            let type = Range(match.range(at: 3), in: cleaned).map { String(cleaned[$0]) } ?? ""
            // 길이 표시(l · ll · q)는 언어마다 달리 적어도 같은 정수다 — 종류만 견준다.
            let kind: String = "dDiuUxXoO".contains(type) ? "int" : ("fFeEgG".contains(type) ? "float" : type)
            slots.append((position, kind))
        }
        return slots.sorted { $0.0 < $1.0 }.map(\.1)
    }

    // MARK: - 재료

    private static func baseLanguage(of bundle: Bundle) -> String? {
        let languages = bundle.localizations.filter { $0 != "Base" }
        guard languages.count > 1 else { return nil }
        let development = bundle.developmentLocalization ?? "en"
        return languages.contains(development) ? development : nil
    }

    private static func otherLanguages(of bundle: Bundle, base: String) -> [String] {
        bundle.localizations.filter { $0 != "Base" && !sameLanguage($0, base) }.sorted()
    }

    private static func sameLanguage(_ a: String, _ b: String?) -> Bool {
        guard let b else { return false }
        return Locale(identifier: a).language.languageCode == Locale(identifier: b).language.languageCode
    }

    /// 번역 원본(xcstrings 의 sourceLanguage)은 번들에 적혀 있지 않다 — 키와 값이 같은 줄이 가장 많은 언어로 본다.
    /// 영어 키로 쓴 앱은 영어, 한국어 키로 쓴 앱은 한국어가 된다.
    private static func sourceLanguage(of bundle: Bundle) -> String? {
        bundle.localizations.filter { $0 != "Base" }
            .map { language in (language, strings(bundle, language).filter { $0.key == $0.value }.count) }
            .filter { $0.1 > 0 }
            .max { $0.1 < $1.1 }?.0
    }

    private static func table(_ bundle: Bundle, _ language: String, _ type: String) -> [String: Any] {
        guard let path = bundle.path(forResource: "Localizable", ofType: type, inDirectory: nil,
                                     forLocalization: language),
              let dict = NSDictionary(contentsOfFile: path) as? [String: Any] else { return [:] }
        return dict
    }

    private static func strings(_ bundle: Bundle, _ language: String) -> [String: String] {
        table(bundle, language, "strings").compactMapValues { $0 as? String }
    }

    private static func keys(_ bundle: Bundle, _ language: String) -> Set<String> {
        Set(table(bundle, language, "strings").keys).union(table(bundle, language, "stringsdict").keys)
    }

    /// 글자가 있는 줄만 — "%lld" · "·" 처럼 옮길 것이 없는 줄은 빈칸이 아니다.
    private static func isWorded(_ key: String) -> Bool {
        key.replacingOccurrences(of: #"%(\d+\$)?[a-zA-Z@]+"#, with: "", options: .regularExpression)
            .unicodeScalars.contains { CharacterSet.letters.contains($0) }
    }
}
