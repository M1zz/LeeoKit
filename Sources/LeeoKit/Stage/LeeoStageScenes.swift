//
//  LeeoStageScenes.swift
//  LeeoKit
//
//  무대(`LeeoStage`)의 여덟 장면. 장면마다 소품을 만들고, 시각 t 의 한 장면을 놓는 함수를 돌려준다.
//
//   1. 축하        — 정적 → 빛이 모임 → 임팩트 → 카드 공개 → 콘페티
//   2. 답장 도착   — 봉투가 날아옴 → 봉인이 떨어짐 → 편지가 펼쳐짐 → 글이 써짐
//   3. 의견 보내기 — 쓴 글이 접힘 → 봉투에 들어감 → 봉인이 찍힘 → 날아감
//   4. 선물 열기   — 상자가 떨어짐 → 리본이 풀림 → 뚜껑이 날아감 → 카드가 올라옴
//   5. 앞으로 만들 기능 — 암전 → 필름이 지나감 → 제목에서 멈춤 → 목록
//   6. 팁 감사     — 암전 → 크레딧이 올라감 → 마지막 이름(당신)에서 멈춤
//   7. 등급 승급   — 쓰던 카드가 달아오름 → 녹음 → 담금질 → 새 금속
//   8. 베타 초대   — 입장권이 날아옴 → 절취선이 당겨짐 → 뜯김
//

#if canImport(SceneKit) && !os(watchOS) && !os(visionOS)
import SceneKit
import simd

extension LeeoStage {

    // MARK: - 1. 축하

    func sceneCelebrate() -> (Float) -> Void {
        let hit: Float = 1.45
        return { [unowned self] t in
            let u = t - hit, h = max(0, u), k = M.P(t, 0.35, 2.75), settle = M.P(t, 2, 3.2)
            let s = u < 0 ? M.mix(0.8, 1.13, pow(M.P(t, 0.35, hit), 3)) : 1 + 0.13 * exp(-4.6 * h) * cos(h * 5.2)
            card.simdScale = SIMD3(repeating: s)
            card.simdPosition = SIMD3(0, 1.05 + sin(idle * 0.9) * 0.025 * settle + (1 - M.sm(M.P(t, 0.35, 1.6))) * -0.35, 0)
            card.simdEulerAngles = SIMD3(-0.32 * pow(1 - k, 2) + (lean.y * 0.3 + cos(idle * 0.6) * 0.05) * settle,
                                         -14 * pow(1 - k, 4.4) + (lean.x * 0.42 + sin(idle * 0.8) * 0.13) * settle,
                                         0.13 * pow(1 - k, 2))
            card.isHidden = t <= 0.36
            cardLook(shown: M.sm(M.P(t, 0.5, 1.38)), bright: u < 0 ? 0.05 + 0.1 * M.P(t, 1, hit) : M.mix(0.15, 1, M.out(M.P(u, 0, 0.22))))
            cardStar.isHidden = t <= 1.25
            glow(0.28 * M.sm(M.P(t, 0.4, hit)) + (u > 0 ? M.mix(1.5, 0.72, M.out(M.P(u, 0, 1.4))) * M.P(u, 0, 0.05) : 0))
            if t > 1, t < 2.9 {
                flare(SIMD3(0, 1.05, 1.3),
                      u < 0 ? 0.32 * pow(M.P(t, 1, hit), 3) : M.mix(0.32, 1, M.P(u, 0, 0.045)) * exp(-4.4 * max(0, u - 0.045)),
                      u < 0 ? 1 : M.out(M.P(u, 0, 0.85)))
            }
            if t > 0.02, t < 1.75 { gather(t) }
            confetti(u)
            sparks(u)
            cam.simdPosition.z = M.mix(16.6, 14.93, M.sm(M.P(t, 0.2, 2.4)))
            shake(u, 0.05)
        }
    }

    // MARK: - 봉투와 편지

    struct Mail {
        let envelope = SCNNode(), flap = SCNNode(), seal = SCNNode(), letter = SCNNode()
        let top = SCNNode(), bottom = SCNNode()
        var rows: [(node: SCNNode, plane: SCNPlane, material: SCNMaterial)] = []

        /// 편지를 접는다(0 펼침 ... 1 접힘). a 는 위쪽 장, b 는 아래쪽 장.
        func fold(_ a: Float, _ b: Float) {
            top.simdEulerAngles.x = a * 0.997 * .pi
            bottom.simdEulerAngles.x = -b * 0.9985 * .pi
        }

        /// 글이 한 줄씩 써진다(0 빈 종이 ... 1 다 씀).
        func ink(_ k: Float) {
            for (i, row) in rows.enumerated() {
                let q = LeeoStageMath.cl((k * Float(rows.count) - Float(i)) * 1.15)
                row.node.isHidden = q <= 0.001
                guard q > 0.001 else { continue }
                // 왼쪽부터 드러난다 — 판을 줄이고 그림도 그만큼만 보여 준다.
                row.plane.width = CGFloat(2.5 * q)
                row.node.simdPosition.x = -1.25 + 1.25 * q
                row.material.diffuse.contentsTransform = Geo.uv(q, 1)
            }
        }
    }

    static let far = SIMD3<Float>(2, 6.2, -26)
    static let flapOpen: Float = -1.08 * .pi

    func mail(_ lines: [String]) -> Mail {
        var m = Mail()
        var seed = LeeoStageRandom()
        let fibre = Art.image(256, 256) { g in
            g.setFillColor(Art.hex("#f0e3c9")); g.fill(CGRect(x: 0, y: 0, width: 256, height: 256))
            for _ in 0..<420 {
                g.setStrokeColor(Art.color(0.45, 0.36, 0.22, CGFloat(seed.next(0.02, 0.09))))
                let x = CGFloat(seed.next(0, 256)), y = CGFloat(seed.next(0, 256))
                g.move(to: CGPoint(x: x, y: y)); g.addLine(to: CGPoint(x: x + CGFloat(seed.next(-18, 18)), y: y + CGFloat(seed.next(-5, 5)))); g.strokePath()
            }
        }
        func paper(_ tint: String) -> SCNMaterial {
            let p = Geo.pbr(fibre, rough: 0.8)
            p.multiply.contents = Art.hex(tint)
            p.diffuse.wrapS = .repeat; p.diffuse.wrapT = .repeat
            return p
        }
        let liner = Art.image(128, 128) { g in
            g.setFillColor(Art.hex("#7a1226")); g.fill(CGRect(x: 0, y: 0, width: 128, height: 128))
            g.setFillColor(Art.hex("#e7bf68"))
            for (x, y) in [(32, 32), (96, 96), (96, 32), (32, 96)] {
                g.saveGState(); g.translateBy(x: CGFloat(x), y: CGFloat(y)); g.rotate(by: .pi / 4)
                g.fill(CGRect(x: -7, y: -7, width: 14, height: 14)); g.restoreGState()
            }
        }
        let lining = Geo.pbr(liner, metal: 0.4, rough: 0.42, double: true)
        lining.diffuse.wrapS = .repeat; lining.diffuse.wrapT = .repeat
        lining.diffuse.contentsTransform = Geo.uv(3, 3)

        let e = m.envelope
        func add(_ path: CGPath, _ mat: SCNMaterial, z: Float, depth: CGFloat = 0.012, in parent: SCNNode) {
            Geo.node(Geo.shape(path, depth: depth, chamfer: depth > 0 ? 0.004 : 0), mat, at: SIMD3(0, 0, z), in: parent)
        }
        add(Art.roundedRect(3, 2, 0.03), paper("#ffffff"), z: -0.024, in: e)
        let inner = SCNPlane(width: 2.92, height: 1.92)
        Geo.node(inner, lining, at: SIMD3(0, 0, -0.016), in: e)
        add(Art.polygon([(-1.5, -1), (0.06, -0.02), (-1.5, 1)]), paper("#f1e3c9"), z: 0.04, in: e)
        add(Art.polygon([(1.5, -1), (1.5, 1), (-0.06, -0.02)]), paper("#f1e3c9"), z: 0.04, in: e)
        add(Art.polygon([(-1.5, -1), (1.5, -1), (0, 0.2)]), paper("#fffaf0"), z: 0.054, in: e)

        m.flap.simdPosition = SIMD3(0, 1, 0.078)
        e.addChildNode(m.flap)
        let tip = CGMutablePath()
        tip.move(to: CGPoint(x: -1.5, y: 0)); tip.addLine(to: CGPoint(x: 1.5, y: 0)); tip.addLine(to: CGPoint(x: 0.2, y: -1.1))
        tip.addQuadCurve(to: CGPoint(x: -0.2, y: -1.1), control: CGPoint(x: 0, y: -1.24)); tip.closeSubpath()
        add(tip, paper("#ffffff"), z: 0, in: m.flap)
        add(tip, lining, z: -0.009, depth: 0, in: m.flap)

        // 밀랍 봉인
        let wax = Geo.pbr(Art.hex("#a8162c"), rough: 0.36, coat: 0.55, coatRough: 0.25)
        let blob = SCNCylinder(radius: 0.225, height: 0.06)
        blob.radialSegmentCount = 40
        let disk = Geo.node(blob, wax, in: m.seal)
        disk.simdEulerAngles.x = .pi / 2
        disk.simdScale = SIMD3(1.05, 1, 0.96)
        let ridge = SCNTorus(ringRadius: 0.17, pipeRadius: 0.035)
        let rim = Geo.node(ridge, wax, at: SIMD3(0, 0, 0.03), in: m.seal)
        rim.simdEulerAngles.x = .pi / 2
        Geo.node(Geo.shape(Art.star(0.1, 0.045), depth: 0.03, chamfer: 0.008), wax, at: SIMD3(0, 0, 0.04), in: m.seal)
        m.seal.simdPosition = SIMD3(0, -0.98, 0.03)
        m.flap.addChildNode(m.seal)

        // 편지 — 세 번 접는 종이. 한 장에 세 줄씩 들어간다.
        let sheet = Art.image(1000, 1380) { g in
            g.setFillColor(Art.hex("#fbf6ea")); g.fill(CGRect(x: 0, y: 0, width: 1000, height: 1380))
            for _ in 0..<900 {
                g.setFillColor(Art.color(0.47, 0.38, 0.24, CGFloat(seed.next(0, 0.05))))
                g.fill(CGRect(x: CGFloat(seed.next(0, 1000)), y: CGFloat(seed.next(0, 1380)), width: CGFloat(seed.next(1, 3)), height: CGFloat(seed.next(1, 3))))
            }
            g.setStrokeColor(Art.hex("#c9a35a")); g.setLineWidth(3)
            g.move(to: CGPoint(x: 110, y: 100)); g.addLine(to: CGPoint(x: 440, y: 100))
            g.move(to: CGPoint(x: 560, y: 100)); g.addLine(to: CGPoint(x: 890, y: 100)); g.strokePath()
            g.setFillColor(Art.hex("#c9a35a")); g.saveGState(); g.translateBy(x: 500, y: 100)
            g.addPath(Art.star(30, 13)); g.fillPath(); g.restoreGState()
        }
        let rowsPerPanel = 3, rowH: Float = 1.15 / 3
        func panel(_ index: Int, in parent: SCNNode, y: Float) {
            let mat = Geo.pbr(sheet, rough: 0.9, double: true)
            mat.diffuse.intensity = 0.86
            mat.diffuse.contentsTransform = Geo.uv(1, 1.0 / 3, dy: Float(index) / 3)
            let node = Geo.node(SCNPlane(width: 2.5, height: 1.15), mat, at: SIMD3(0, y, 0), in: parent)
            for r in 0..<rowsPerPanel {
                // 맨 위 한 줄은 머리 장식 자리다.
                let line = index * rowsPerPanel + r - 1
                guard line >= 0, line < lines.count else { continue }
                let image = Art.image(1000, 153) { g in
                    Art.text(g, lines[line], x: 120, y: 104, size: 76, color: Art.color(0.07, 0.09, 0.22), fit: 780)
                }
                let ink = SCNMaterial()
                ink.lightingModel = .constant
                ink.diffuse.contents = image
                ink.writesToDepthBuffer = false
                let plane = SCNPlane(width: 2.5, height: CGFloat(rowH))
                let row = Geo.node(plane, ink, at: SIMD3(0, (1 - Float(r)) * rowH, 0.004), in: node)
                row.renderingOrder = 2
                m.rows.append((row, plane, ink))
            }
        }
        panel(1, in: m.letter, y: 0)
        m.top.simdPosition = SIMD3(0, 0.575, 0.012)
        m.bottom.simdPosition = SIMD3(0, -0.575, 0.004)
        m.letter.addChildNode(m.top); m.letter.addChildNode(m.bottom)
        panel(0, in: m.top, y: 0.575)
        panel(2, in: m.bottom, y: -0.575)
        // 줄 순서는 위에서 아래로 — 만든 순서(가운데 · 위 · 아래)를 바로잡는다.
        m.rows.sort { a, b in a.node.simdWorldPosition.y > b.node.simdWorldPosition.y }
        root.addChildNode(e); root.addChildNode(m.letter)
        return m
    }

    // MARK: - 2. 답장 도착

    func sceneReply(_ lines: [String]) -> (Float) -> Void {
        let m = mail(lines), tb: Float = 1.95, far = Self.far
        return { [unowned self] t in
            let k = M.out(M.P(t, 0.35, 1.5)), e = m.envelope, hb = t - tb
            let sink = pow(M.P(t, 3, 3.85), 2), settle = M.P(t, 3.7, 4.4)
            lights(1.35, 0.4)
            e.isHidden = !(t > 0.35 && t < 3.9)
            e.simdPosition = SIMD3(M.mix(far.x, 0, k) - sin(k * .pi) * 0.9, M.mix(far.y, 1, k) - 8 * sink, M.mix(far.z, 0, k))
            e.simdEulerAngles = SIMD3((1 - k) * -0.9 - sink * 0.6, pow(1 - k, 2) * 7, (1 - k) * 0.7)
            e.simdScale = SIMD3(repeating: 1 + 0.07 * M.spr(t - 1.5, 9, 5))
            m.flap.simdEulerAngles.x = Self.flapOpen * M.out(M.P(t, 2.05, 2.6))
            m.seal.isHidden = hb >= 0.9
            if hb > 0 {
                m.seal.simdPosition = SIMD3(1.5 * hb, -0.98 + 1.4 * hb - 3.2 * hb * hb, 0.03 + 2.6 * hb)
                m.seal.simdEulerAngles = SIMD3(hb * 9, hb * 6, 0)
            } else {
                m.seal.simdPosition = SIMD3(0, -0.98, 0.03)
                m.seal.simdEulerAngles = .zero
            }
            m.seal.simdScale = SIMD3(repeating: 1 + 0.1 * pow(M.P(t, 1.6, tb), 2))
            if t < 0.7 { flare(far, 0.5 * sin(M.P(t, 0.1, 0.7) * .pi), 1, 2.4) }
            else if hb < 0 { flare(SIMD3(0, 1.02, 0.5), 0.14 * pow(M.P(t, 1.6, tb), 2), 1, 0.4) }
            else { flare(SIMD3(0, 1.02, 0.5), 0.3 * exp(-7 * hb), M.out(M.P(hb, 0, 0.6)), 0.42) }
            sparks(hb, at: SIMD3(0, 1.02, 0.2), 0.42)
            shake(hb, 0.03)
            glow(0.22 * M.sm(M.P(t, 0.3, 1.5)) + 0.6 * M.sm(M.P(t, 2.05, 2.8)), cy: 1.3)
            let r1 = M.sm(M.P(t, 2.5, 3.1)), k2 = M.sm(M.P(t, 3, 3.75))
            m.letter.isHidden = t <= 2
            m.fold(1 - M.out(M.P(t, 3.1, 3.65)), 1 - M.out(M.P(t, 3.25, 3.8)))
            m.letter.simdPosition = SIMD3(0, M.mix(0.75 + 1.75 * r1, 1.3, k2) + sin(idle * 0.9) * 0.03 * settle, M.mix(0, 1.2, k2))
            m.letter.simdEulerAngles = SIMD3(lean.y * 0.16 * settle, (lean.x * 0.26 + sin(idle * 0.7) * 0.05) * settle, 0)
            m.ink(M.P(t, 3.6, 4.75))
        }
    }

    // MARK: - 3. 의견 보내기

    func sceneSend(_ lines: [String]) -> (Float) -> Void {
        let m = mail(lines), ti: Float = 2.28, far = Self.far
        return { [unowned self] t in
            let e = m.envelope, hi = t - ti, fk = pow(M.P(t, 2.55, 3.45), 2.4)
            let toEnv = M.sm(M.P(t, 0.7, 1.3)), slide = M.sm(M.P(t, 1.3, 1.75)), sq = sin(M.P(t, 2.38, 2.6) * .pi)
            lights(1.35, 0.4)
            glow(0.3, cy: 1.3)
            m.fold(M.sm(M.P(t, 0.8, 1.25)), M.sm(M.P(t, 0.6, 1.05)))
            m.ink(1)
            m.letter.isHidden = t >= 2.08
            m.letter.simdPosition = SIMD3(0, M.mix(M.mix(M.mix(-5.5, 1.3, M.out(M.P(t, 0, 0.5))), 2.55, toEnv), 0.65, slide), M.mix(1.2, 0, toEnv))
            m.letter.simdEulerAngles = .zero
            e.isHidden = !(t > 0.75 && fk < 1)
            e.simdPosition = SIMD3(M.mix(0, far.x, fk) - sin(fk * .pi) * 0.9,
                                   M.mix(M.mix(-6.5, 0.9, M.out(M.P(t, 0.75, 1.35))) - 0.12 * sq, far.y, fk),
                                   M.mix(-0.3 * M.spr(hi, 14, 8), far.z, fk))
            e.simdEulerAngles = SIMD3(-fk * 0.9, fk * 6, fk * 0.7)
            e.simdScale = SIMD3(repeating: 1 - 0.05 * sq)
            m.flap.simdEulerAngles.x = Self.flapOpen * (1 - M.sm(M.P(t, 1.72, 2.08)))
            let s = pow(M.P(t, 2.08, ti), 3)
            m.seal.isHidden = t <= 2.08
            m.seal.simdPosition = SIMD3(0, -0.98, 0.03 + M.mix(2.6, 0, s))
            m.seal.simdEulerAngles = SIMD3(0, 0, M.mix(0.8, 0, s))
            m.seal.simdScale = SIMD3(repeating: M.mix(3, 1, s))
            if hi > 0, hi < 0.8 { flare(SIMD3(0, 0.92, 0.5), 0.28 * exp(-8 * hi), M.out(M.P(hi, 0, 0.55)), 0.42) }
            else if t > 3.2 { flare(far, 0.9 * exp(-2.6 * max(0, t - 3.45)) * M.P(t, 3.2, 3.45) + 0.16 + 0.07 * sin(idle * 2.2), 1, 2.4) }
            sparks(hi, at: SIMD3(0, 0.92, 0.2), 0.36)
            shake(hi, 0.035)
        }
    }

    // MARK: - 4. 선물 열기

    func sceneGift() -> (Float) -> Void {
        let box = SCNNode(), base: Float = 0.3
        root.addChildNode(box)
        let wrap = Art.image(128, 128) { g in
            g.setFillColor(Art.hex("#ece5d8")); g.fill(CGRect(x: 0, y: 0, width: 128, height: 128))
            g.setFillColor(Art.hex("#d9b871"))
            for (x, y) in [(32, 32), (96, 96)] {
                g.saveGState(); g.translateBy(x: CGFloat(x), y: CGFloat(y)); g.addPath(Art.star(10, 3, points: 4)); g.fillPath(); g.restoreGState()
            }
        }
        let paper = Geo.pbr(wrap, rough: 0.5, coat: 0.35, coatRough: 0.3)
        paper.diffuse.wrapS = .repeat; paper.diffuse.wrapT = .repeat
        paper.diffuse.contentsTransform = Geo.uv(2.4, 2.4)
        let ribbon = Geo.pbr(Art.hex("#c4173c"), metal: 0.15, rough: 0.36, double: true)
        func cube(_ w: CGFloat, _ h: CGFloat, _ l: CGFloat, _ mat: SCNMaterial, chamfer: CGFloat, in parent: SCNNode) {
            Geo.node(SCNBox(width: w, height: h, length: l, chamferRadius: chamfer), mat, in: parent)
        }
        cube(1.7, 1.25, 1.7, paper, chamfer: 0.06, in: box)
        let bodyBands = SCNNode(); box.addChildNode(bodyBands)
        cube(1.76, 1.24, 0.3, ribbon, chamfer: 0.01, in: bodyBands); cube(0.3, 1.24, 1.76, ribbon, chamfer: 0.01, in: bodyBands)
        // 뚜껑이 열리면 안에서 빛이 올라온다.
        let inside = SCNMaterial()
        inside.lightingModel = .constant
        inside.diffuse.contents = Art.color(1, 0.78, 0.4)
        let glowPlane = SCNPlane(width: 1.6, height: 1.6)
        glowPlane.cornerRadius = 0.08
        let glowNode = Geo.node(glowPlane, inside, at: SIMD3(0, 0.64, 0), in: box)
        glowNode.simdEulerAngles.x = -.pi / 2
        let lid = SCNNode(); box.addChildNode(lid)
        cube(1.84, 0.34, 1.84, paper, chamfer: 0.05, in: lid)
        let lidBands = SCNNode(); lid.addChildNode(lidBands)
        cube(1.9, 0.37, 0.3, ribbon, chamfer: 0.01, in: lidBands); cube(0.3, 0.37, 1.9, ribbon, chamfer: 0.01, in: lidBands)
        let bow = SCNNode(); bow.simdPosition.y = 0.2; lid.addChildNode(bow)
        for q in [Float(0), .pi] {
            let loop = Geo.strip(44) { s in
                let a = s * 2 * .pi
                return (SIMD3(0.4 * (1 - cos(a)), 0.22 * sin(a) + 0.16 * (1 - cos(a)), 0), 0.06 + 0.1 * sin(a / 2))
            }
            Geo.node(loop, ribbon, in: bow).simdEulerAngles.y = q
            let tail = Geo.strip(18) { s in (SIMD3(0.14 + s * 0.82, -0.03 - 0.3 * s * s, 0), 0.11 + 0.04 * s) }
            Geo.node(tail, ribbon, in: bow).simdEulerAngles.y = q + 0.75
        }
        let knot = Geo.node(SCNSphere(radius: 0.13), ribbon, at: SIMD3(0, 0.07, 0), in: bow)
        knot.simdScale = SIMD3(1, 0.8, 1.25)
        let beamImage = Art.pixels(96, 192) { u, v in
            let y = 1 - v, w = M.mix(0.1, 0.5, y), x = abs(u - 0.5) / w
            let edge0 = M.cl((y - 0.15) / 0.85), edge1 = M.cl(y / 0.05)
            return SIMD4(1, 0.82, 0.5, exp(-x * x * 2.4) * (1 - edge0 * edge0 * (3 - 2 * edge0)) * edge1)
        }
        let beam = Geo.node(SCNPlane(width: 3.4, height: 8), Geo.light(beamImage), in: root)
        beam.renderingOrder = 15

        let tl: Float = 0.85, tp: Float = 2.05
        return { [unowned self] t in
            let hl = t - tl, h = t - tp, hp = max(0, h), drop = M.P(t, 0.3, tl), q = M.spr(hl, 9, 7)
            let ant = pow(M.P(t, 1.55, tp), 2) * (h < 0 ? 1 : 0), un = M.sm(M.P(t, 1.1, 1.5)), off = M.sm(M.P(t, 1.3, 1.8)), settle = M.P(h, 1, 1.8)
            lights(1.7 * (1 - 0.6 * M.P(h, 0.3, 1.2)), 0.6)
            glow(0.25 * M.sm(M.P(t, 0.3, 1)) + 0.3 * ant + (h > 0 ? M.mix(1.4, 0.72, M.out(M.P(h, 0, 1.4))) : 0))
            let sy = 1 - 0.17 * q, sx = 1 + 0.09 * q
            let by = base + 7.5 * (1 - drop * drop) - (1 - sy) * 0.63 - 9 * pow(M.P(h, 0.45, 1.25), 2)
            box.isHidden = by <= -7
            box.simdPosition = SIMD3(sin(t * 61) * 0.02 * ant, by, 0)
            box.simdScale = SIMD3(sx, sy, sx)
            box.simdEulerAngles = SIMD3(0.42, -0.62, sin(t * 47) * 0.03 * ant)
            bow.isHidden = off >= 1; bodyBands.isHidden = off >= 1; lidBands.isHidden = off >= 1
            bow.simdPosition.y = 0.2 + un * 0.25 + off * 1.9
            bow.simdEulerAngles = SIMD3(off * 0.8, off * 2.2, 0)
            ribbon.transparency = CGFloat(1 - M.P(off, 0.08, 0.5))
            bodyBands.simdPosition.y = -off * 1.5
            lidBands.simdPosition.y = off * 1.9
            lidBands.simdEulerAngles = SIMD3(off * 0.8, off * 2.2, 0)
            lid.isHidden = hp >= 0.8
            lid.opacity = CGFloat(1 - M.P(hp, 0.5, 0.8))
            lid.simdPosition = SIMD3(1.6 * hp, 0.52 + abs(sin(t * 33)) * 0.05 * ant + 9 * hp - 6.5 * hp * hp, -2.2 * hp)
            lid.simdEulerAngles = SIMD3(hp * 7, hp * 3, hp * 5)
            glowNode.isHidden = h <= 0
            inside.diffuse.intensity = CGFloat(h > 0 ? M.mix(1, 0.45, M.P(h, 0.2, 1)) : 0)
            let bk = h > 0 ? 0.7 * M.P(h, 0, 0.08) * M.mix(1, 0, M.sm(M.P(h, 0.35, 1.25))) : 0
            beam.isHidden = bk < 0.003
            beam.opacity = CGFloat(bk)
            beam.simdPosition = SIMD3(0, by + 0.55 + 4, 0.4)
            if h < 0 { flare(SIMD3(0, by + 0.62, 0.9), 0.22 * ant, 1, 0.8) }
            else if h < 1.2 { flare(SIMD3(0, base + 0.7, 0.9), 0.5 * exp(-4.2 * max(0, h - 0.04)) * M.P(h, 0, 0.04), M.out(M.P(h, 0, 0.8)), 0.8) }
            sparks(h, at: SIMD3(0, base + 0.7, 0.2), 0.8)
            confetti(h - 0.05, oy: base + 0.5 - 1.05)
            shake(hl, 0.03); shake(h, 0.05)
            let ck = M.P(h, 0, 1.4)
            card.isHidden = h <= 0
            card.simdPosition = SIMD3(0, M.mix(base + 0.15, 2.3, M.out(M.P(h, 0, 0.55))) - 1.25 * M.sm(M.P(h, 0.55, 1.3)) + sin(idle * 0.9) * 0.025 * settle, 0.05)
            card.simdScale = SIMD3(repeating: M.mix(0.24, 1, M.sm(M.P(h, 0.05, 0.95))))
            card.simdEulerAngles = SIMD3(-0.5 * pow(1 - ck, 2) + (lean.y * 0.3 + cos(idle * 0.6) * 0.05) * settle,
                                         -13 * pow(1 - ck, 3.6) + (lean.x * 0.42 + sin(idle * 0.8) * 0.13) * settle,
                                         0.1 * pow(1 - ck, 2))
            cardLook(shown: 1, bright: 1)
            cardStar.isHidden = false
        }
    }

    // MARK: - 5. 앞으로 만들 기능

    func sceneRoadmap(title: String, frames items: [LeeoStageFilmFrame]) -> (Float) -> Void {
        // 카운트다운 3 · 2 · 1, 빈 칸, 제목, 항목들, 빈 칸 둘.
        enum Cell { case count(String), blank, text(LeeoStageFilmFrame, big: Bool) }
        let cells: [Cell] = [.count("3"), .count("2"), .count("1"), .blank, .text(LeeoStageFilmFrame(title: title), big: true)]
            + items.prefix(5).map { .text($0, big: false) } + [.blank, .blank]
        let n = cells.count, cream = Art.hex("#f3e7cf")
        let image = Art.image(640, 320 * n) { g in
            if let grad = CGGradient(colorsSpace: Art.space, colors: [Art.hex("#1d140d"), Art.hex("#2a1c11"), Art.hex("#1d140d")] as CFArray, locations: [0, 0.5, 1]) {
                g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 640, y: 0), options: [])
            }
            for (i, cell) in cells.enumerated() {
                g.saveGState(); g.translateBy(x: 0, y: CGFloat(i) * 320)
                g.setFillColor(Art.hex("#0c0a09"))
                g.addPath(CGPath(roundedRect: CGRect(x: 86, y: 22, width: 468, height: 276), cornerWidth: 14, cornerHeight: 14, transform: nil)); g.fillPath()
                g.setStrokeColor(Art.hex("#f3e7cf", 0.6))
                switch cell {
                case .count(let s):
                    g.setLineWidth(3)
                    for q in [CGFloat(106), 86] { g.strokeEllipse(in: CGRect(x: 320 - q, y: 160 - q, width: q * 2, height: q * 2)) }
                    g.move(to: CGPoint(x: 86, y: 160)); g.addLine(to: CGPoint(x: 554, y: 160))
                    g.move(to: CGPoint(x: 320, y: 22)); g.addLine(to: CGPoint(x: 320, y: 298)); g.strokePath()
                    g.setFillColor(Art.hex("#0c0a09")); g.fillEllipse(in: CGRect(x: 250, y: 90, width: 140, height: 140))
                    Art.text(g, s, x: 320, y: 202, size: 118, color: cream, align: 0.5)
                case .text(let f, let big):
                    g.setLineWidth(2)
                    g.addPath(CGPath(roundedRect: CGRect(x: 100, y: 36, width: 440, height: 248), cornerWidth: 8, cornerHeight: 8, transform: nil)); g.strokePath()
                    g.setFillColor(cream)
                    if let label = f.label {
                        Art.text(g, label, x: 320, y: 100, size: 23, color: Art.hex("#f3e7cf", 0.82), align: 0.5, fit: 388)
                        g.fill(CGRect(x: 292, y: 116, width: 56, height: 2))
                    } else {
                        g.fill(CGRect(x: 250, y: 98, width: 140, height: 2)); g.fill(CGRect(x: 250, y: 222, width: 140, height: 2))
                    }
                    Art.text(g, f.title, x: 320, y: f.label == nil ? 178 : 184, size: big ? 52 : 42, color: cream, align: 0.5, fit: 388)
                    if let detail = f.detail {
                        Art.text(g, detail, x: 320, y: 238, size: 20, color: Art.hex("#f3e7cf", 0.78), align: 0.5, fit: 400)
                    }
                case .blank:
                    break
                }
                // 필름 구멍
                g.setBlendMode(.clear)
                for j in 0..<4 {
                    for x in [CGFloat(24), 580] {
                        g.addPath(CGPath(roundedRect: CGRect(x: x, y: CGFloat(j) * 80 + 18, width: 36, height: 44), cornerWidth: 7, cornerHeight: 7, transform: nil)); g.fillPath()
                    }
                }
                g.setBlendMode(.normal)
                g.restoreGState()
            }
        }
        let material = Geo.pbr(image, rough: 0.3, coat: 1, coatRough: 0.1, double: true)
        material.emission.contents = image
        material.emission.intensity = 0.6
        let film = SCNNode()
        root.addChildNode(film)
        // 필름 한 칸은 1.5 높이. 제목 칸(다섯째)이 화면 위쪽에 멈춘다.
        let height = Float(n) * 1.5, ny = n * 12, nx = 6
        var base: [SIMD3<Float>] = [], uv: [SIMD2<Float>] = [], idx: [UInt32] = []
        for j in 0...ny {
            for i in 0...nx {
                let x = (Float(i) / Float(nx) - 0.5) * 3, s = Float(j) / Float(ny) * height
                base.append(SIMD3(x, s, 0)); uv.append(SIMD2(Float(i) / Float(nx), Float(j) / Float(ny)))
            }
        }
        for j in 0..<ny {
            for i in 0..<nx {
                let a = UInt32(j * (nx + 1) + i), b = a + 1, c = a + UInt32(nx + 1), d = c + 1
                idx += [a, c, b, b, c, d]
            }
        }
        return { [unowned self] t in
            let A = 0.85 * (1 - M.sm(M.P(t, 1.1, 2.7))), o = -(height - 1) * (1 - M.out(M.P(t, 0.4, 2.7))), tt = min(t, 2.7)
            lights(1.2, 0.4)
            glow((0.55 + 0.08 * sin(t * 31) * (1 - M.P(t, 2.6, 3))) * M.sm(M.P(t, 0.3, 0.7)), cy: 1.4)
            var p = base
            for i in p.indices {
                let x0 = base[i].x, s = base[i].y, tw = A * 1.25 * sin(s * 0.55 + tt * 1.3)
                p[i] = SIMD3(x0 * cos(tw) + A * sin(s * 0.9 + tt * 2), 2.6 - (s - 6.75) + o, x0 * sin(tw) + A * 1.5 * cos(s * 0.7 + tt * 1.6) - A * 1.2)
            }
            let g = Geo.mesh(p, uv: uv, idx)
            g.materials = [material]
            film.geometry = g
            film.isHidden = t <= 0.35
            material.emission.intensity = CGFloat(0.62 + (0.06 * sin(t * 31) + 0.04 * sin(t * 53)) * (1 - M.P(t, 2.6, 3)))
            cam.simdPosition.z = M.mix(12.6, 14.93, M.sm(M.P(t, 0.4, 2.7)))
        }
    }

    // MARK: - 6. 팁 감사

    func sceneTip(_ c: LeeoStageCredits) -> (Float) -> Void {
        // 두루마리의 자리는 그림점(px)으로 적는다. 1px = 0.004, 화면에 보이는 높이는 8.4.
        let px: Float = 0.004, view: Float = 8.4
        var rows: [(node: SCNNode, y: Float)] = []
        func put(_ s: String, _ size: CGFloat, _ y: Float, _ color: CGColor) {
            let h = Int(size * 1.6)
            let m = SCNMaterial()
            m.lightingModel = .constant
            m.diffuse.contents = Art.image(850, h) { g in
                Art.text(g, s, x: 425, y: CGFloat(h) * 0.68, size: size, color: color, align: 0.5, fit: 800)
            }
            m.writesToDepthBuffer = false
            let n = Geo.node(SCNPlane(width: 3.4, height: CGFloat(Float(h) * px)), m, in: root)
            n.renderingOrder = 5
            rows.append((n, y))
        }
        let cream = Art.hex("#f3e7cf"), quiet = Art.hex("#f3e7cf", 0.76)
        put(c.title, 66, 150, cream)
        var y: Float = 440
        for row in c.rows {
            put(row.role, 38, y, quiet)
            put(row.name, 54, y + 74, cream)
            y += 360
        }
        put(c.last.role, 40, y + 140, quiet)
        let you = y + 340
        put(c.last.name, 170, you, Art.hex("#efc772"))

        let star = Geo.node(Geo.shape(Art.star(0.2, 0.1), depth: 0.06, chamfer: 0.02),
                            Geo.pbr(Art.hex("#fff0c4"), metal: 1, rough: 0.12, coat: 1), in: root)
        let stop: Float = 5.6, rest = you - 737
        return { [unowned self] t in
            let k = M.P(t, 0.4, stop), h = t - stop, s = M.out(M.P(h, 0, 0.5))
            lights(1.2, 0.4)
            // 영사기의 옅은 떨림. 멈추면 빛이 그 사람을 비춘다.
            glow((0.14 + 0.03 * sin(t * 31)) * M.sm(M.P(t, 0.2, 0.8)) + 0.55 * M.sm(M.P(h, 0, 0.8)), cy: 1.25)
            let o = M.mix(-1250, rest, 1 - pow(1 - k, 1.5)), shown = M.sm(M.P(t, 0.3, 0.9))
            for row in rows {
                let at = view / 2 - (row.y - o) * px
                // 위아래 가장자리에서 어둠에 잠긴다.
                let e = M.cl((0.5 - abs(at / view)) / 0.16)
                row.node.simdPosition = SIMD3(0, at, 0)
                row.node.opacity = CGFloat(e * e * (3 - 2 * e) * shown)
                row.node.isHidden = e <= 0
            }
            star.isHidden = h <= 0
            star.simdPosition = SIMD3(0, 2.8 + (1 - s) * 1.6 + sin(idle * 0.9) * 0.03, 0.3)
            star.simdEulerAngles = SIMD3(0, (1 - s) * 9 + lean.x * 0.5 + idle * 0.6, 0)
            star.simdScale = SIMD3(repeating: max(0.001, s))
            if h > 0 { flare(SIMD3(0, 1.25, 0.4), 0.2 * exp(-2.2 * h) + 0.07, M.out(M.P(h, 0, 0.9)), 1.1) }
            sparks(h, at: SIMD3(0, 1.25, 0.2), 0.45)
        }
    }

    // MARK: - 7. 등급 승급

    func sceneGradeUp(app: String, fromTier: String, from: LeeoCardGrade) -> (Float) -> Void {
        let old = SCNNode(), oldMaterials = makeCard(old, star: SCNNode(), app: app, tier: fromTier, grade: from)
        for m in oldMaterials + cardMaterials { m.emission.contents = Art.color(1, 0.36, 0.07) }
        let swap: Float = 1.7, hit: Float = 2.75
        return { [unowned self] t in
            let h = t - hit, hp = max(0, h), settle = M.P(t, 3.4, 4.2), inn = M.out(M.P(t, 0, 0.6))
            let hot = t < swap ? M.sm(M.P(t, 0.6, swap)) : 1 - M.out(M.P(t, hit, hit + 0.55))
            let soft = t < swap ? hot * hot : hot
            glow(0.3 * hot + (h > 0 ? M.mix(1.4, 0.7, M.out(M.P(h, 0, 1.4))) : 0))
            // 가장 뜨거울 때 바뀐다 — 글도 금속도 녹아 있어 바뀌는 순간이 보이지 않는다.
            old.isHidden = t >= swap
            card.isHidden = t < swap
            cardStar.isHidden = h <= 0.05
            for m in oldMaterials + cardMaterials {
                m.diffuse.intensity = CGFloat(inn * (1 - 0.92 * hot))
                m.emission.intensity = CGFloat(hot * (1.15 + 0.12 * sin(t * 17)))
            }
            let wave = h < 0 ? sin(t * 10) * 0.07 * soft : 0
            let s = 1 + (h > 0 ? 0.12 * exp(-4.6 * hp) * cos(hp * 5.2) : 0) - 0.04 * soft
            for c in [old, card] {
                c.opacity = CGFloat(inn)
                c.simdPosition = SIMD3(sin(t * 53) * 0.012 * soft, 1.05 - (1 - inn) * 0.4 + sin(idle * 0.9) * 0.025 * settle, 0)
                c.simdScale = SIMD3(s * (1 + wave), s * (1 - wave), s)
                c.simdEulerAngles = SIMD3(-0.1 + (lean.y * 0.3 + cos(idle * 0.6) * 0.05) * settle,
                                          0.42 * sin(t * 1.1 + 0.4) * (1 - settle) + (lean.x * 0.42 + sin(idle * 0.8) * 0.13) * settle, 0)
            }
            let at = SIMD3<Float>(0, 1.05, 1.3)
            if h < 0 { flare(at, 0.12 * hot * hot) }
            else if h < 1.3 { flare(at, M.mix(0.3, 1, M.P(h, 0, 0.045)) * exp(-4.4 * max(0, h - 0.045)), M.out(M.P(h, 0, 0.85))) }
            sparks(h)
            confetti(h - 0.05)
            shake(h, 0.05)
        }
    }

    // MARK: - 8. 베타 초대

    func sceneBeta(app: String, title: String, stub stubText: String) -> (Float) -> Void {
        let hh: CGFloat = 0.675, cut: CGFloat = 0.75, r: CGFloat = 0.09, pi = CGFloat.pi
        // 절취선 양 끝에 반달 홈이 있는 두 조각.
        let body = CGMutablePath()
        body.move(to: CGPoint(x: -1.4, y: -hh)); body.addLine(to: CGPoint(x: cut - r, y: -hh))
        body.addArc(center: CGPoint(x: cut, y: -hh), radius: r, startAngle: pi, endAngle: pi / 2, clockwise: true)
        body.addLine(to: CGPoint(x: cut, y: hh - r))
        body.addArc(center: CGPoint(x: cut, y: hh), radius: r, startAngle: -pi / 2, endAngle: -pi, clockwise: true)
        body.addLine(to: CGPoint(x: -1.4, y: hh))
        body.addArc(center: CGPoint(x: -1.4, y: hh - 0.1), radius: 0.1, startAngle: pi / 2, endAngle: pi, clockwise: false)
        body.addLine(to: CGPoint(x: -1.5, y: -hh + 0.1))
        body.addArc(center: CGPoint(x: -1.4, y: -hh + 0.1), radius: 0.1, startAngle: pi, endAngle: pi * 1.5, clockwise: false)
        body.closeSubpath()
        let tail = CGMutablePath()
        tail.move(to: CGPoint(x: cut + r, y: -hh)); tail.addLine(to: CGPoint(x: 1.4, y: -hh))
        tail.addArc(center: CGPoint(x: 1.4, y: -hh + 0.1), radius: 0.1, startAngle: -pi / 2, endAngle: 0, clockwise: false)
        tail.addLine(to: CGPoint(x: 1.5, y: hh - 0.1))
        tail.addArc(center: CGPoint(x: 1.4, y: hh - 0.1), radius: 0.1, startAngle: 0, endAngle: pi / 2, clockwise: false)
        tail.addLine(to: CGPoint(x: cut + r, y: hh))
        tail.addArc(center: CGPoint(x: cut, y: hh), radius: r, startAngle: 0, endAngle: -pi / 2, clockwise: true)
        tail.addLine(to: CGPoint(x: cut, y: -hh + r))
        tail.addArc(center: CGPoint(x: cut, y: -hh), radius: r, startAngle: pi / 2, endAngle: 0, clockwise: true)
        tail.closeSubpath()

        let red = Art.hex("#8c1c2b"), cream = Art.hex("#f4ead2")
        var seed = LeeoStageRandom()
        /// 종이 한 조각. 그림은 앞면에만 얹고, 뒤집히면 빈 종이가 보인다.
        func piece(_ path: CGPath, x0: CGFloat, x1: CGFloat, in parent: SCNNode, _ draw: (CGContext, CGFloat) -> Void) {
            let paper = Geo.pbr(cream, rough: 0.78, double: true)
            Geo.node(Geo.shape(path, depth: 0.012), paper, in: parent)
            let w = (x1 - x0) * 400, h = hh * 2 * 400
            let face = Geo.pbr(Art.image(Int(w), Int(h)) { g in
                g.saveGState()
                g.translateBy(x: -x0 * 400, y: h / 2); g.scaleBy(x: 400, y: 400)
                g.addPath(path)
                g.restoreGState()
                g.clip()
                g.setFillColor(cream); g.fill(CGRect(x: 0, y: 0, width: w, height: h))
                for _ in 0..<500 {
                    g.setFillColor(Art.color(0.47, 0.35, 0.2, CGFloat(seed.next(0, 0.06))))
                    g.fill(CGRect(x: CGFloat(seed.next()) * w, y: CGFloat(seed.next()) * h, width: CGFloat(seed.next(1, 3)), height: CGFloat(seed.next(1, 3))))
                }
                g.setStrokeColor(red); g.setFillColor(red)
                draw(g, w)
            }, rough: 0.78)
            Geo.node(SCNPlane(width: x1 - x0, height: hh * 2), face, at: SIMD3(Float((x0 + x1) / 2), 0, 0.008), in: parent)
        }
        let ticket = SCNNode(), hinge = SCNNode(), stub = SCNNode()
        root.addChildNode(ticket); ticket.addChildNode(hinge); hinge.addChildNode(stub)
        piece(body, x0: -1.5, x1: cut, in: ticket) { g, w in
            g.setLineWidth(5); g.stroke(CGRect(x: 34, y: 34, width: w - 58, height: 472))
            g.setLineWidth(2); g.stroke(CGRect(x: 46, y: 46, width: w - 82, height: 448))
            Art.text(g, app, x: w / 2 - 6, y: 128, size: 46, color: red, align: 0.5, fit: w - 140)
            Art.text(g, "BETA", x: w / 2 - 6, y: 328, size: 190, color: red, align: 0.5, fit: w - 140)
            Art.text(g, title, x: w / 2 - 6, y: 436, size: 52, color: red, align: 0.5, fit: w - 140)
        }
        piece(tail, x0: cut, x1: 1.5, in: stub) { g, w in
            g.saveGState(); g.setLineDash(phase: 0, lengths: [12, 10]); g.setLineWidth(4)
            g.move(to: CGPoint(x: 8, y: 40)); g.addLine(to: CGPoint(x: 8, y: 500)); g.strokePath(); g.restoreGState()
            g.setLineWidth(4); g.stroke(CGRect(x: 40, y: 34, width: w - 74, height: 472))
            g.saveGState(); g.translateBy(x: w / 2 + 4, y: 270); g.rotate(by: -.pi / 2)
            Art.text(g, stubText, x: 0, y: 22, size: 64, color: red, align: 0.5, fit: 420)
            g.restoreGState()
        }
        stub.simdPosition = SIMD3(Float(-cut), Float(hh), 0)

        let tear: Float = 2.05, far = Self.far, cx = Float(cut), cy = Float(hh)
        return { [unowned self] t in
            let k = M.out(M.P(t, 0.3, 1.4)), h = t - tear, hp = max(0, h), settle = M.P(h, 0.5, 1.3)
            let pull = h < 0 ? M.P(t, 1.6, tear) : 0
            lights(1.35, 0.4)
            glow(0.25 * M.sm(M.P(t, 0.3, 1.4)) + 0.4 * M.sm(M.P(h, 0, 0.6)), cy: 1.2)
            ticket.isHidden = t <= 0.3
            ticket.simdPosition = SIMD3(M.mix(far.x, 0, k) - sin(k * .pi) * 0.9 + 0.375 * M.sm(M.P(h, 0.1, 0.8)),
                                        M.mix(far.y, 1.15, k) + sin(idle * 0.9) * 0.03 * settle, M.mix(far.z, 0, k))
            ticket.simdEulerAngles = SIMD3((1 - k) * -0.9 + lean.y * 0.25 * settle,
                                           pow(1 - k, 2) * 7 + (lean.x * 0.4 + sin(idle * 0.7) * 0.08) * settle,
                                           (1 - k) * 0.7 - 0.04 * k * (1 - settle))
            ticket.simdScale = SIMD3(repeating: 1 + 0.07 * M.spr(t - 1.4, 9, 5))
            // 아래 모서리를 축으로 당겨지다 뜯겨 떨어진다.
            hinge.isHidden = hp >= 1.3
            hinge.simdPosition = SIMD3(cx + 1.3 * hp + 0.03 * pull, -cy + 0.5 * hp - 4.2 * hp * hp - 0.02 * pull, 1.6 * hp)
            hinge.simdEulerAngles = SIMD3(2.4 * hp, 0, -0.1 * pull - 2.6 * hp)
            if t < 0.7 { flare(far, 0.5 * sin(M.P(t, 0.1, 0.7) * .pi), 1, 2.4) }
            else if h > 0, h < 0.8 { flare(SIMD3(cx, 1.15, 0.5), 0.22 * exp(-8 * h), M.out(M.P(h, 0, 0.55)), 0.42) }
            sparks(h, at: SIMD3(cx, 1.15, 0.2), 0.25)
            shake(h, 0.025)
        }
    }
}
#endif
