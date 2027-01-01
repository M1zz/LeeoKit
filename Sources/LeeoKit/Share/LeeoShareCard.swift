//
//  LeeoShareCard.swift
//  LeeoKit
//
//  앱이 그린 공유 카드를 감싸는 틀. 카드가 메신저 · SNS 로 퍼져도 받는 사람이 "어느 앱이지, 어디서 받지"를
//  바로 알게, 카드 아래에 조용한 바닥 띠(앱 아이콘 · 이름 · "App Store 에서 받기" · QR)를 붙인다.
//
//      let card = LeeoShareCard(spec: MyAppSpec.self, shape: .post) {
//          MyCardBody(...)                       // 앱이 그리던 카드 내용 — 자기 브랜드 줄은 빼도 된다
//      }
//      let image = card.image()                  // 1080 폭, scale 3
//      LeeoShareCardLink(image: image, title: "…", appName: …, appStoreID: …) { Label(…) }
//
//  ⚠️ 화면 밖에서 굽는 그림은 다크 모드 · 언어 · 방향을 물려받지 않는다. 그래서 셋을 모두 값으로 받고
//     굽기 직전에 환경에 넣는다. 기본값은 지금 앱이 쓰는 값이다.
//

#if !os(watchOS)
import SwiftUI
import CoreImage
import CoreImage.CIFilterBuiltins

// MARK: - 틀

public struct LeeoShareCard<Content: View>: View {

    public typealias Shape = LeeoShareCardShape

    /// 띠를 둘 자리.
    public enum BandEdge: Sendable { case bottom, top }

    let appName: String
    let appStoreID: String?
    let icon: Image?
    let shape: Shape
    let edge: BandEdge
    let showsQR: Bool
    let colorScheme: ColorScheme
    let locale: Locale
    let layoutDirection: LayoutDirection
    let content: Content

    /// - Parameters:
    ///   - icon: 앱 아이콘 그림. nil 이면 앱 번들의 앱 아이콘을 읽는다.
    ///   - appStoreID: 없으면(아직 안 나온 앱) QR 없이 아이콘 · 이름만 그린다.
    ///   - showsQR: 카드 본문에 이미 QR(초대 등)이 있으면 false — 띠에는 아이콘 · 이름 · "App Store 에서 받기"만.
    public init(appName: String,
                appStoreID: String?,
                icon: Image? = nil,
                shape: Shape = .post,
                edge: BandEdge = .bottom,
                showsQR: Bool = true,
                colorScheme: ColorScheme = .light,
                locale: Locale? = nil,
                layoutDirection: LayoutDirection? = nil,
                @ViewBuilder content: () -> Content) {
        let locale = locale ?? LeeoShareCardText.appLocale
        self.appName = appName
        self.appStoreID = appStoreID
        self.icon = icon ?? LeeoBundleAppIcon.image
        self.shape = shape
        self.edge = edge
        self.showsQR = showsQR
        self.colorScheme = colorScheme
        self.locale = locale
        self.layoutDirection = layoutDirection ?? LeeoShareCardText.direction(of: locale)
        self.content = content()
    }

    /// Spec 에서 이름 · App Store ID 를 받는다.
    public init<Spec: LeeoAppSpec>(spec: Spec.Type,
                                   icon: Image? = nil,
                                   shape: Shape = .post,
                                   edge: BandEdge = .bottom,
                                   showsQR: Bool = true,
                                   colorScheme: ColorScheme = .light,
                                   locale: Locale? = nil,
                                   layoutDirection: LayoutDirection? = nil,
                                   @ViewBuilder content: () -> Content) {
        self.init(appName: Spec.displayName, appStoreID: Spec.appStoreID, icon: icon, shape: shape, edge: edge,
                  showsQR: showsQR, colorScheme: colorScheme, locale: locale, layoutDirection: layoutDirection, content: content)
    }

    var storeURL: URL? {
        appStoreID.flatMap { LeeoStoreCampaign.url(appStoreID: $0, surface: .shareCard) }
    }

    public var body: some View {
        VStack(spacing: 0) {
            if edge == .top { band }
            body_
            if edge == .bottom { band }
        }
        .frame(width: LeeoShareCardMetrics.width, height: shape.height)
        .environment(\.colorScheme, colorScheme)
        .environment(\.locale, locale)
        .environment(\.layoutDirection, layoutDirection)
    }

    @ViewBuilder
    private var body_: some View {
        if shape == .fit {
            content
                .frame(width: LeeoShareCardMetrics.width)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            content
                .frame(width: LeeoShareCardMetrics.width)
                .frame(maxHeight: .infinity)
                .clipped()
        }
    }

    private var band: some View {
        LeeoShareCardBand(appName: appName, icon: icon, storeURL: storeURL, showsQR: showsQR,
                          caption: LeeoShareCardText.download(locale: locale), dark: colorScheme == .dark,
                          hairlineOnTop: edge == .bottom)
    }

    // MARK: 굽기

    /// 그림으로 굽는다. 폭 360pt × scale(기본 3 → 1080px).
    @MainActor
    public func cgImage(scale: CGFloat = 3) -> CGImage? {
        let renderer = ImageRenderer(content: self)
        renderer.scale = max(scale, 3)
        return renderer.cgImage
    }

    /// SwiftUI `Image` 로 굽는다 — `ShareLink` 에 그대로 넘긴다.
    @MainActor
    public func image(scale: CGFloat = 3) -> Image? {
        cgImage(scale: scale).map { Image(decorative: $0, scale: 1) }
    }

    #if canImport(UIKit)
    @MainActor
    public func uiImage(scale: CGFloat = 3) -> UIImage? {
        cgImage(scale: scale).map { UIImage(cgImage: $0) }
    }
    #endif
}

/// 그림 비율. 폭은 늘 360pt(scale 3 → 1080px). 띠까지 합친 전체 비율이다.
public enum LeeoShareCardShape: Sendable, Equatable {
    /// 4:5 — 인스타 피드 · 메신저. 가장 무난하다.
    case post
    /// 9:16 — 스토리 · 릴스.
    case story
    /// 1:1
    case square
    /// 내용 높이 그대로(+ 띠).
    case fit

    var height: CGFloat? {
        switch self {
        case .post: return LeeoShareCardMetrics.width * 5 / 4
        case .story: return LeeoShareCardMetrics.width * 16 / 9
        case .square: return LeeoShareCardMetrics.width
        case .fit: return nil
        }
    }

    /// 띠를 뺀 본문 높이(pt). 본문을 이 높이에 맞춰 그리면 잘리지 않는다. `.fit` 은 nil.
    public var bodyHeight: CGFloat? { height.map { $0 - LeeoShareCardMetrics.bandHeight } }

    /// 띠 높이(pt). 그림 전체 비율을 앱이 정해야 할 때(`.fit` 으로 1200×675 같은 규격) 본문 높이를 셈하는 데 쓴다.
    public static var bandHeight: CGFloat { LeeoShareCardMetrics.bandHeight }

    /// 그림 폭(pt). scale 3 이면 1080px.
    public static var width: CGFloat { LeeoShareCardMetrics.width }
}

enum LeeoShareCardMetrics {
    static let width: CGFloat = 360
    static let bandHeight: CGFloat = 62
    static let icon: CGFloat = 32
    static let qr: CGFloat = 46
}

// MARK: - 바닥 띠

/// 카드 본문을 누르지 않게 작고 조용하게 — 흰(어두운) 판에 머리카락 선 하나, 회색 글자, 작은 QR.
struct LeeoShareCardBand: View {
    let appName: String
    let icon: Image?
    let storeURL: URL?
    let showsQR: Bool
    let caption: String
    let dark: Bool
    let hairlineOnTop: Bool

    private var ground: Color { dark ? Color(white: 0.075) : Color(white: 0.985) }
    private var ink: Color { dark ? .white : Color(white: 0.09) }
    private var soft: Color { dark ? Color(white: 0.62) : Color(white: 0.45) }
    private var hairline: Color { dark ? .white.opacity(0.10) : .black.opacity(0.08) }

    var body: some View {
        HStack(spacing: 10) {
            if let icon {
                icon
                    .resizable()
                    .interpolation(.high)
                    .frame(width: LeeoShareCardMetrics.icon, height: LeeoShareCardMetrics.icon)
                    .clipShape(RoundedRectangle(cornerRadius: LeeoShareCardMetrics.icon * 0.225, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: LeeoShareCardMetrics.icon * 0.225, style: .continuous)
                        .strokeBorder(hairline, lineWidth: 0.5))
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: appName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ink)
                if storeURL != nil {
                    Text(verbatim: caption)
                        .font(.system(size: 10.5, weight: .regular))
                        .foregroundStyle(soft)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            Spacer(minLength: 8)
            if showsQR, let storeURL, let qr = LeeoQRCode.image(for: storeURL.absoluteString) {
                qr
                    .interpolation(.none)
                    .resizable()
                    .frame(width: LeeoShareCardMetrics.qr - 6, height: LeeoShareCardMetrics.qr - 6)
                    .padding(3)
                    .background(.white, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .accessibilityLabel(Text(verbatim: storeURL.absoluteString))
            }
        }
        .padding(.horizontal, 18)
        .frame(height: LeeoShareCardMetrics.bandHeight)
        .frame(maxWidth: .infinity)
        .background(ground)
        .overlay(alignment: hairlineOnTop ? .top : .bottom) {
            Rectangle().fill(hairline).frame(height: 0.5)
        }
    }
}

// MARK: - 공유

/// 구운 카드를 보내는 단추. 받는 쪽 미리보기에 제목 · 그림이 뜨고(`SharePreview`),
/// 그림과 함께 App Store 링크가 든 글이 간다 — 그림만 저장돼도 QR 로, 글만 보여도 링크로 돌아온다.
public struct LeeoShareCardLink<Label: View>: View {
    let image: Image
    let title: String
    let message: String
    let label: Label

    public init(image: Image, title: String, appName: String, appStoreID: String?,
                message: String? = nil, @ViewBuilder label: () -> Label) {
        self.image = image
        self.title = title
        self.message = LeeoShareCardText.shareMessage(appName: appName, appStoreID: appStoreID, message: message)
        self.label = label()
    }

    public var body: some View {
        ShareLink(item: image,
                  subject: Text(verbatim: title),
                  message: Text(verbatim: message),
                  preview: SharePreview(title, image: image)) { label }
    }
}

// MARK: - 문구

public enum LeeoShareCardText {
    /// 띠의 한 줄 — "App Store 에서 받기"를 `locale` 의 말로. 앱 언어가 아니라 카드의 언어를 따른다.
    public static func download(locale: Locale) -> String {
        localized("App Store에서 받기", comment: "Share card: small line under the app name, next to the QR code",
                  locale: locale)
    }

    /// 그림과 함께 가는 글. `message` 가 없으면 "<앱> 한번 써 봐요." 를 쓴다. 끝에 꼬리표 붙은 App Store 주소.
    /// `message` 에 이미 App Store 주소가 있으면(초대 글 등) 그대로 둔다.
    public static func shareMessage(appName: String, appStoreID: String?, message: String? = nil) -> String {
        let text = message ?? LeeoShareText.message(appName: appName)
        guard !text.contains("apps.apple.com"), let id = appStoreID, let url = LeeoStoreCampaign.url(appStoreID: id, surface: .shareCard) else { return text }
        return "\(text)\n\(url.absoluteString)"
    }

    /// 앱이 지금 보이는 언어(기기 언어 중 앱이 고른 번역) + 기기 지역. 카드 기본 언어.
    public static var appLocale: Locale {
        if let chosen = LeeoAppLanguage.displayLocale() { return chosen }
        guard let language = Bundle.main.preferredLocalizations.first, language != "Base" else { return .current }
        let region = Locale.current.region?.identifier
        return Locale(identifier: region.map { "\(language)_\($0)" } ?? language)
    }

    static func direction(of locale: Locale) -> LayoutDirection {
        Locale.Language(identifier: locale.identifier).characterDirection == .rightToLeft ? .rightToLeft : .leftToRight
    }

    /// 지정한 언어의 `.lproj` 에서 찾는다. 그 언어가 없으면 영어.
    static func localized(_ key: String, comment: String, locale: Locale) -> String {
        let language = locale.language
        let code = language.languageCode?.identifier ?? "en"
        var candidates: [String] = []
        if let script = language.script?.identifier { candidates.append("\(code)-\(script)") }
        if let region = language.region?.identifier { candidates.append("\(code)-\(region)") }
        if code == "zh" && language.script == nil {
            candidates.append(["TW", "HK", "MO"].contains(language.region?.identifier ?? "") ? "zh-Hant" : "zh-Hans")
        }
        if code == "pt" { candidates.append("pt-BR") }
        candidates += [code, "en"]
        for name in candidates {
            for variant in [name, name.lowercased()] {
                if let path = Bundle.module.path(forResource: variant, ofType: "lproj"),
                   let bundle = Bundle(path: path) {
                    let value = bundle.localizedString(forKey: key, value: "\u{0}", table: nil)
                    if value != "\u{0}" { return value }
                }
            }
        }
        return key
    }
}

// MARK: - 앱 아이콘 · QR

/// 이 앱의 아이콘 그림. 못 찾으면 nil.
enum LeeoBundleAppIcon {
    static var image: Image? {
        #if canImport(UIKit)
        guard let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any],
              let primary = icons["CFBundlePrimaryIcon"] as? [String: Any] else { return nil }
        let names = (primary["CFBundleIconFiles"] as? [String]) ?? []
        let candidates = names.reversed() + [(primary["CFBundleIconName"] as? String)].compactMap { $0 }
        for name in candidates {
            if let ui = UIImage(named: name) { return Image(uiImage: ui) }
        }
        return nil
        #elseif canImport(AppKit)
        guard Bundle.main.bundleURL.pathExtension == "app" else { return nil }
        return Image(nsImage: NSApplication.shared.applicationIconImage)
        #else
        return nil
        #endif
    }
}

enum LeeoQRCode {
    /// 칸 하나가 1px 인 QR. 늘릴 때 `.interpolation(.none)` 으로 또렷하게.
    static func image(for string: String) -> Image? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage,
              let cg = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return Image(decorative: cg, scale: 1)
    }
}
#endif
