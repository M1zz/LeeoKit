//
//  LeeoStage.swift
//  LeeoKit
//
//  3D 연출 무대. 영화 · 애니메이션의 연출 문법(정적 → 모임 → 임팩트 → 공개 → 여운)으로
//  앱의 몇 안 되는 큰 순간을 그린다.
//
//      let stage = LeeoStage(.celebrate(app: "클립키보드", tier: "Pro", grade: .gold))
//      stage.draw(1.45)        // 시각 t(초)의 한 장면. 같은 t 는 언제나 같은 그림이다.
//
//  화면에 올리는 일은 `LeeoStageScreen`(→ LeeoStageView.swift)이 한다. 여기는 무대와 공용 소품
//  (금속 회원 카드 · 모여드는 빛 · 빛 번짐 · 콘페티 · 불꽃 줄기)만 있고, 장면은 LeeoStageScenes.swift 에 있다.
//
//  ⚠️ 손목 · 비전에는 없다. 동작 줄이기를 켠 사람에게는 띄우지 않는다(부르는 쪽이 예전 화면을 그대로 보여 준다).
//

#if canImport(SceneKit) && !os(watchOS) && !os(visionOS)
import SceneKit
import simd
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - 무엇을 그리나

enum LeeoStageKind: Equatable {
    /// 유료가 된 순간 — 빛이 모여 금속 회원 카드가 된다.
    case celebrate(app: String, tier: String, grade: LeeoCardGrade)
    /// 답장 도착 — 봉투가 날아와 봉인이 떨어지고 편지가 펼쳐진다.
    case reply(lines: [String])
    /// 의견 보내기 — 쓴 글이 접혀 봉투에 들어가고 봉인이 찍혀 날아간다.
    case send(lines: [String])
    /// 선물 열기 — 상자가 떨어지고 리본이 풀리고 뚜껑이 날아가 카드가 나온다.
    case gift(app: String, tier: String, grade: LeeoCardGrade)
    /// 앞으로 만들 기능 — 필름이 지나가고 목록이 선다.
    case roadmap(title: String, frames: [LeeoStageFilmFrame])
    /// 팁 감사 — 엔딩 크레딧이 올라가다 마지막 이름에서 멈춘다. 팁을 보낸 사람의 자리다.
    case tip(credits: LeeoStageCredits)
    /// 등급 승급 — 쓰던 카드가 달아올라 녹고, 새 금속으로 다시 굳는다.
    case gradeUp(app: String, fromTier: String, from: LeeoCardGrade, tier: String, to: LeeoCardGrade)
    /// 베타 초대 — 입장권이 날아와 절취선이 뜯긴다.
    case beta(app: String, title: String, stub: String)

    /// 연출이 끝나는 시각(초).
    var duration: Float {
        switch self {
        case .celebrate: return 3.2
        case .reply: return 4.8
        case .send: return 3.8
        case .gift: return 4.3
        case .roadmap: return 4.3
        case .tip: return 6.4
        case .gradeUp: return 4.2
        case .beta: return 3.4
        }
    }

    /// 글(제목 · 단추)이 나오기 시작하는 시각.
    var textAt: Float {
        switch self {
        case .celebrate: return 2.1
        case .reply: return 3.9
        case .send: return 3.0
        case .gift: return 3.25
        case .roadmap: return .infinity
        case .tip: return 5.9
        case .gradeUp: return 3.3
        case .beta: return 2.6
        }
    }

    /// 화면 높이에서 글이 시작하는 자리(0...1).
    var textTop: CGFloat {
        if case .reply = self { return 0.64 }
        return 0.57
    }

    /// 끝에서 무대를 걷어 내며 서서히 사라지는 시간. 0 이면 남는다.
    var fadeOut: Float {
        if case .roadmap = self { return 0.8 }
        return 0
    }
}

// MARK: - 도형 · 재질

enum LeeoStageGeo {
    typealias M = LeeoStageMath

    /// 삼각형 그물. 법선은 셈해서 넣는다.
    static func mesh(_ p: [SIMD3<Float>], uv: [SIMD2<Float>]? = nil, _ idx: [UInt32]) -> SCNGeometry {
        var n = [SIMD3<Float>](repeating: .zero, count: p.count)
        var i = 0
        while i + 2 < idx.count {
            let a = Int(idx[i]), b = Int(idx[i + 1]), c = Int(idx[i + 2])
            let f = simd_cross(p[b] - p[a], p[c] - p[a])
            n[a] += f; n[b] += f; n[c] += f
            i += 3
        }
        var sources = [SCNGeometrySource(vertices: p.map { SCNVector3($0) }),
                       SCNGeometrySource(normals: n.map { SCNVector3(simd_length($0) > 0 ? simd_normalize($0) : SIMD3(0, 0, 1)) })]
        if let uv {
            sources.append(SCNGeometrySource(textureCoordinates: uv.map { CGPoint(x: CGFloat($0.x), y: CGFloat($0.y)) }))
        }
        return SCNGeometry(sources: sources, elements: [SCNGeometryElement(indices: idx, primitiveType: .triangles)])
    }

    /// 가로 nx · 세로 ny 칸의 판. `f(x, y)` 가 각 점의 자리를 정한다(x · y 는 −0.5...0.5).
    static func grid(_ nx: Int, _ ny: Int, _ f: (Float, Float) -> SIMD3<Float>) -> SCNGeometry {
        var p: [SIMD3<Float>] = [], uv: [SIMD2<Float>] = [], idx: [UInt32] = []
        for j in 0...ny {
            for i in 0...nx {
                let x = Float(i) / Float(nx) - 0.5, y = Float(j) / Float(ny) - 0.5
                p.append(f(x, y)); uv.append(SIMD2(x + 0.5, 0.5 - y))
            }
        }
        for j in 0..<ny {
            for i in 0..<nx {
                let a = UInt32(j * (nx + 1) + i), b = a + 1, c = a + UInt32(nx + 1), d = c + 1
                idx += [a, b, c, b, d, c]
            }
        }
        return mesh(p, uv: uv, idx)
    }

    /// 길을 따라가는 띠(리본 고리 · 꼬리). `f(s)` 는 가운데 자리와 반폭.
    static func strip(_ n: Int, _ f: (Float) -> (SIMD3<Float>, Float)) -> SCNGeometry {
        var p: [SIMD3<Float>] = [], idx: [UInt32] = []
        for i in 0...n {
            let (c, w) = f(Float(i) / Float(n))
            p.append(SIMD3(c.x, c.y, -w)); p.append(SIMD3(c.x, c.y, w))
            if i < n { let a = UInt32(i * 2); idx += [a, a + 2, a + 1, a + 1, a + 2, a + 3] }
        }
        return mesh(p, idx)
    }

    static func shape(_ path: CGPath, depth: CGFloat, chamfer: CGFloat = 0) -> SCNShape {
        #if canImport(UIKit)
        let b = UIBezierPath(cgPath: path)
        #else
        let b = NSBezierPath(cgPath: path)
        #endif
        // 기본값은 점 단위라 이 크기의 도형에서는 곡선이 각져 보인다.
        b.flatness = 0.003
        let s = SCNShape(path: b, extrusionDepth: depth)
        if chamfer > 0 { s.chamferRadius = chamfer; s.chamferMode = .both }
        return s
    }

    static func pbr(_ color: Any?, metal: CGFloat = 0, rough: CGFloat = 0.5, coat: CGFloat = 0, coatRough: CGFloat = 0.1,
                    double: Bool = false) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.metalness.contents = metal
        m.roughness.contents = rough
        if coat > 0 { m.clearCoat.contents = coat; m.clearCoatRoughness.contents = coatRough }
        m.isDoubleSided = double
        return m
    }

    /// 스스로 빛나는 판(빛 번짐 · 불꽃). 더해서 그리고, 깊이를 쓰지 않는다.
    static func light(_ image: Any?) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = image
        m.blendMode = .add
        m.writesToDepthBuffer = false
        m.readsFromDepthBuffer = false
        m.isDoubleSided = true
        return m
    }

    /// 그림의 일부만 쓰거나 되풀이해 깔 때의 변환 — 배율을 곱한 뒤 dy 만큼 내린다.
    static func uv(_ sx: Float, _ sy: Float, dy: Float = 0) -> SCNMatrix4 {
        SCNMatrix4(simd_float4x4(SIMD4(sx, 0, 0, 0), SIMD4(0, sy, 0, 0), SIMD4(0, 0, 1, 0), SIMD4(0, dy, 0, 1)))
    }

    static func node(_ g: SCNGeometry, _ m: SCNMaterial, at p: SIMD3<Float> = .zero, in parent: SCNNode? = nil) -> SCNNode {
        g.materials = [m]
        let n = SCNNode(geometry: g)
        n.simdPosition = p
        parent?.addChildNode(n)
        return n
    }
}

// MARK: - 무대

final class LeeoStage {
    typealias M = LeeoStageMath
    typealias Art = LeeoStageArt
    typealias Geo = LeeoStageGeo

    let kind: LeeoStageKind
    let scene = SCNScene()
    let cam = SCNNode()
    /// 끝난 뒤에도 흐르는 시간 — 카드가 떠서 숨 쉬듯 움직인다.
    var idle: Float = 0
    /// 기기 기울기(−1...1).
    var lean = SIMD2<Float>(0, 0)

    let keyLight = SCNLight(), fillLight = SCNLight()
    let root = SCNNode()
    var rng = LeeoStageRandom()
    private var drawScene: (Float) -> Void = { _ in }

    // 공용 소품
    let card = SCNNode()
    var cardMaterials: [SCNMaterial] = []
    let cardStar = SCNNode()
    let backGlow = SCNNode()
    let flareCore = SCNNode(), flareRing = SCNNode()
    let points = SCNNode()
    let confettiRoot = SCNNode()
    let sparkRoot = SCNNode()

    static let cardW: Float = 3, cardH: Float = 1.89

    init(_ kind: LeeoStageKind) {
        self.kind = kind
        scene.background.contents = Art.color(0.028, 0.022, 0.026)
        scene.lightingEnvironment.contents = Self.studio()
        scene.lightingEnvironment.intensity = 2.2
        scene.rootNode.addChildNode(root)

        let camera = SCNCamera()
        camera.fieldOfView = 30
        camera.projectionDirection = .vertical
        camera.zNear = 0.1
        camera.zFar = 80
        camera.wantsHDR = true
        camera.wantsExposureAdaptation = false
        camera.bloomThreshold = 0.9
        camera.bloomIntensity = 0.45
        camera.bloomBlurRadius = 10
        cam.camera = camera
        cam.simdPosition = SIMD3(0, 0, 14.93)
        scene.rootNode.addChildNode(cam)

        for (light, color, at) in [(keyLight, Art.hex("#fff1dd"), SIMD3<Float>(-3, 5, 7)),
                                   (fillLight, Art.hex("#bcd0ff"), SIMD3<Float>(4, -1.5, 5))] {
            light.type = .directional
            light.color = color
            light.intensity = 0
            let n = SCNNode()
            n.light = light
            n.simdPosition = at
            n.simdLook(at: .zero)
            scene.rootNode.addChildNode(n)
        }

        buildBackdrop()
        switch kind {
        case .celebrate(let app, let tier, let grade):
            buildCard(app: app, tier: tier, grade: grade); buildPoints(); buildConfetti(); buildSparks()
            drawScene = sceneCelebrate()
        case .gift(let app, let tier, let grade):
            buildCard(app: app, tier: tier, grade: grade); buildConfetti(); buildSparks()
            drawScene = sceneGift()
        case .reply(let lines):
            buildSparks()
            drawScene = sceneReply(lines)
        case .send(let lines):
            buildSparks()
            drawScene = sceneSend(lines)
        case .roadmap(let title, let frames):
            drawScene = sceneRoadmap(title: title, frames: frames)
        case .tip(let credits):
            buildSparks()
            drawScene = sceneTip(credits)
        case .gradeUp(let app, let fromTier, let from, let tier, let to):
            buildCard(app: app, tier: tier, grade: to); buildConfetti(); buildSparks()
            drawScene = sceneGradeUp(app: app, fromTier: fromTier, from: from)
        case .beta(let app, let title, let stub):
            buildSparks()
            drawScene = sceneBeta(app: app, title: title, stub: stub)
        }
        draw(0)
    }

    /// 시각 t(초)의 한 장면을 놓는다.
    func draw(_ t: Float) {
        card.isHidden = true
        points.isHidden = true
        sparkRoot.isHidden = true
        confettiRoot.isHidden = true
        flare(SIMD3(0, 0, 0), 0)
        keyLight.intensity = 0
        fillLight.intensity = 0
        glow(0)
        cam.simdPosition = SIMD3(0, 0, 14.93)
        drawScene(t)
    }

    /// 조명 세기 — 시안의 값(1 안팎)을 SceneKit 단위로 옮긴다.
    func lights(_ key: Float, _ fill: Float) {
        keyLight.intensity = CGFloat(key * 430)
        fillLight.intensity = CGFloat(fill * 430)
    }

    func shake(_ u: Float, _ a: Float) {
        guard u > 0 else { return }
        let s = exp(-9 * u) * a
        cam.simdPosition.x += sin(u * 46) * s
        cam.simdPosition.y += cos(u * 39) * s
    }

    // MARK: 스튜디오 조명 (금속에 비치는 것)

    private static func studio() -> CGImage? {
        Art.image(1024, 512) { g in
            g.setFillColor(Art.color(0.2, 0.17, 0.15)); g.fill(CGRect(x: 0, y: 0, width: 1024, height: 512))
            // 위에서 내리는 넓은 판, 양옆의 세로 판, 아래의 따뜻한 바닥 빛.
            let boxes: [(CGRect, CGColor)] = [
                (CGRect(x: 60, y: 40, width: 400, height: 70), Art.color(1, 0.97, 0.92)),
                (CGRect(x: 600, y: 60, width: 300, height: 50), Art.color(1, 0.95, 0.9)),
                (CGRect(x: 150, y: 150, width: 46, height: 250), Art.color(1, 0.96, 0.92)),
                (CGRect(x: 480, y: 170, width: 70, height: 210), Art.color(1, 0.8, 0.58)),
                (CGRect(x: 800, y: 140, width: 40, height: 260), Art.color(0.95, 0.93, 0.9)),
                (CGRect(x: 250, y: 430, width: 420, height: 50), Art.color(0.6, 0.4, 0.22))
            ]
            for (r, c) in boxes {
                g.setShadow(offset: .zero, blur: 24, color: c)
                g.setFillColor(c)
                g.fill(r)
            }
        }
    }

    // MARK: 뒤의 어둠과 빛

    private var glowY: Float = 1.05

    private func buildBackdrop() {
        let image = Art.pixels(384, 576) { u, v in
            let x = (u - 0.5) * 11, y = (v - 0.5) * 17, r = sqrt(x * x + y * y)
            let q = exp(-r * r * 0.13) * 0.5 + exp(-r * 0.62) * 0.3
            return SIMD4(1, 0.62, 0.27, q)
        }
        backGlow.geometry = SCNPlane(width: 11, height: 17)
        backGlow.geometry?.materials = [Geo.light(image)]
        backGlow.renderingOrder = -5
        root.addChildNode(backGlow)

        let core = Art.pixels(256, 256) { u, v in
            let x = u - 0.5, y = v - 0.5, r = sqrt(x * x + y * y) * 12
            let c = exp(-r * r * 0.55) * 0.9 + exp(-r * 0.95) * 0.55
            let s = exp(-abs(y) * 12 * 16) * exp(-abs(x) * 12 * 0.62) * 1.3
            let edge = 1 - M.cl((sqrt(x * x + y * y) - 0.3) / 0.2)
            return SIMD4(1, 0.86, 0.62, min(1, c + s) * edge)
        }
        let ring = Art.pixels(256, 256) { u, v in
            let x = u - 0.5, y = v - 0.5, r = sqrt(x * x + y * y) * 2
            return SIMD4(1, 0.76, 0.42, exp(-pow((r - 0.8) * 16, 2)))
        }
        for (n, image) in [(flareCore, core), (flareRing, ring)] {
            n.geometry = SCNPlane(width: 12, height: 12)
            n.geometry?.materials = [Geo.light(image)]
            n.renderingOrder = 20
            root.addChildNode(n)
        }
    }

    /// 뒤에서 번지는 따뜻한 빛. g 는 세기, cy 는 높이.
    func glow(_ g: Float, cy: Float = 1.05) {
        backGlow.isHidden = g < 0.003
        backGlow.opacity = CGFloat(min(1, g * 0.75))
        backGlow.simdPosition = SIMD3(0, cy, -4)
    }

    /// 임팩트의 빛 번짐. k 는 세기, w 는 퍼져 나가는 고리(1 이면 없음), s 는 크기.
    func flare(_ p: SIMD3<Float>, _ k: Float, _ w: Float = 1, _ s: Float = 1) {
        flareCore.isHidden = k < 0.003
        flareCore.simdPosition = p
        flareCore.simdScale = SIMD3(repeating: s)
        flareCore.opacity = CGFloat(min(1, k))
        flareRing.isHidden = w > 0.999 || w <= 0
        flareRing.simdPosition = p
        // 고리 그림의 반지름은 판 폭의 0.4 — 시안의 반지름 w × 3.6 에 맞춘다.
        flareRing.simdScale = SIMD3(repeating: max(0.001, w * 3.6 / 4.8 * s))
        flareRing.opacity = CGFloat((1 - w) * 0.5)
    }

    // MARK: 금속 회원 카드

    private func buildCard(app: String, tier: String, grade: LeeoCardGrade) {
        cardMaterials = makeCard(card, star: cardStar, app: app, tier: tier, grade: grade)
    }

    /// 빈 노드에 금속 카드를 짓고, 그 재질들을 돌려준다.
    func makeCard(_ card: SCNNode, star cardStar: SCNNode, app: String, tier: String, grade: LeeoCardGrade) -> [SCNMaterial] {
        let tones: (String, String, String, String)
        switch grade {
        case .bronze: tones = ("#eab58a", "#c98250", "#93562a", "#3a1c08")
        case .silver: tones = ("#f1f3f6", "#c6ccd4", "#8f97a2", "#262a31")
        case .gold: tones = ("#f3cf87", "#dba94e", "#b87f2b", "#3b2104")
        case .platinum: tones = ("#f6f8fc", "#d6dde9", "#a3aec2", "#232a3a")
        }
        let tw = 1536, th = 968
        func face(_ front: Bool) -> CGImage? {
            Art.image(tw, th) { g in
                let W = CGFloat(tw), H = CGFloat(th)
                if let grad = CGGradient(colorsSpace: Art.space, colors: [Art.hex(tones.0), Art.hex(tones.1), Art.hex(tones.2)] as CFArray,
                                         locations: [0, 0.5, 1]) {
                    g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: W, y: H), options: [])
                }
                // 지폐의 물결무늬
                g.setStrokeColor(Art.color(1, 0.96, 0.84, 0.2)); g.setLineWidth(3)
                for j in 0..<34 {
                    let path = CGMutablePath()
                    for i in 0...180 {
                        let a = CGFloat(i) * 2 * .pi / 180
                        let q = 120 + CGFloat(j) * 27 + sin(a * 12 + CGFloat(j) * 0.42) * (16 + CGFloat(j) * 0.9)
                        let pt = CGPoint(x: W * 0.7 + cos(a) * q, y: H * 0.52 + sin(a) * q)
                        if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                    }
                    g.addPath(path); g.strokePath()
                }
                g.setStrokeColor(Art.hex(tones.3, 0.5)); g.setLineWidth(3)
                g.addPath(CGPath(roundedRect: CGRect(x: 34, y: 34, width: W - 68, height: H - 68), cornerWidth: 56, cornerHeight: 56, transform: nil))
                g.strokePath()
                guard front else { return }
                // 눌러 찍은 글 — 아래에 밝은 그림자를 먼저 놓는다.
                for (dy, c) in [(CGFloat(4), Art.color(1, 0.97, 0.86, 0.8)), (CGFloat(0), Art.hex(tones.3))] {
                    Art.text(g, app, x: 96, y: 158 + dy, size: 82, color: c, fit: W - 420)
                    Art.text(g, tier, x: 84, y: H - 108 + dy, size: 250, color: c, fit: W - 200)
                    Art.text(g, grade.title, x: W - 172, y: 342 + dy, size: 60, color: c, align: 0.5, fit: 260)
                }
            }
        }
        let W = CGFloat(Self.cardW), H = CGFloat(Self.cardH), bevel: CGFloat = 0.022, depth: CGFloat = 0.074
        let body = Geo.pbr(Art.hex(tones.1), metal: 1, rough: 0.16, coat: 0.6)
        Geo.node(Geo.shape(Art.roundedRect(W, H, 0.17), depth: depth, chamfer: bevel), body, in: card)
        var faces: [SCNMaterial] = []
        for front in [true, false] {
            let m = Geo.pbr(face(front), metal: 1, rough: 0.3, coat: 0.7, coatRough: 0.08)
            let plane = SCNPlane(width: W - 2 * bevel, height: H - 2 * bevel)
            plane.cornerRadius = 0.17 - bevel
            plane.cornerSegmentCount = 12
            let n = Geo.node(plane, m, at: SIMD3(0, 0, Float(depth / 2 + 0.002) * (front ? 1 : -1)), in: card)
            if !front { n.simdEulerAngles.y = .pi }
            faces.append(m)
        }
        let star = Geo.pbr(Art.hex("#fff0c4"), metal: 1, rough: 0.1, coat: 1)
        cardStar.geometry = Geo.shape(Art.star(0.16, 0.082), depth: 0.05, chamfer: 0.018)
        cardStar.geometry?.materials = [star]
        cardStar.simdPosition = SIMD3(Self.cardW / 2 - 0.336, Self.cardH / 2 - 0.37, Float(depth / 2) + 0.02)
        card.addChildNode(cardStar)
        let materials = [body] + faces + [star]
        for m in materials { m.emission.contents = Art.color(1, 0.72, 0.36) }
        root.addChildNode(card)
        return materials
    }

    /// 카드의 밝기(0 어둠 속의 윤곽 ... 1 다 드러남)와 드러난 정도.
    func cardLook(shown: Float, bright: Float) {
        card.opacity = CGFloat(shown)
        for m in cardMaterials {
            m.diffuse.intensity = CGFloat(0.12 + 0.88 * bright)
            m.emission.intensity = CGFloat((1 - bright) * 0.35)
        }
    }

    // MARK: 모여드는 빛 입자

    private struct Mote { var from: SIMD3<Float>; var to: SIMD3<Float>; var at: Float; var span: Float; var size: Float; var phase: Float }
    private var motes: [Mote] = []
    private var moteIndex: [UInt32] = []

    private func buildPoints() {
        for _ in 0..<2600 {
            let a = rng.next(0, 6.283), q = rng.next(2.2, 5.5)
            let from = SIMD3(cos(a) * q, sin(a) * q * 1.3, rng.next(-3, 3))
            let y = rng.next(-0.5, 0.5)
            let to = SIMD3(rng.next(-0.5, 0.5) * Self.cardW, y * Self.cardH, rng.next(-0.03, 0.03))
            motes.append(Mote(from: from, to: to, at: 0.32 + (y + 0.5) * 0.5 + rng.next(0, 0.14), span: rng.next(0.45, 0.75),
                              size: pow(rng.next(0.5, 1), 2), phase: rng.next(0, 6.28)))
        }
        moteIndex = (0..<UInt32(motes.count)).map { $0 }
        points.renderingOrder = 10
        root.addChildNode(points)
    }

    /// 흩어져 있던 빛이 소용돌이치며 카드 모양으로 모인다.
    func gather(_ t: Float) {
        points.isHidden = false
        let m = card.simdWorldTransform
        var p = [SCNVector3](), c = [Float]()
        p.reserveCapacity(motes.count); c.reserveCapacity(motes.count * 3)
        for q in motes {
            let k = M.cl((t - q.at + 0.3) / q.span)
            var s = k * k * (3 - 2 * k); s *= s
            let w = (1 - s) * 1.2 + s * 3, cw = cos(w), sw = sin(w)
            var v = SIMD3(cw * q.from.x - sw * q.from.y, sw * q.from.x + cw * q.from.y + 1.05, q.from.z)
            let f = simd_mul(m, SIMD4(q.to, 1))
            v = v + (SIMD3(f.x, f.y, f.z) - v) * s
            let inK = M.cl(k / 0.25), outK = M.cl((k - 0.93) / 0.07)
            let a = inK * inK * (3 - 2 * inK) * (1 - outK * outK * (3 - 2 * outK)) * max(0, 0.45 + 0.55 * sin(q.phase + t * 9)) * (0.5 + 0.5 * q.size)
            p.append(SCNVector3(v))
            c += [a, 0.8 * a, 0.48 * a]
        }
        let colors = c.withUnsafeBufferPointer { Data(buffer: $0) }
        let element = SCNGeometryElement(indices: moteIndex, primitiveType: .point)
        element.pointSize = 0.07
        element.minimumPointScreenSpaceRadius = 1
        element.maximumPointScreenSpaceRadius = 3.5
        let g = SCNGeometry(sources: [SCNGeometrySource(vertices: p),
                                      SCNGeometrySource(data: colors, semantic: .color, vectorCount: motes.count, usesFloatComponents: true,
                                                        componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: 12)],
                            elements: [element])
        g.materials = [Geo.light(Art.color(1, 1, 1))]
        points.geometry = g
    }

    // MARK: 콘페티 — 휘어진 금박, 원형 조각, 말린 리본, 별

    private struct Bit {
        var node: SCNNode
        var rain: Bool
        var p: SIMD3<Float>, v: SIMD3<Float>
        var d: Float, k: Float, g: Float, w: Float, f: Float, h: Float
        var r: SIMD3<Float>, o: SIMD3<Float>, s: Float
    }
    private var bits: [Bit] = []

    private func buildConfetti() {
        let palette = ["#f6c65c", "#f6c65c", "#ffe6b0", "#ffe6b0", "#f2a48f", "#fff3ea", "#d8415c"]
        let unique = Array(Set(palette)).sorted()
        func material(_ hex: String, rough: CGFloat) -> SCNMaterial {
            let m = Geo.pbr(Art.hex(hex), metal: 0.92, rough: rough, double: true)
            m.emission.contents = Art.hex("#3a2412"); m.emission.intensity = 0.5
            return m
        }
        let kinds: [(() -> SCNGeometry, Int)] = [
            ({ Geo.grid(2, 8) { x, y in SIMD3(x * 0.075, y * 0.12, pow(y * 0.12, 2) * 6 - x * 0.075 * y * 0.12 * 2) } }, 150),
            ({ Geo.grid(6, 6) { x, y in
                // 네모 칸을 동그라미로 눌러 편다.
                let u = x * 2, v = y * 2
                let cx = u * sqrt(1 - v * v / 2) * 0.045, cy = v * sqrt(1 - u * u / 2) * 0.045
                return SIMD3(cx, cy, (cx * cx + cy * cy) * 4) } }, 120),
            ({ Geo.grid(1, 56) { x, y in
                let a = y * 15, q = 0.055 + 0.02 * y, w = x * 0.04
                return SIMD3(cos(a) * q, y * 0.42 + w * 0.9, sin(a) * q) } }, 42),
            ({ Geo.shape(Art.star(0.05, 0.024), depth: 0.014, chamfer: 0.005) }, 46)
        ]
        for (j, kind) in kinds.enumerated() {
            // 색마다 도형을 하나씩 — 같은 색 조각은 한 도형을 같이 쓴다.
            var byColor: [String: SCNGeometry] = [:]
            for hex in unique {
                let g = kind.0()
                g.materials = [material(hex, rough: j == 2 ? 0.3 : 0.2)]
                byColor[hex] = g
            }
            for i in 0..<kind.1 {
                let rain = i % 4 == 3, a = rng.next(0, 6.283), v = rng.next(4, 15), up = rng.next(-0.25, 1)
                let hex = palette[min(6, Int(rng.next(0, 7)))]
                let node = SCNNode(geometry: byColor[hex])
                confettiRoot.addChildNode(node)
                let x = rain ? rng.next(-2.2, 2.2) : rng.next(-0.9, 0.9)
                let y = rain ? rng.next(4.6, 5.4) : 1.05 + rng.next(-0.5, 0.5)
                let z = rain ? rng.next(-2, 2.4) : rng.next(-0.6, 0.1)
                let d = rain ? rng.next(0.35, 2.6) : rng.next(0, 0.07)
                let vz = rng.next(-0.35, 0.85)
                let k = rng.next(2.1, 3.3), gg = rng.next(1.5, 2.9) * (j == 2 ? 0.75 : 1)
                let w = rng.next(0.05, 0.24), f = rng.next(1.1, 2.6), h = rng.next(0, 6.28)
                let r = SIMD3(rng.next(-5, 5), rng.next(-6, 6), rng.next(-3, 3))
                let o = SIMD3(rng.next(0, 6), rng.next(0, 6), rng.next(0, 6))
                bits.append(Bit(node: node, rain: rain, p: SIMD3(x, y, z),
                                v: SIMD3(cos(a) * v * 0.62, rain ? 0 : up * v * 0.95 + 2, rain ? 0 : vz * v * 0.55),
                                d: d, k: k, g: gg, w: w, f: f, h: h, r: r, o: o, s: rng.next(0.75, 1.25)))
            }
        }
        root.addChildNode(confettiRoot)
    }

    /// 터져 나가 천천히 내려앉는 조각. t 는 터진 뒤 지난 시간, oy 는 터지는 높이를 옮긴다.
    func confetti(_ t: Float, oy: Float = 0) {
        confettiRoot.isHidden = t <= 0
        guard t > 0 else { return }
        for c in bits {
            let a = t - c.d
            guard a > 0 else { c.node.isHidden = true; continue }
            c.node.isHidden = false
            let e = (1 - exp(-c.k * a)) / c.k, vt = c.g / c.k, sway = min(1, a)
            c.node.simdPosition = SIMD3(c.p.x + c.v.x * e + sin(a * c.f + c.h) * c.w * sway,
                                        c.p.y + (c.rain ? 0 : oy) + (c.v.y + vt) * e - vt * a,
                                        min(3.6, c.p.z + c.v.z * e) + cos(a * c.f * 0.8 + c.h) * c.w * sway)
            let q = a * 0.55 + (1 - exp(-2.2 * a)) * 1.1
            c.node.simdEulerAngles = c.o + c.r * q
            c.node.simdScale = SIMD3(repeating: c.s * M.cl(a * 9))
        }
    }

    // MARK: 불꽃 줄기

    private struct Spark { var node: SCNNode; var a: Float; var v: Float; var k: Float; var w: Float; var z: Float }
    private var sparkList: [Spark] = []

    private func buildSparks() {
        let image = Art.pixels(128, 32) { u, v in
            let edge = 1 - M.cl((u - 0.93) / 0.07)
            return SIMD4(1, 0.8, 0.5, min(1, u * u * edge * exp(-pow((v - 0.5) * 5, 2)) * 1.5))
        }
        let m = Geo.light(image)
        let plane = SCNPlane(width: 1, height: 1)
        plane.materials = [m]
        for _ in 0..<110 {
            let n = SCNNode(geometry: plane)
            n.renderingOrder = 11
            sparkRoot.addChildNode(n)
            sparkList.append(Spark(node: n, a: rng.next(0, 6.283), v: rng.next(3, 17), k: rng.next(3, 5), w: rng.next(0.012, 0.032), z: rng.next(-0.5, 1.5)))
        }
        root.addChildNode(sparkRoot)
    }

    /// 임팩트에서 사방으로 튀는 불꽃. t 는 터진 뒤 지난 시간.
    func sparks(_ t: Float, at o: SIMD3<Float> = SIMD3(0, 1.05, 0), _ s: Float = 1) {
        sparkRoot.isHidden = !(t > 0 && t < 1.1)
        guard !sparkRoot.isHidden else { return }
        sparkRoot.opacity = CGFloat(pow(1 - M.P(t, 0.15, 1.1), 2))
        for c in sparkList {
            func d(_ q: Float) -> Float { q <= 0 ? 0 : c.v * (1 - exp(-c.k * q)) / c.k }
            let b = d(t) + 0.5, l = max(0.02, b - d(t - 0.09) - 0.4), m = b - l / 2
            c.node.simdPosition = SIMD3(o.x + cos(c.a) * m * s, o.y + (sin(c.a) * m - 0.5 * t * t) * s, o.z + c.z * s)
            c.node.simdEulerAngles = SIMD3(0, 0, c.a)
            c.node.simdScale = SIMD3(l * s, c.w * s, 1)
        }
    }
}
#endif
