//
//  LeeoSafariSheet.swift
//  LeeoKit
//
//  웹 페이지를 앱을 떠나지 않고 보여 준다 — iOS 는 앱 안 Safari(SFSafariViewController) 시트,
//  그 밖(macOS 등)은 기본 브라우저로 연다. 닫으면 보던 화면(예: 베타 제안 카드)으로 그대로 돌아온다.
//
//      .leeoSafariSheet(url: $storyURL)
//

#if !os(watchOS)
import SwiftUI
#if canImport(SafariServices) && os(iOS)
import SafariServices
#endif

struct LeeoWebPage: Identifiable, Equatable {
    let url: URL
    var id: String { url.absoluteString }
}

extension View {
    /// `url` 이 nil 이 아니면 그 페이지를 띄운다. 닫히면 nil 로 돌아간다.
    func leeoSafariSheet(url: Binding<URL?>) -> some View {
        modifier(LeeoSafariSheetModifier(url: url))
    }
}

private struct LeeoSafariSheetModifier: ViewModifier {
    @Binding var url: URL?
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        #if canImport(SafariServices) && os(iOS)
        content.sheet(item: Binding(get: { url.map(LeeoWebPage.init) }, set: { url = $0?.url })) { page in
            LeeoSafariView(url: page.url).ignoresSafeArea()
        }
        #else
        content.onChange(of: url) { _, now in
            guard let now else { return }
            openURL(now)
            url = nil
        }
        #endif
    }
}

#if canImport(SafariServices) && os(iOS)
private struct LeeoSafariView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController { SFSafariViewController(url: url) }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
#endif
#endif
