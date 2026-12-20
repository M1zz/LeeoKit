//
//  LeeoKit 효과 데모 — 모든 효과를 한자리에서 보고, 세기를 바꿔 본다.
//

import SwiftUI
import LeeoKit

@main
struct DemoApp: App {
    var body: some Scene {
        WindowGroup("LeeoKit 효과") {
            DemoRoot()
                .frame(minWidth: 980, minHeight: 680)
                .preferredColorScheme(.dark)
        }
        .defaultSize(width: 1280, height: 900)
    }
}

enum Effect: String, CaseIterable, Identifiable {
    case flames, bonfire, haze, smoke, burn
    case rain, snow, frost, fog, lightning, sunbeams, stars, aurora
    case ripples, caustics
    case sparkle, foil, card
    case mist, scratch, shine, peel

    var id: String { rawValue }

    var name: String {
        switch self {
        case .flames: "불"
        case .bonfire: "큰 불"
        case .haze: "아지랑이"
        case .smoke: "연기"
        case .burn: "타서 사라지기"
        case .rain: "유리에 맺힌 빗방울"
        case .snow: "눈"
        case .frost: "성에"
        case .fog: "안개"
        case .lightning: "번개"
        case .sunbeams: "햇살"
        case .stars: "별 · 별똥별"
        case .aurora: "오로라"
        case .ripples: "물결"
        case .caustics: "물빛"
        case .sparkle: "반짝이"
        case .foil: "홀로그램"
        case .card: "유료 회원 카드"
        case .mist: "김 서림 닦기"
        case .scratch: "은박 긁기"
        case .shine: "빛 훑기"
        case .peel: "스티커 떼어 내기"
        }
    }

    var group: String {
        switch self {
        case .flames, .bonfire, .haze, .smoke, .burn: "불과 열"
        case .rain, .snow, .frost, .fog, .lightning, .sunbeams, .stars, .aurora: "날씨와 하늘"
        case .ripples, .caustics: "물"
        case .sparkle, .foil, .card: "꾸밈"
        case .mist, .scratch, .shine, .peel: "만지는 것"
        }
    }

    var code: String {
        switch self {
        case .flames: #"Text("핫딜 −43%").leeoFlames(level: level)"#
        case .bonfire: "LeeoFlame(level: level)"
        case .haze: "card.leeoHeatHaze(from: .bottom, level: level)"
        case .smoke: "LeeoSmoke(level: level)"
        case .burn: "coupon.leeoBurnAway(progress: progress)"
        case .rain: "screen.leeoRainOnGlass(isRaining, level: level)"
        case .snow: "screen.leeoSnow(isSnowing, level: level)"
        case .frost: "screen.leeoFrost(isFreezing, level: level)"
        case .fog: "screen.leeoFog(isFoggy, level: level)"
        case .lightning: "screen.leeoLightning(isStormy, level: level)"
        case .sunbeams: "screen.leeoSunbeams(isSunny, level: level)"
        case .stars: "sky.leeoStars(level: level)"
        case .aurora: "sky.leeoAurora(level: level)"
        case .ripples: "pond.leeoRipples(level: level)"
        case .caustics: "pool.leeoCaustics(level: level)"
        case .sparkle: "proCard.leeoSparkle(level: level)"
        case .foil: "memberCard.leeoFoil(level: level)"
        case .mist: "window.leeoMistedGlass(level: level)   // 마우스로 문질러 보세요"
        case .scratch: "prize.leeoScratchOff { reveal() }   // 마우스로 긁어 보세요"
        case .shine: #"Text("NEW").leeoShine()"#
        case .peel: "sticker.leeoPeel(progress: progress)"
        case .card: #"LeeoMemberCard(appName: "클립키보드", tier: "Pro")"#
        }
    }

    static var groups: [(String, [Effect])] {
        ["불과 열", "날씨와 하늘", "물", "꾸밈", "만지는 것"].map { g in (g, allCases.filter { $0.group == g }) }
    }
}

struct DemoRoot: View {
    @State private var selection: Effect? = Effect(rawValue: ProcessInfo.processInfo.environment["EFFECT"] ?? "")
    @State private var value: Double = Double(ProcessInfo.processInfo.environment["LEVEL"] ?? "") ?? 0.5

    private var level: LeeoEffectLevel { LeeoEffectLevel(value) }

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                // 고른 것이 없다는 표식(nil)은 목록에서 눌리지 않아, 버튼으로 둔다.
                Button { selection = nil } label: {
                    Label("전체 보기", systemImage: "square.grid.3x3")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .fontWeight(selection == nil ? .semibold : .regular)
                ForEach(Effect.groups, id: \.0) { group, effects in
                    Section(group) {
                        ForEach(effects) { Text($0.name).tag(Effect?.some($0)) }
                    }
                }
            }
            .navigationSplitViewColumnWidth(190)
        } detail: {
            VStack(spacing: 0) {
                levelBar
                Divider()
                if let selection {
                    VStack(alignment: .leading, spacing: 14) {
                        EffectScene(effect: selection, level: level)
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                        Text(selection.code)
                            .font(.system(.body, design: .monospaced))
                            .textSelection(.enabled)
                            .foregroundStyle(.secondary)
                    }
                    .padding(24)
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 14)], spacing: 14) {
                            ForEach(Effect.allCases) { effect in
                                Button { selection = effect } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        EffectScene(effect: effect, level: level)
                                            .frame(height: 150)
                                            .clipShape(RoundedRectangle(cornerRadius: 12))
                                        Text(effect.name).font(.callout.weight(.medium))
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(20)
                    }
                }
            }
            .background(Color(white: 0.07))
            .navigationTitle(selection?.name ?? "전체 보기")
            .toolbar {
                ToolbarItem(placement: .navigation) {
                    Button { selection = nil } label: { Label("전체 보기", systemImage: "chevron.left") }
                        .keyboardShortcut(.escape, modifiers: [])
                        .disabled(selection == nil)
                        .help("전체 보기로 돌아가기 (esc)")
                }
            }
        }
        .task {
            // 화면을 찍어 확인할 때 쓰는 창 번호
            try? await Task.sleep(for: .seconds(2))
            if let n = NSApp.windows.first(where: { $0.isVisible })?.windowNumber { print("WINDOW \(n)"); fflush(stdout) }
        }
    }

    private var levelBar: some View {
        HStack(spacing: 10) {
            Text("세기").foregroundStyle(.secondary)
            Picker("세기", selection: Binding(get: { [0.2, 0.5, 0.75, 1.0].first { abs($0 - value) < 0.01 } ?? -1 },
                                              set: { value = $0 })) {
                Text("은은하게").tag(0.2)
                Text("보통").tag(0.5)
                Text("세게").tag(0.75)
                Text("가장 세게").tag(1.0)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 320)
            Slider(value: $value, in: 0...1)
            Text(String(format: "%.2f", value)).monospacedDigit().foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }
}

// MARK: - 장면

struct EffectScene: View {
    let effect: Effect
    let level: LeeoEffectLevel

    var body: some View {
        switch effect {
        case .flames:
            VStack(alignment: .leading, spacing: 0) {
                Photo("headphones")
                    .leeoHeatHaze(from: UnitPoint(x: 0.22, y: 1), width: 220, level: level)
                VStack(alignment: .leading, spacing: 10) {
                    Text("핫딜 −43%")
                        .font(.subheadline.bold())
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(Capsule().fill(Color(red: 0.85, green: 0.16, blue: 0.08)))
                        .leeoFlames(height: 46, level: level)
                    Text("무선 헤드폰 · 오늘 자정까지").font(.subheadline).foregroundStyle(.secondary)
                }
                .foregroundStyle(.white)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(red: 0.09, green: 0.09, blue: 0.11))
            }
        case .bonfire:
            ZStack(alignment: .bottom) {
                Color(red: 0.04, green: 0.04, blue: 0.05)
                LeeoFlame(level: level).frame(maxHeight: 420)
            }
        case .card:
            ZStack {
                Color(red: 0.09, green: 0.09, blue: 0.11)
                LeeoMemberCard(appName: "클립키보드", tier: "Pro").frame(maxWidth: 340).padding(20)
            }
        case .mist:
            Photo("city-night").leeoMistedGlass(level: level)
        case .scratch:
            ZStack {
                Color(red: 0.09, green: 0.09, blue: 0.11)
                VStack(spacing: 6) {
                    Text("당첨").font(.headline).foregroundStyle(.secondary)
                    Text("50% 할인").font(.system(size: 44, weight: .black, design: .rounded)).foregroundStyle(.yellow)
                }
                .frame(width: 320, height: 150)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color(red: 0.16, green: 0.17, blue: 0.24)))
                .leeoScratchOff()
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
        case .shine:
            ZStack {
                Color(red: 0.09, green: 0.09, blue: 0.11)
                VStack(spacing: 22) {
                    Text("NEW").font(.caption.bold()).padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Capsule().fill(.red)).foregroundStyle(.white)
                        .leeoShine(every: 2.5)
                    Text("Pro로 시작하기").font(.headline).foregroundStyle(.black)
                        .frame(width: 280, height: 54)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Color(red: 0.96, green: 0.71, blue: 0.27)))
                        .leeoShine(every: 2.5)
                }
            }
        case .peel:
            TimelineView(.animation) { context in
                let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 4) / 4
                ZStack {
                    Color(red: 0.86, green: 0.84, blue: 0.80)
                    Photo("pond")
                        .frame(width: 240, height: 240)
                        .clipShape(RoundedRectangle(cornerRadius: 28))
                        .overlay { RoundedRectangle(cornerRadius: 28).strokeBorder(.white, lineWidth: 7) }
                        .leeoPeel(progress: ProcessInfo.processInfo.environment["PEEL"].flatMap(Double.init) ?? min(t * 1.25, 1))
                }
            }
        case .haze:
            Photo("desert-road").leeoHeatHaze(rise: 400, level: level).titled("38° · 폭염 주의")
        case .smoke:
            ZStack(alignment: .bottom) {
                Photo("misty-forest")
                LeeoSmoke(level: level)
            }
        case .burn:
            TimelineView(.animation) { context in
                let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 5) / 5
                ZStack {
                    Color(red: 0.09, green: 0.09, blue: 0.11)
                    Coupon().leeoBurnAway(progress: min(max((t - 0.35) * 1.8, 0), 1))
                }
            }
        case .rain: Photo("city-night").leeoRainOnGlass(level: level).titled("퀘벡 · 비")
        case .snow: Photo("snow").leeoSnow(level: level).titled("눈")
        case .frost: Photo("winter-forest").leeoFrost(level: level).titled("영하 12°")
        case .fog: Photo("fog").leeoFog(level: level).titled("안개")
        case .lightning: Photo("storm").leeoLightning(level: level).titled("뇌우")
        case .sunbeams: Photo("forest").leeoSunbeams(level: level).titled("맑음")
        case .stars: Photo("night-sky-2").leeoStars(level: level).titled("오늘 밤 · 맑음")
        case .aurora: Photo("night-sky").leeoAurora(level: level).titled("오로라")
        case .ripples: Photo("pond").leeoRipples(level: level).titled("연못")
        case .caustics: Backdrop.pool.leeoCaustics(level: level)
        case .sparkle:
            ZStack {
                Color(red: 0.09, green: 0.09, blue: 0.11)
                MemberCard(colors: [Color(red: 0.35, green: 0.25, blue: 0.08), Color(red: 0.75, green: 0.58, blue: 0.22)], title: "PRO")
                    .leeoSparkle(level: level)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .padding(20)
            }
        case .foil:
            ZStack {
                Color(red: 0.09, green: 0.09, blue: 0.11)
                TiltCard(level: level).padding(20)
            }
        }
    }
}

/// 마우스를 올리면 그쪽으로 기울고, 포일의 빛이 따라 흐른다. 마우스를 떼면 저절로 흔들린다.
struct TiltCard: View {
    let level: LeeoEffectLevel
    @State private var tilt: CGSize?

    var body: some View {
        GeometryReader { geo in
            MemberCard(colors: [Color(red: 0.16, green: 0.18, blue: 0.30), Color(red: 0.36, green: 0.30, blue: 0.55)], title: "MEMBER", photo: "night-sky")
                .leeoFoil(level: level, tilt: tilt)
                .rotation3DEffect(.degrees(Double(tilt?.width ?? 0) * 10), axis: (x: 0, y: 1, z: 0))
                .rotation3DEffect(.degrees(Double(tilt?.height ?? 0) * -10), axis: (x: 1, y: 0, z: 0))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let p):
                        tilt = CGSize(width: (p.x / geo.size.width - 0.5) * 2, height: (p.y / geo.size.height - 0.5) * 2)
                    case .ended:
                        tilt = nil
                    }
                }
        }
    }
}

/// 묶음에 든 실제 사진. 준 틀을 가득 채운다.
struct Photo: View {
    let name: String
    init(_ name: String) { self.name = name }

    var body: some View {
        Color.black.overlay {
            if let url = Bundle.module.url(forResource: name, withExtension: "jpg"), let image = NSImage(contentsOf: url) {
                Image(nsImage: image).resizable().scaledToFill()
            }
        }
        .clipped()
    }
}

extension View {
    /// 효과 **위에** 얹는 제목 — 빗방울 · 성에가 글자까지 뭉개지 않게.
    func titled(_ title: String) -> some View {
        overlay(alignment: .topLeading) {
            Text(title).font(.headline).foregroundStyle(.white)
                .shadow(color: .black.opacity(0.6), radius: 4)
                .padding(14)
        }
    }
}

struct MemberCard: View {
    let colors: [Color]
    let title: String
    var photo: String? = nil
    var body: some View {
        RoundedRectangle(cornerRadius: 16)
            .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                if let photo {
                    Photo(photo).padding(.horizontal, 16).padding(.top, 52).padding(.bottom, 48)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
            .overlay(alignment: .topLeading) { Text(title).font(.title2.weight(.heavy)).padding(16) }
            .overlay(alignment: .bottomTrailing) { Image(systemName: "crown.fill").font(.title2).padding(16) }
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .aspectRatio(1.6, contentMode: .fit)
    }
}

struct Coupon: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 12)
            .fill(Color(red: 0.96, green: 0.93, blue: 0.84))
            .overlay {
                VStack(spacing: 4) {
                    Text("끝난 쿠폰").font(.caption).foregroundStyle(.black.opacity(0.5))
                    Text("30% 할인").font(.title.bold()).foregroundStyle(.black.opacity(0.85))
                }
            }
            .aspectRatio(1.8, contentMode: .fit)
            .padding(24)
    }
}

enum Backdrop {
    static var pool: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.05, green: 0.45, blue: 0.75), Color(red: 0.03, green: 0.25, blue: 0.55)], startPoint: .top, endPoint: .bottom)
            VStack(spacing: 4) {
                Text("수영 · 1,200m").font(.title3.bold())
                Text("오늘 42분").font(.subheadline).opacity(0.8)
            }.foregroundStyle(.white)
        }
    }
}
