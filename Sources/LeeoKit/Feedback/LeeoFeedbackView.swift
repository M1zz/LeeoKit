//
//  LeeoFeedbackView.swift
//  LeeoKit
//
//  사용자 피드백 제출 화면. 1차: CloudKit Public DB 직접 제출(메일 앱 불필요),
//  실패하면 이유를 말하고 고르게 한 뒤: emailFallback 클로저(앱의 메일 컴포저) → 내장 컴포저 → mailto: 링크.
//
//  사용 예:
//      LeeoFeedbackView<MyAppSpec>()
//          .leeoStyle(myStyle)   // 선택 — 없으면 시스템 색
//

// watchOS 에는 없다 — TextEditor · 사진 선택기가 없고, 의견은 iPhone 에서 보낸다.
#if !os(watchOS)
import SwiftUI
#if canImport(UIKit)
import UIKit
import PhotosUI
#endif

public struct LeeoFeedbackView<Spec: LeeoAppSpec>: View {
    @Environment(\.leeoStyle) private var theme
    @Environment(\.dismiss) private var dismiss
    /// `UIApplication.shared` 대신 쓴다. 앱 익스텐션에서도 컴파일되게 (APPLICATION_EXTENSION_API_ONLY).
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedType: LeeoFeedbackType
    /// 버그의 분류. 고르기 전에는 nil 이고, 분류를 보여 주는 화면에서는 고르기 전까지 못 보낸다.
    @State private var selectedCategory: LeeoBugCategory?
    /// 고른 분류의 진단 줄들(`LeeoBugProbe`) + 앱이 분류마다 붙인 줄들.
    @State private var categoryLines: [String] = []
    @State private var isProbing = false
    /// 칸을 나눠 받은 답. 열쇠는 `LeeoFeedbackPrompt.id` (번역해도 안 바뀐다).
    @State private var answers: [String: String] = [:]
    /// 나눠 묻지 않는 유형의 자유 입력이자, 나눠 묻는 유형의 덧붙임.
    @State private var message: String = ""
    #if canImport(UIKit)
    /// 증상 사진. 최대 `maxScreenshots` 장.
    @State private var screenshots: [LeeoFeedbackShot] = []
    @State private var pickerItems: [PhotosPickerItem] = []
    #endif
    @State private var contactName: String
    @State private var contactEmail: String
    @State private var showMailFallback = false
    /// 앱에서 보내지 못한 이유. 있으면 메일로 보낼지 묻는다.
    @State private var sendFailure: LeeoFeedbackService.SendFailure?
    @State private var showMailComposer = false
    @State private var didSend = false
    @State private var isSending = false

    private let types: [LeeoFeedbackType]
    private let showsContactFields: Bool
    /// 앱이 붙이는 자동 첨부 줄들(보낸 곳, Pro 여부 등). 사용자에게 그대로 보인다.
    private let extraInfo: [String]
    /// 버그 신고에서 고르게 할 분류. 비어 있으면 분류 없이 예전처럼 묻는다.
    private let bugCategories: [LeeoBugCategory]
    /// 분류를 고르면 앱이 덧붙일 줄들. 결제 분류에서 앱만 아는 권한 상태(체험 · 예전 무료 혜택 등)를 싣는 자리다.
    private let categoryInfo: ((LeeoBugCategory) async -> [String])?

    /// 앱 자체 메일 컴포저가 있으면 주입 — (제목, 본문)을 받아 처리했으면 true.
    /// nil이거나 false를 반환하면 mailto: 링크로 폴백한다.
    private let emailFallback: ((String, String) -> Bool)?

    /// - Parameters:
    ///   - types: 유형 선택지 구성 (앱별로 다르면 지정, 기본 bug/feature/question/other)
    ///   - initialType: 진입 시 미리 선택할 유형 (넛지에서 특정 유형으로 들어오는 경우 등)
    ///   - showsContactFields: 회신용 이름/이메일 입력 섹션 노출 여부
    ///   - initialContactName/Email: 회신 정보 초기값 (앱의 프로필 저장소에서 프리필).
    ///     비워두면 **지난번에 보낸 값**이 자동으로 채워진다 - 앱이 값을 주면 그쪽이 이긴다.
    ///   - extraInfo: 자동 첨부 정보에 덧붙일 줄들. 어느 화면에서 열었는지, 앱의 상태 같은 것.
    ///     ⚠️ 사용자가 적은 내용(단축어 본문 등)은 넣지 않는다. 이 칸은 보내기 전에 사용자에게
    ///        그대로 보이지만, 묻지 않고 붙는 정보라 개인 내용이 섞이면 안 된다.
    ///   - bugCategories: 버그 신고의 분류. nil 이면 Spec 을 보고 고른다(`LeeoBugCategory.defaults`).
    ///     빈 배열이면 분류를 묻지 않는다.
    ///   - categoryInfo: 분류를 고를 때 앱이 덧붙일 줄들(`extraInfo` 와 같은 규칙).
    ///   - initialCategory: 미리 고를 버그 분류. 결제 문제처럼 어디서 왔는지 분명할 때(예: 선물 화면의 문의).
    public init(
        types: [LeeoFeedbackType] = LeeoFeedbackType.defaultTypes,
        initialType: LeeoFeedbackType? = nil,
        showsContactFields: Bool = false,
        initialContactName: String = "",
        initialContactEmail: String = "",
        extraInfo: [String] = [],
        bugCategories: [LeeoBugCategory]? = nil,
        categoryInfo: ((LeeoBugCategory) async -> [String])? = nil,
        initialCategory: LeeoBugCategory? = nil,
        emailFallback: ((String, String) -> Bool)? = nil
    ) {
        self._selectedCategory = State(initialValue: initialCategory)
        self.types = types
        self.showsContactFields = showsContactFields
        self.extraInfo = extraInfo
        self.bugCategories = bugCategories ?? LeeoBugCategory.defaults(for: Spec.self)
        self.categoryInfo = categoryInfo
        self.emailFallback = emailFallback
        self._selectedType = State(initialValue: initialType ?? types.first ?? .bug)
        // 앱이 프로필을 갖고 있으면 그 값이, 없으면 지난번에 이 기기에서 보낸 값이 채워진다.
        let remembered = LeeoFeedbackService(spec: Spec.self)
        self._contactName = State(initialValue: initialContactName.isEmpty
            ? remembered.rememberedContactName : initialContactName)
        self._contactEmail = State(initialValue: initialContactEmail.isEmpty
            ? remembered.rememberedContactEmail : initialContactEmail)
    }

    /// 자동 첨부 정보. 첫 줄은 앱·기종·OS, 그 아래는 앱이 준 줄들(`extraInfo`),
    /// 버그 분류를 골랐으면 그 분류 줄과 진단 줄들.
    private var deviceInfo: String {
        LeeoFeedbackService.composeDeviceInfo(base: LeeoFeedbackService.baseDeviceInfo(),
                                              extra: extraInfo + activeCategoryLines)
    }

    /// 분류를 묻는 화면인가. 버그를 골랐고, 이 앱에 분류가 있을 때.
    private var showsCategories: Bool {
        selectedType == .bug && !bugCategories.isEmpty
    }

    /// 지금 유효한 분류. 버그가 아닌 유형으로 옮겼으면 고른 분류를 쓰지 않는다(지우지도 않는다).
    private var activeCategory: LeeoBugCategory? {
        showsCategories ? selectedCategory : nil
    }

    private var activeCategoryLines: [String] {
        guard let category = activeCategory else { return [] }
        return [LeeoFeedbackComposer.categoryLine(category)] + categoryLines
    }

    /// 지금 물을 칸.
    private var activePrompts: [LeeoFeedbackPrompt] {
        LeeoFeedbackComposer.prompts(type: selectedType, category: activeCategory)
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    typeSelector
                    if showsCategories {
                        categorySelector
                            .task {
                                // 미리 고른 분류는 진단도 미리 모은다(눌러서 고른 것과 같게).
                                if let category = selectedCategory, categoryLines.isEmpty, !isProbing {
                                    collectDiagnostics(for: category)
                                }
                            }
                    }
                    if let caution = activeCategory?.caution { cautionCard(caution) }
                    guidedFields
                    messageEditor
                    #if canImport(UIKit)
                    if acceptsScreenshots { screenshotPicker }
                    #endif
                    if showsContactFields { contactFields }
                    deviceInfoCard
                    sendButton
                    Spacer(minLength: 40)
                }
                .padding(20)
            }
            // 입력창 밖 스크롤 시 키보드 내리기 (달빛 v4.0.5 UX 수정에서 이식). visionOS 에는 없다.
            #if !os(visionOS)
            .scrollDismissesKeyboard(.interactively)
            #endif
            .background(theme.bg.ignoresSafeArea())
            .navigationTitle(L("피드백 보내기", comment: "Feedback view title"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("닫기", comment: "Close")) { dismiss() }
                }
            }
            .alert(
                L("메일 앱을 열 수 없습니다", comment: "Mail unavailable alert title"),
                isPresented: $showMailFallback
            ) {
                Button(L("다른 메일 앱으로 열기", comment: "Open with another mail app"), action: openMailtoURL)
                Button(L("취소", comment: "Cancel"), role: .cancel) {}
            } message: {
                Text(L("Mail 앱이 설정되어 있지 않습니다. mailto: 링크로 다른 메일 앱을 열겠습니까?", comment: "Mail unavailable alert message"))
            }
            // 왜 앱에서 못 보냈는지 말하고 고르게 한다. 예전에는 설명 없이 메일 앱이 열렸다.
            .alert(
                sendFailure?.title ?? "",
                isPresented: Binding(get: { sendFailure != nil }, set: { if !$0 { sendFailure = nil } }),
                presenting: sendFailure
            ) { failure in
                Button(L("메일로 보내기", comment: "Feedback send failed: send by Mail instead"), action: sendViaEmail)
                if failure.canRetry {
                    Button(L("다시 시도", comment: "Retry"), action: sendFeedback)
                }
                Button(L("취소", comment: "Cancel"), role: .cancel) {}
            } message: { _ in
                Text(L("메일에서 한 번 더 보내야 전달돼요.", comment: "Feedback send failed: the message must also be sent from the Mail app"))
            }
            .overlay(alignment: .center) {
                if didSend { sentScene }
            }
            .leeoStageHidesBarIfPlaying(didSend && LeeoStagePolicy.plays(.send, reduceMotion: reduceMotion))
            #if canImport(MessageUI)
            // CloudKit 실패 시 LeeoKit 내장 네이티브 메일 컴포저 (앱별 EmailController 불필요).
            .sheet(isPresented: $showMailComposer) {
                LeeoMailComposer(
                    recipient: Spec.developerEmail,
                    subject: selectedType.emailSubject(appName: Spec.appName),
                    body: buildEmailBody(),
                    attachments: screenshotData,
                    onFinish: { result in
                        showMailComposer = false
                        // 취소 · 임시 저장은 보낸 것이 아니다. 쓴 글을 그대로 두고 이 창에 남는다.
                        if LeeoMailComposer.didSend(result) { handleSent() }
                    }
                )
                .ignoresSafeArea()
            }
            #endif
        }
    }

    // MARK: - Type Selector

    private var typeSelector: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("문의 유형", comment: "Feedback type label"))
                .font(.body)
                .fontWeight(.semibold)
                .foregroundColor(theme.text)
                .accessibilityAddTraits(.isHeader)

            LazyVGrid(columns: chipColumns, spacing: 10) {
                ForEach(types, id: \.self) { type in
                    typeChip(type)
                }
            }
        }
    }

    /// 두 칸씩. 아주 큰 글자에서는 한 칸씩 — 반 폭에서는 낱말이 글자 단위로 꺾인다.
    private var chipColumns: [GridItem] {
        Array(repeating: GridItem(.flexible()), count: typeSize.isAccessibilitySize ? 1 : 2)
    }

    private func typeChip(_ type: LeeoFeedbackType) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.15)) { selectedType = type }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: type.icon)
                    .font(.body)
                    .accessibilityHidden(true)
                Text(type.localizedName)
                    .font(.body)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .padding(.horizontal, 8)
            .background(selectedType == type ? theme.accent : theme.surfaceAlt)
            .foregroundColor(selectedType == type ? .white : theme.text)
            .cornerRadius(theme.radiusSm)
            .overlay(
                RoundedRectangle(cornerRadius: theme.radiusSm)
                    .stroke(selectedType == type ? theme.accent : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selectedType == type ? .isSelected : [])
        .accessibilityLabel(type.localizedName)
    }

    // MARK: - 버그 분류

    private var categorySelector: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("어떤 문제인가요?", comment: "Bug category picker label"))
                .font(.body)
                .fontWeight(.semibold)
                .foregroundColor(theme.text)
                .accessibilityAddTraits(.isHeader)

            LazyVGrid(columns: chipColumns, spacing: 10) {
                ForEach(bugCategories, id: \.self) { category in
                    categoryChip(category)
                }
            }
        }
    }

    private func categoryChip(_ category: LeeoBugCategory) -> some View {
        let isSelected = selectedCategory == category
        return Button {
            withAnimation(.easeInOut(duration: 0.15)) { selectedCategory = category }
            collectDiagnostics(for: category)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: category.icon)
                    .font(.body)
                    .accessibilityHidden(true)
                Text(category.localizedName)
                    .font(.body)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.vertical, 8)
            .padding(.horizontal, 10)
            .background(isSelected ? theme.accent : theme.surfaceAlt)
            .foregroundColor(isSelected ? .white : theme.text)
            .cornerRadius(theme.radiusSm)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityLabel(category.localizedName)
    }

    private func cautionCard(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
                .accessibilityHidden(true)
            Text(text)
                .font(.body)
                .foregroundColor(theme.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.12))
        .cornerRadius(theme.radiusSm)
    }

    /// 부탁하는 사진마다 무엇을, 어디서 찍는지. 찍는 법을 모르면 사용자는 앱 화면을 찍어 보낸다.
    private func attachmentGuide(_ wanted: [LeeoBugAttachment]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(wanted) { item in
                VStack(alignment: .leading, spacing: 4) {
                    Label(item.title, systemImage: "camera.viewfinder")
                        .font(.body)
                        .fontWeight(.medium)
                        .foregroundColor(theme.text)
                    Text(item.howTo)
                        .font(.body)
                        .foregroundColor(theme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// 고른 분류의 진단을 모은다. 분류를 바꾸면 앞의 결과는 버린다(늦게 끝난 앞 분류가 덮어쓰지 않게).
    private func collectDiagnostics(for category: LeeoBugCategory) {
        categoryLines = []
        isProbing = true
        let container = Spec.feedback.containerIdentifier
        let appLines = categoryInfo
        Task {
            var lines = await LeeoBugProbe.collect(category.probes, container: container)
            if let appLines { lines += await appLines(category) }
            await MainActor.run {
                guard selectedCategory == category else { return }
                categoryLines = lines
                isProbing = false
            }
        }
    }

    // MARK: - 나눠 묻는 칸

    /// 유형이 정한 질문들(`LeeoFeedbackType.prompts`). 없으면 아무것도 안 그린다.
    ///
    /// ⚠️ 유형을 바꿔도 적어 둔 답은 지우지 않는다. 버그로 적다가 제안으로 옮겼을 때
    ///    글이 사라지면 그 자리에서 창을 닫는다. 조립할 때 지금 유형의 칸만 읽으므로
    ///    남아 있는 답이 섞여 나가지도 않는다(`LeeoFeedbackComposer.compose`).
    @ViewBuilder
    private var guidedFields: some View {
        if !activePrompts.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(activePrompts) { prompt in
                    promptField(prompt)
                }
            }
        }
    }

    private func promptField(_ prompt: LeeoFeedbackPrompt) -> some View {
        let binding = Binding(
            get: { answers[prompt.id] ?? "" },
            set: { answers[prompt.id] = $0 }
        )
        return VStack(alignment: .leading, spacing: 8) {
            Text(prompt.label)
                .font(.body)
                .fontWeight(.semibold)
                .foregroundColor(theme.text)

            if prompt.isMultiline {
                ZStack(alignment: .topLeading) {
                    TextEditor(text: binding)
                        .font(.body)
                        .frame(minHeight: 84)
                        .padding(10)
                        .background(theme.surfaceAlt)
                        .cornerRadius(theme.radiusSm)
                        .scrollContentBackground(.hidden)
                        .accessibilityLabel(prompt.label)
                    if binding.wrappedValue.isEmpty {
                        Text(prompt.placeholder)
                            .font(.body)
                            .foregroundColor(theme.textMuted)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 18)
                            .allowsHitTesting(false)
                    }
                }
            } else {
                TextField(prompt.placeholder, text: binding)
                    .font(.body)
                    .padding(12)
                    .background(theme.surfaceAlt)
                    .cornerRadius(theme.radiusSm)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(prompt.label)
    }

    // MARK: - 증상 사진

    #if canImport(UIKit)
    /// 이 앱이 사진을 받기로 했는가. Dashboard 에 사진 필드를 배포한 앱만 켠다.
    private var acceptsScreenshots: Bool {
        Spec.feedback.acceptsScreenshots && selectedType.invitesScreenshot
    }

    /// 사진은 셋까지. 레코드의 사진 필드 수와 같은 값이다.
    private static var maxScreenshots: Int { 3 }

    private var screenshotPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(selectedType.screenshotLabel)
                .font(.body)
                .fontWeight(.semibold)
                .foregroundColor(theme.text)
                .accessibilityAddTraits(.isHeader)

            if let wanted = activeCategory?.attachments, !wanted.isEmpty {
                attachmentGuide(wanted)
            } else {
                Text(selectedType.screenshotHint)
                    .font(.body)
                    .foregroundColor(theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !screenshots.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(screenshots) { shot in
                            shotThumbnail(shot)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            if screenshots.count < Self.maxScreenshots {
                PhotosPicker(
                    selection: $pickerItems,
                    maxSelectionCount: Self.maxScreenshots - screenshots.count,
                    matching: .images,
                    photoLibrary: .shared()
                ) {
                    HStack(spacing: 6) {
                        Image(systemName: "photo.badge.plus")
                            .accessibilityHidden(true)
                        Text(L("사진 붙이기", comment: "Attach screenshot button"))
                    }
                    .font(.body)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                    .background(theme.surfaceAlt)
                    .foregroundColor(theme.text)
                    .cornerRadius(theme.radiusSm)
                }
                .onChange(of: pickerItems) { _, items in
                    guard !items.isEmpty else { return }
                    Task { await loadPicked(items) }
                }
            }
        }
    }

    private func shotThumbnail(_ shot: LeeoFeedbackShot) -> some View {
        Image(uiImage: shot.image)
            .resizable()
            .scaledToFill()
            .frame(width: 72, height: 72)
            .clipShape(RoundedRectangle(cornerRadius: theme.radiusSm))
            .accessibilityLabel(L("붙인 사진", comment: "Attached screenshot a11y label"))
            .overlay(alignment: .topTrailing) {
                Button {
                    screenshots.removeAll { $0.id == shot.id }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.body)
                        .foregroundStyle(.white, .black.opacity(0.5))
                        .padding(3)
                }
                .accessibilityLabel(L("이 사진 떼기", comment: "Remove attached screenshot"))
            }
    }

    /// 고른 사진을 **줄여서** 들고 있는다. 원본 그대로 올리면 한 장이 몇 MB 라
    /// CloudKit 저장이 느려지고, 받는 쪽에서 볼 때도 원본이 필요하지 않다.
    private func loadPicked(_ items: [PhotosPickerItem]) async {
        var loaded: [LeeoFeedbackShot] = []
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data),
                  let small = image.constrainedSize(maxDimension: 1400),
                  let jpeg = small.jpegData(compressionQuality: 0.7) else { continue }
            loaded.append(LeeoFeedbackShot(image: small, jpeg: jpeg))
        }
        await MainActor.run {
            let room = Self.maxScreenshots - screenshots.count
            screenshots.append(contentsOf: loaded.prefix(max(room, 0)))
            pickerItems = []
        }
    }
    #endif

    // MARK: - Message Editor

    private var messageEditor: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(activePrompts.isEmpty
                 ? L("내용", comment: "Feedback message label")
                 : L("덧붙일 말 (선택)", comment: "Feedback extra note label"))
                .font(.body)
                .fontWeight(.semibold)
                .foregroundColor(theme.text)
                .accessibilityAddTraits(.isHeader)

            ZStack(alignment: .topLeading) {
                TextEditor(text: $message)
                    .font(.body)
                    .frame(minHeight: 140)
                    .padding(10)
                    .background(theme.surfaceAlt)
                    .cornerRadius(theme.radiusSm)
                    .scrollContentBackground(.hidden)
                    .accessibilityLabel(L("피드백 내용", comment: "Feedback content field a11y label"))
                    .accessibilityHint(L("불편하신 점이나 제안 사항을 자유롭게 적어주세요", comment: "Feedback content field hint"))

                if message.isEmpty {
                    Text(placeholderText)
                        .font(.body)
                        .foregroundColor(theme.textMuted)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 18)
                        .allowsHitTesting(false)
                }
            }
        }
    }

    private var placeholderText: String {
        // 칸을 나눠 물은 유형에서는 이 칸이 덧붙임이다. 같은 예시를 두 번 내밀지 않는다.
        if !activePrompts.isEmpty {
            return L("더 하실 말씀이 있으면 적어 주세요.", comment: "Extra note placeholder")
        }
        switch selectedType {
        case .bug:
            return L("어떤 상황에서 문제가 발생했는지 알려주세요.\n예) 단축어를 저장할 때 앱이 종료됩니다.", comment: "Bug report placeholder")
        case .feature:
            return L("어떤 기능이 있으면 좋겠나요?\n예) 단축어를 폴더로 묶는 기능이 필요해요.", comment: "Feature request placeholder")
        case .question:
            return L("어떤 부분이 궁금하신가요?\n예) 클립보드 히스토리는 어떻게 보나요?", comment: "Usage question placeholder")
        case .improvement:
            return L("어떤 점이 불편하셨나요? 어떻게 바뀌면 더 좋을지 알려주세요.", comment: "Improvement suggestion placeholder")
        case .other:
            return L("자유롭게 의견을 남겨주세요.", comment: "Other feedback placeholder")
        }
    }

    // MARK: - Contact Fields (선택)

    private var contactFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("회신 정보", comment: "Contact info section label"))
                .font(.body)
                .fontWeight(.semibold)
                .foregroundColor(theme.text)
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 8) {
                TextField(L("이름 (선택)", comment: "Contact name placeholder"), text: $contactName)
                    .textContentType(.name)
                    .padding(12)
                    .background(theme.surfaceAlt)
                    .cornerRadius(theme.radiusSm)
                TextField(L("회신 받을 이메일 (선택)", comment: "Contact email placeholder"), text: $contactEmail)
                    .textContentType(.emailAddress)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    #endif
                    .padding(12)
                    .background(theme.surfaceAlt)
                    .cornerRadius(theme.radiusSm)
            }

            Text(L("이메일이 없어도 답장은 설정의 보낸 의견에서 볼 수 있어요. 이메일은 이 기기에만 저장해 다음에 다시 채워드려요.", comment: "Contact info footer v2"))
                .font(.body)
                .foregroundColor(theme.textMuted)
        }
    }

    // MARK: - Device Info Card

    private var deviceInfoCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("자동 첨부 정보", comment: "Auto-attached info section label"))
                .font(.body)
                .fontWeight(.semibold)
                .foregroundColor(theme.textMuted)
                .accessibilityAddTraits(.isHeader)

            if isProbing {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(L("진단 정보를 모으는 중…", comment: "Collecting diagnostics for bug report"))
                        .font(.body)
                        .foregroundColor(theme.textMuted)
                }
            }

            Text(deviceInfo)
                .font(.body)
                .foregroundColor(theme.textMuted)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.surfaceAlt)
                .cornerRadius(theme.radiusSm)
        }
    }

    // MARK: - Send Button

    private var sendButton: some View {
        let isDisabled = !LeeoFeedbackComposer.canSend(
            type: selectedType, category: activeCategory, requiresCategory: showsCategories,
            answers: answers, note: message) || isSending
        return Button(action: sendFeedback) {
            HStack(spacing: 8) {
                // 누른 단추가 기다림을 보여 주고, 가면 체크가 된다.
                LeeoPhaseIcon(didSend ? .done : isSending ? .loading : .idle, idle: "paperplane.fill")
                    .tint(.white)
                Text(isSending
                     ? L("보내는 중…", comment: "Sending feedback progress")
                     : L("보내기", comment: "Send feedback button"))
                    .fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(didSend ? Color.green : isDisabled ? theme.textMuted.opacity(0.3) : theme.accent)
            .foregroundColor(.white)
            .cornerRadius(theme.radiusSm)
        }
        .disabled(isDisabled)
        .accessibilityLabel(L("피드백 보내기", comment: "Send feedback a11y label"))
        // 음성 명령은 화면에 보이는 "보내기" 로도 누를 수 있어야 한다.
        .accessibilityInputLabels([Text(L("보내기", comment: "Send feedback button")),
                                   Text(L("피드백 보내기", comment: "Send feedback a11y label"))])
        .accessibilityHint(isDisabled
            ? L("빈 칸을 채우면 활성화됩니다", comment: "Send button disabled hint v2")
            : L("탭하면 개발자에게 바로 전송됩니다", comment: "Send button enabled hint"))
    }

    // MARK: - Sent Confirmation Overlay

    private var sentConfirmation: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 56))
                .foregroundColor(.green)
                .accessibilityHidden(true)
            Text(sentMessage)
                .font(.headline)
                .multilineTextAlignment(.center)
                .foregroundColor(theme.text)
        }
        .padding(32)
        .background(theme.surface)
        .cornerRadius(theme.radiusLg)
        .shadow(color: .black.opacity(0.15), radius: 16, x: 0, y: 8)
        .padding(40)
        .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.9)))
    }

    /// 보낸 뒤의 장면 — 쓴 글이 접혀 봉투에 담기고, 봉인이 찍혀 날아간다. 동작 줄이기면 확인 카드.
    @ViewBuilder private var sentScene: some View {
        #if canImport(SceneKit) && !os(watchOS) && !os(visionOS)
        if LeeoStagePolicy.plays(.send, reduceMotion: reduceMotion) {
            let parts = sentMessage.split(separator: "\n").map(String.init)
            LeeoStageScreen(kind: .send(lines: LeeoStageArt.wrap(message, size: 76, width: 780, maxLines: 6)),
                            title: parts.first, lines: Array(parts.dropFirst()), closeAfter: 1.6) { dismiss() }
        } else {
            sentConfirmation
        }
        #else
        sentConfirmation
        #endif
    }

    private var sentMessage: String {
        L("피드백을 보냈습니다!\n소중한 의견 감사합니다 🙏", comment: "Feedback sent confirmation message")
    }

    // MARK: - Send Logic

    /// 1차: CloudKit Public DB로 직접 제출 (메일 앱 불필요, iCloud 로그인만 필요).
    /// 실패하면 이유를 말하고, 메일로 보낼지 사람이 고른다.
    private func sendFeedback() {
        isSending = true
        Task {
            do {
                try await LeeoFeedbackService(spec: Spec.self).submit(
                    type: selectedType.rawValue,
                    message: composedMessage,
                    deviceInfo: deviceInfo,
                    contactName: contactName.trimmingCharacters(in: .whitespacesAndNewlines),
                    contactEmail: contactEmail.trimmingCharacters(in: .whitespacesAndNewlines),
                    screenshots: screenshotData
                )
                await MainActor.run {
                    isSending = false
                    handleSent()
                }
            } catch {
                print("⚠️ [LeeoFeedbackView.sendFeedback] CloudKit 제출 실패: \(error)")
                await MainActor.run {
                    isSending = false
                    sendFailure = LeeoFeedbackService.SendFailure(error)
                }
            }
        }
    }

    private func sendViaEmail() {
        let subject = selectedType.emailSubject(appName: Spec.appName)
        let body = buildEmailBody()
        // 1) 앱이 직접 주입한 폴백이 있으면 우선 사용(기존 계약 유지).
        if let emailFallback, emailFallback(subject, body) {
            handleSent()
            return
        }
        // 2) LeeoKit 내장 네이티브 메일 컴포저 (iOS/macCatalyst) — 앱별 EmailController 불필요.
        #if canImport(MessageUI)
        if LeeoMailComposer.canSendMail {
            showMailComposer = true
            return
        }
        #endif
        // 3) mailto: 링크 폴백.
        #if os(iOS)
        showMailFallback = true
        #else
        openMailtoURL()
        handleSent()
        #endif
    }

    /// 나눠 받은 답을 보낼 글 하나로 조립한 것. CloudKit·메일·mailto 가 같은 글을 쓴다.
    private var composedMessage: String {
        LeeoFeedbackComposer.compose(type: selectedType, category: activeCategory,
                                     answers: answers, note: message)
    }

    /// 붙인 사진의 JPEG. 사진을 안 받는 앱에서는 늘 빈 배열이다.
    private var screenshotData: [Data] {
        #if canImport(UIKit)
        return Spec.feedback.acceptsScreenshots ? screenshots.map(\.jpeg) : []
        #else
        return []
        #endif
    }

    private func buildEmailBody() -> String {
        var lines = [composedMessage, "", "---", deviceInfo]
        let name = contactName.trimmingCharacters(in: .whitespacesAndNewlines)
        let email = contactEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { lines.append("\(L("이름", comment: "Contact name label")): \(name)") }
        if !email.isEmpty { lines.append("\(L("이메일", comment: "Contact email label")): \(email)") }
        return lines.joined(separator: "\n")
    }

    /// 사진은 mailto 로 보낼 수 없다. 붙였는데 조용히 빠지면 보낸 사람은 갔다고 믿는다.
    private var mailtoBody: String {
        let shots = screenshotData.count
        guard shots > 0 else { return buildEmailBody() }
        let note = String(format: L("사진 %d장을 붙이셨는데 이 경로로는 함께 보낼 수 없어요. 메일에 직접 첨부해 주세요.",
                                    comment: "mailto cannot attach screenshots note"), shots)
        return buildEmailBody() + "\n\n" + note
    }

    private func openMailtoURL() {
        let subject = selectedType.emailSubject(appName: Spec.appName)
        let raw = "mailto:\(Spec.developerEmail)?subject=\(subject)&body=\(mailtoBody)"
        guard let encoded = raw.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: encoded) else { return }
        openURL(url)
    }

    private func handleSent() {
        // 보내기에 성공한 값만 기억한다 - 쓰다 만 이메일을 다음번에 들이밀지 않기 위해서다.
        if showsContactFields {
            LeeoFeedbackService(spec: Spec.self)
                .rememberContact(name: contactName, email: contactEmail)
        }
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.4, dampingFraction: 0.7)) { didSend = true }
        // 확인 카드는 잠깐 섰다가 창과 함께 닫힌다. 보지 못하는 사람에게도 갔다는 것을 말해 준다.
        AccessibilityNotification.Announcement(sentMessage).post()
        // 연출이 있으면 연출이 끝나며 닫는다.
        guard !LeeoStagePolicy.plays(.send, reduceMotion: reduceMotion) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { dismiss() }
    }
}
#endif
