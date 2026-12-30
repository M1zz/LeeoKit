//
//  LeeoInteractionGallery.swift
//  LeeoKit
//
//  작은 연출 아홉 가지(→ LeeoInteraction.swift)를 한 화면에서 만져 본다.
//  설정의 개발자 모드 ▸ 연출 미리 보기 안에서만 보인다 — 글은 번역하지 않는다.
//

#if !os(watchOS)
import SwiftUI

struct LeeoInteractionGallery: View {
    private struct Photo: Identifiable { let id: Int; let colors: [Color] }
    private let photos = [Photo(id: 0, colors: [.orange, .pink]), Photo(id: 1, colors: [.teal, .blue]), Photo(id: 2, colors: [.purple, .indigo])]

    @Namespace private var zoom
    @State private var open: Photo?
    @State private var likes = 128
    @State private var wrong = 0
    @State private var loading = true
    @State private var modal = false
    @Environment(\.leeoStyle) private var theme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                block("1 · 2  두 번 누르면 좋아요, 한 번 누르면 펼쳐짐") {
                    HStack(spacing: 10) {
                        ForEach(photos) { photo in
                            picture(photo)
                                .frame(height: 110)
                                .leeoZoomSource(id: photo.id, in: zoom, isOpen: open?.id == photo.id)
                                .onTapGesture { open = photo }
                        }
                    }
                }
                block("5  굴러서 바뀌는 숫자") {
                    HStack {
                        Text(verbatim: "좋아요 \(likes)").font(.title2.bold()).leeoRolling(likes)
                        Spacer()
                        Button { likes += Int.random(in: 1...37) } label: { Text(verbatim: "올리기").font(.body) }
                    }
                }
                block("4  틀렸을 때 흔들림") {
                    Button { wrong += 1 } label: {
                        Text(verbatim: "틀린 코드 넣기").font(.body).frame(maxWidth: .infinity, minHeight: 48)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.surface))
                    }
                    .buttonStyle(.plain)
                    .leeoShake(trigger: wrong)
                }
                block("6 · 9  뼈대에서 흐릿하게, 그리고 선명하게") {
                    ZStack(alignment: .topLeading) {
                        if loading {
                            LeeoSkeletonRows(count: 2).transition(.leeoBlur)
                        } else {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(verbatim: "불러온 글").font(.headline)
                                Text(verbatim: "뼈대가 사라지고 내용이 흐릿했다가 선명해집니다.").font(.body).foregroundStyle(theme.textMuted)
                            }
                            .transition(.leeoBlur)
                        }
                    }
                    .animation(.easeOut(duration: 0.5), value: loading)
                    Button { loading.toggle() } label: { Text(verbatim: loading ? "불러오기 끝내기" : "다시 불러오기").font(.body) }
                }
                block("8  기다리고, 체크가 되는 단추") {
                    LeeoAsyncButton("저장", systemImage: "tray.and.arrow.down") { try await Task.sleep(nanoseconds: 1_400_000_000) }
                    LeeoAsyncButton("실패하는 저장") {
                        try await Task.sleep(nanoseconds: 800_000_000)
                        throw CancellationError()
                    }
                }
                block("3  창 뒤는 어둡고 흐릿하게") {
                    Button { modal = true } label: { Text(verbatim: "창 띄우기").font(.body) }
                }
                block("7  끌면 늘어났다가 돌아옴") {
                    Text(verbatim: "이 카드를 위아래로 끌어 보세요").font(.body)
                        .frame(maxWidth: .infinity, minHeight: 72)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.surface))
                        .leeoRubberBand()
                }
            }
            .padding(20)
        }
        .background(theme.bg.ignoresSafeArea())
        .navigationTitle(Text(verbatim: "인터랙션"))
        .leeoZoomOverlay(item: $open, in: zoom) { photo in
            picture(photo)
                .aspectRatio(0.8, contentMode: .fit)
                .padding(20)
                .leeoDoubleTapBurst { likes += 1 }
        }
        .overlay {
            if modal {
                ZStack {
                    LeeoScrim().onTapGesture { modal = false }
                    Text(verbatim: "뒤를 누르면 닫힙니다").font(.body)
                        .padding(28)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(theme.surface))
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: modal)
    }

    private func picture(_ photo: Photo) -> some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(LinearGradient(colors: photo.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
    }

    private func block<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: title).font(.body.weight(.semibold)).foregroundStyle(theme.textMuted)
            content()
        }
    }
}
#endif
