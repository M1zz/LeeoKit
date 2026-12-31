//
//  LeeoStageKit.swift
//  LeeoKit
//
//  3D 연출 무대(`LeeoStage`)가 쓰는 바닥 — 시간 곡선, 씨앗이 고정된 난수, 그림 만들기, 도형 만들기.
//
//  연출은 **시각 t 하나로 모든 것이 정해진다.** 같은 t 를 주면 언제나 같은 그림이 나온다 —
//  그래서 건너뛰기 · 멈춘 한 장면 · 시험(같은 t 로 그려 보기)이 같은 코드로 된다.
//  난수도 씨앗이 고정돼 있어 매번 같은 자리에 같은 조각이 떨어진다.
//

import Foundation
import CoreGraphics
import CoreText
import simd

// MARK: - 시간 곡선 (순수 함수 — 시험이 여기를 본다)

enum LeeoStageMath {
    /// 0...1 로 자른다.
    static func cl(_ x: Float) -> Float { min(1, max(0, x)) }
    /// t 가 a 에서 b 로 가는 동안 0 에서 1.
    static func P(_ t: Float, _ a: Float, _ b: Float) -> Float { cl((t - a) / (b - a)) }
    static func mix(_ a: Float, _ b: Float, _ k: Float) -> Float { a + (b - a) * k }
    /// 천천히 떠나 천천히 닿는다.
    static func sm(_ k: Float) -> Float { k * k * k * (k * (k * 6 - 15) + 10) }
    /// 빠르게 떠나 천천히 닿는다.
    static func out(_ k: Float) -> Float { 1 - pow(1 - k, 4) }
    /// 부딪힌 뒤의 출렁임. h 는 부딪힌 뒤 지난 시간(그 전에는 0).
    static func spr(_ h: Float, _ f: Float, _ d: Float) -> Float { h < 0 ? 0 : exp(-d * h) * cos(h * f) }
}

/// 씨앗이 고정된 난수 — 연출이 매번 같게 나온다.
struct LeeoStageRandom {
    private var sd: Double = 11
    mutating func next(_ a: Float = 0, _ b: Float = 1) -> Float {
        sd = (sd * 16807).truncatingRemainder(dividingBy: 2147483647)
        return a + (b - a) * Float(sd / 2147483647)
    }
}

/// 필름 한 칸에 적는 글(앞으로 만들 기능).
struct LeeoStageFilmFrame: Equatable {
    var label: String?
    var title: String
    var detail: String?
}

/// 엔딩 크레딧에 적는 글(팁 감사).
struct LeeoStageCredits: Equatable {
    struct Row: Equatable {
        /// 맡은 일(작고 옅은 글).
        var role: String
        /// 그 일을 한 사람.
        var name: String
    }

    var title: String
    var rows: [Row]
    /// 마지막에 멈추는 자리 — "그리고 오늘 커피를 사 준 사람 / 당신".
    var last: Row

    /// 팁을 보낸 사람에게 올리는 크레딧.
    static var thanks: LeeoStageCredits {
        LeeoStageCredits(
            title: L("함께 만든 사람들", comment: "Tip end credits: heading, like the title of movie end credits"),
            rows: [
                Row(role: L("기획 · 디자인 · 개발", comment: "Tip end credits: role line"),
                    name: L("개발자 한 사람", comment: "Tip end credits: name under planning/design/development. One solo developer")),
                Row(role: L("고칠 곳을 알려 준 사람", comment: "Tip end credits: role line, people who reported what to fix"),
                    name: L("의견을 보내 주신 모든 분", comment: "Tip end credits: name line, everyone who sent feedback"))
            ],
            last: Row(role: L("그리고 오늘 커피를 사 준 사람", comment: "Tip end credits: last role line, the person who tipped a coffee today"),
                      name: L("당신", comment: "Tip end credits: the last name, very large. Means You, the person who just tipped")))
    }
}

// MARK: - 그림

enum LeeoStageArt {
    static let space = CGColorSpace(name: CGColorSpace.sRGB)!

    static func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
        CGColor(colorSpace: space, components: [r, g, b, a])!
    }

    /// "#rrggbb"
    static func hex(_ s: String, _ a: CGFloat = 1) -> CGColor {
        let v = UInt32(s.dropFirst(), radix: 16) ?? 0
        return color(CGFloat((v >> 16) & 255) / 255, CGFloat((v >> 8) & 255) / 255, CGFloat(v & 255) / 255, a)
    }

    /// 그려서 만드는 그림. 좌표는 **왼쪽 위가 원점**(아래로 갈수록 y 가 커진다) — 글은 `text` 로 쓴다.
    static func image(_ w: Int, _ h: Int, _ draw: (CGContext) -> Void) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: 1, y: -1)
        draw(ctx)
        return ctx.makeImage()
    }

    /// 픽셀마다 셈해서 만드는 그림(빛 번짐 · 불꽃 줄기). u · v 는 0...1, 왼쪽 위가 원점. 돌려주는 값은 r g b a(0...1).
    static func pixels(_ w: Int, _ h: Int, _ f: (Float, Float) -> SIMD4<Float>) -> CGImage? {
        var data = [UInt8](repeating: 0, count: w * h * 4)
        for y in 0..<h {
            for x in 0..<w {
                let c = f((Float(x) + 0.5) / Float(w), (Float(y) + 0.5) / Float(h))
                // 부드러운 번짐이 띠로 끊겨 보이지 않게 낱알을 조금 섞는다.
                let hash = sin(Float(x) * 12.9898 + Float(y) * 78.233) * 43758.5453
                let grain = (hash - hash.rounded(.down) - 0.5) / 160
                let a = min(1, max(0, c.w + (c.w > 0.004 ? grain : 0))), i = (y * w + x) * 4
                data[i] = UInt8(min(1, max(0, c.x)) * a * 255)
                data[i + 1] = UInt8(min(1, max(0, c.y)) * a * 255)
                data[i + 2] = UInt8(min(1, max(0, c.z)) * a * 255)
                data[i + 3] = UInt8(a * 255)
            }
        }
        guard let provider = CGDataProvider(data: Data(data) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    static func font(_ size: CGFloat, bold: Bool = true) -> CTFont {
        let base = CTFontCreateUIFontForLanguage(.system, size, nil) ?? CTFontCreateWithName("Helvetica" as CFString, size, nil)
        guard bold else { return base }
        return CTFontCreateCopyWithSymbolicTraits(base, size, nil, .traitBold, .traitBold) ?? base
    }

    static func line(_ s: String, _ size: CGFloat, _ color: CGColor, bold: Bool = true) -> CTLine {
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font(size, bold: bold),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
        ]
        return CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: attributes))
    }

    /// 한 줄 글. (x, y) 는 글 밑줄 자리이고 `align` 은 0 왼쪽 · 0.5 가운데 · 1 오른쪽.
    /// `fit` 을 주면 그 폭에 들어갈 때까지 글자를 줄인다.
    static func text(_ ctx: CGContext, _ s: String, x: CGFloat, y: CGFloat, size: CGFloat, color: CGColor,
                     align: CGFloat = 0, fit: CGFloat? = nil, bold: Bool = true) {
        var z = size
        var l = line(s, z, color, bold: bold)
        var w = CGFloat(CTLineGetTypographicBounds(l, nil, nil, nil))
        if let fit {
            while w > fit, z > 10 {
                z -= max(1, z * 0.06)
                l = line(s, z, color, bold: bold)
                w = CGFloat(CTLineGetTypographicBounds(l, nil, nil, nil))
            }
        }
        ctx.saveGState()
        // 그림 좌표는 뒤집혀 있다 — 글만 다시 세운다.
        ctx.translateBy(x: x - w * align, y: y)
        ctx.scaleBy(x: 1, y: -1)
        ctx.textPosition = .zero
        CTLineDraw(l, ctx)
        ctx.restoreGState()
    }

    /// 글을 폭에 맞춰 여러 줄로 나눈다. 다 못 담으면 마지막 줄 끝에 … 를 붙인다.
    static func wrap(_ s: String, size: CGFloat, width: CGFloat, maxLines: Int) -> [String] {
        var out: [String] = []
        for paragraph in s.split(whereSeparator: \.isNewline) where out.count <= maxLines {
            let text = String(paragraph).trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty else { continue }
            let attributed = NSAttributedString(string: text, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font(size, bold: false)
            ])
            let setter = CTTypesetterCreateWithAttributedString(attributed)
            let ns = text as NSString
            var start = 0
            while start < ns.length, out.count <= maxLines {
                let n = max(1, CTTypesetterSuggestLineBreak(setter, start, Double(width)))
                out.append(ns.substring(with: NSRange(location: start, length: min(n, ns.length - start)))
                    .trimmingCharacters(in: .whitespaces))
                start += n
            }
        }
        if out.count > maxLines {
            out = Array(out.prefix(maxLines))
            out[maxLines - 1] = String(out[maxLines - 1].dropLast(1)) + "…"
        }
        return out
    }

    static func roundedRect(_ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
    }

    static func star(_ a: CGFloat, _ b: CGFloat, points: Int = 5) -> CGPath {
        let p = CGMutablePath()
        for i in 0..<(points * 2) {
            let q = i % 2 == 1 ? b : a, w = CGFloat.pi / 2 + CGFloat(i) * .pi / CGFloat(points)
            let pt = CGPoint(x: cos(w) * q, y: sin(w) * q)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }

    static func polygon(_ pts: [(CGFloat, CGFloat)]) -> CGPath {
        let p = CGMutablePath()
        for (i, q) in pts.enumerated() {
            if i == 0 { p.move(to: CGPoint(x: q.0, y: q.1)) } else { p.addLine(to: CGPoint(x: q.0, y: q.1)) }
        }
        p.closeSubpath()
        return p
    }
}
