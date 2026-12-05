import BlockerCore
import SwiftUI
import UniformTypeIdentifiers

private struct ExportPayload: Identifiable {
    let id = UUID()
    let url: URL
}

private enum HomeSheet: Identifiable {
    case block(BlockNumberRoute)
    case setup
    case received(ReceivedList)

    var id: String {
        switch self {
        case .block(let route): return "block-" + route.id
        case .setup: return "setup"
        case .received(let list): return "received-" + list.id.uuidString
        }
    }
}

/// Layout A "Lá chắn": one status, the blocked numbers, one "Chặn số" button.
struct HomeView: View {
    @EnvironmentObject private var store: RuleStore
    @EnvironmentObject private var status: ExtensionStatus
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system.rawValue

    /// Debug demo only: opens the sheet with this text typed in.
    var demoInput: String?
    /// Debug demo only: `block`, `unblock` or `fail`, run once after launch.
    var demoAction: String?

    @State private var sheet: HomeSheet?
    @State private var pendingDelete: BlockRule?
    @State private var importing = false
    /// The range offered after a second near-identical number, shown once the sheet is gone.
    @State private var offeredRange: RangeSuggestion?
    /// The guide opens by itself until blocking is switched on or the first number is added.
    @AppStorage(FirstRun.guideDoneKey) private var guideDone = false
    @State private var lookupQuery = ""
    @FocusState private var lookupFocused: Bool
    @State private var exportPayload: ExportPayload?
    @State private var toastTask: Task<Void, Never>?
    @State private var cardWidth: CGFloat = 0

    private var cardShape: RoundedRectangle { RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous) }

    private var homeStatus: HomeStatus {
        HomeStatus.resolve(
            blockingSwitch: status.blockingSwitch,
            listReachesSystem: store.usesAppGroup,
            numbersCovered: store.build.totalCount
        )
    }

    private var hasWarnEntries: Bool { store.rules.contains { $0.action == .warn } }

    private func removeVerb(_ rule: BlockRule) -> String {
        rule.action == .warn ? "Bỏ cảnh báo" : "Bỏ chặn"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                hero
                if store.build.reachesSoftCap && !store.build.hardCapExceeded {
                    Text(Vietnamese.softCapMessage)
                        .font(Theme.font(.subheadline))
                        .foregroundStyle(Theme.warnText)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(Theme.surface, in: cardShape)
                        .padding(.bottom, 16)
                }
                Text(hasWarnEntries ? "Số chặn và cảnh báo (\(store.rules.count))" : "Số đang chặn (\(store.rules.count))")
                    .font(Theme.font(.subheadline, weight: .heavy))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 12)
                    .padding(.horizontal, 8)
                    .padding(.bottom, store.rules.isEmpty ? 8 : 4)
                    .accessibilityAddTraits(.isHeader)
                if !store.rules.isEmpty {
                    lookup
                }
                if !store.rules.isEmpty {
                    Text(hasWarnEntries ? "← Vuốt một dòng sang trái để sửa hoặc bỏ" : "← Vuốt một dòng sang trái để bỏ chặn")
                        .font(Theme.font(.footnote))
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 8)
                        .padding(.bottom, 8)
                }
                listCard
                VStack(spacing: 6) {
                    Text("Số bạn chặn sẽ không làm máy đổ chuông.\nKhông cần tài khoản. Không đọc danh bạ.")
                    if hasWarnEntries {
                        Text("Số chỉ cảnh báo vẫn đổ chuông, kèm ghi chú của bạn.")
                    }
                }
                .font(Theme.font(.footnote))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .padding(.top, 16)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
        .background(Theme.backdrop.ignoresSafeArea())
        .animation(reduceMotion ? nil : Theme.Motion.spring, value: store.rules)
        .safeAreaInset(edge: .top, spacing: 0) { topBar }
        .safeAreaInset(edge: .bottom, spacing: 0) { dock }
        .overlay(alignment: .top) { toast }
        .overlay(alignment: .top) {
            ConfettiBurst(trigger: reduceMotion ? 0 : store.blockedCount)
                .padding(.top, 150)
        }
        .task {
            #if DEBUG
            let arguments = ProcessInfo.processInfo.arguments
            if let flag = arguments.firstIndex(of: "-lookup"), arguments.indices.contains(flag + 1) {
                lookupQuery = arguments[flag + 1]
            }
            if let flag = arguments.firstIndex(of: "-openFile"), arguments.indices.contains(flag + 1) {
                // Same path as a file opened from AirDrop, Zalo or Files.
                openReceived(ListFile.read(URL(fileURLWithPath: arguments[flag + 1])))
            }
            guard let demoAction else { return }
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            switch demoAction {
            case "unblock": if let first = store.rules.first { store.delete(first.id) }
            case "suggest":
                // Shares its first six digits with 0901 234 567 in the sample list.
                if let rule = try? RuleFactory.make(kind: .fullNumber, rawInput: "0901239999", targetLength: 11, enabled: true, note: "").get() { store.upsert(rule) }
            default:
                if let rule = try? RuleFactory.make(kind: .fullNumber, rawInput: "0912345678", targetLength: NumberInput.interpret("0912345678").targetLength, enabled: true, note: "").get() { store.upsert(rule) }
            }
            #endif
        }
        .task { await openGuideOnFirstRun() }
        .onChange(of: status.phase) { phase in
            if phase == .enabled { guideDone = true }
        }
        .onChange(of: store.rules.isEmpty) { isEmpty in
            if !isEmpty { guideDone = true }
        }
        .onChange(of: store.rangeSuggestion) { suggestion in
            // Shown straight away only when no sheet is up; otherwise after it closes.
            if suggestion != nil, sheet == nil { offerRangeIfAny() }
        }
        .onOpenURL { url in openReceived(ListFile.read(url)) }
        .onAppear {
            status.refresh()
            if let demoInput { sheet = .block(.create(prefill: demoInput)) }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            status.refresh()
        }
        .onChange(of: store.banner) { scheduleToastDismissal(for: $0) }
        .onChange(of: store.blockedCount) { _ in Haptics.blocked() }
        .sheet(item: $sheet, onDismiss: offerRangeIfAny) { item in
            switch item {
            case .block(let route):
                BlockNumberSheet(route: route, focusOnAppear: demoInput == nil)
            case .setup:
                SetupSheet(onBlockNumber: { text in sheet = .block(.create(prefill: text)) })
            case .received(let list):
                ImportPreviewSheet(received: list)
            }
        }
        .sheet(item: $exportPayload) { payload in
            ActivityView(items: [payload.url])
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: ListFile.readableTypes, onCompletion: importFile)
        .alert(
            "\(pendingDelete.map(removeVerb) ?? "Bỏ chặn") \(pendingDelete.map(Vietnamese.name(for:)) ?? "")?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
        ) {
            Button(pendingDelete.map(removeVerb) ?? "Bỏ chặn", role: .destructive) {
                if let pendingDelete { store.delete(pendingDelete.id) }
                pendingDelete = nil
            }
            Button("Giữ lại", role: .cancel) { pendingDelete = nil }
        }
        .alert(
            offeredRange.map { "Chặn cả dải \(NumberDisplay.formatted(pattern: $0.pattern))…?" } ?? "",
            isPresented: Binding(get: { offeredRange != nil }, set: { if !$0 { offeredRange = nil } }),
            presenting: offeredRange
        ) { suggestion in
            Button("Chặn cả dải") {
                Haptics.tap()
                store.upsert(suggestion.makeRule())
                offeredRange = nil
            }
            // For a range the user is not sure about: the phone still rings, with a label.
            Button("Chỉ cảnh báo cả dải") {
                Haptics.tap()
                store.upsert(suggestion.makeRule(action: .warn))
                offeredRange = nil
            }
            Button("Để sau", role: .cancel) { offeredRange = nil }
        } message: { suggestion in
            Text(Vietnamese.rangeOffer(suggestion))
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 8) {
            Text("AntiCall")
                .font(Theme.font(.headline, weight: .heavy))
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            Menu {
                Button { sheet = .setup } label: { Label("Cách bật chặn cuộc gọi", systemImage: "questionmark.circle") }
                Button(action: exportList) { Label("Gửi danh sách chặn", systemImage: "square.and.arrow.up") }
                Button { importing = true } label: { Label("Nhận danh sách từ tệp", systemImage: "square.and.arrow.down") }
                Picker("Giao diện", selection: $appearance) {
                    Text("Theo hệ thống").tag(Appearance.system.rawValue)
                    Text("Sáng").tag(Appearance.light.rawValue)
                    Text("Tối").tag(Appearance.dark.rawValue)
                }
            } label: {
                CircleIcon(systemName: "ellipsis", title: "Thêm tùy chọn")
            }
            // The system menu exposes its inner button and glyph as extra elements.
            // Collapse them so VoiceOver meets one button; activating it taps the menu.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Thêm tùy chọn")
            .accessibilityAddTraits(.isButton)
        }
        // The bar keeps a readable size at the largest text settings; the Large Content
        // Viewer shows the full-size label on long press.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        // Opaque, in the same colour the backdrop starts with, so scrolled rows pass
        // under it instead of colliding with the title and the status bar.
        .background(Theme.bgTop.ignoresSafeArea(edges: .top))
    }

    // MARK: Hero

    private struct HeroCopy {
        var title: String
        var detail: String
        var action: String?
    }

    private var heroCopy: HeroCopy {
        switch homeStatus {
        case .protecting:
            return HeroCopy(title: "Đang bảo vệ",
                            detail: Vietnamese.coverage(blocked: store.build.mergedCount, warned: store.build.warnedCount))
        case .readyButEmpty:
            return HeroCopy(title: "Đã bật", detail: "Thêm số đầu tiên để bắt đầu chặn.")
        case .off:
            return HeroCopy(title: "Chưa bật chặn", detail: "Còn một bước trong Cài đặt để bắt đầu chặn.", action: "Bật ngay")
        case .unchecked:
            return HeroCopy(title: "Chưa kiểm tra được", detail: "Mở Cài đặt để xem chặn cuộc gọi đã bật chưa.", action: "Mở Cài đặt")
        case .listUnavailable:
            return HeroCopy(title: "Chưa chặn được", detail: "Bản cài thử này chưa chặn được cuộc gọi. Số bạn nhập vẫn được lưu.", action: "Xem chi tiết")
        }
    }

    private var isProtectedLook: Bool { homeStatus == .protecting || homeStatus == .readyButEmpty }

    private var hero: some View {
        let copy = heroCopy
        return VStack(spacing: 4) {
            ShieldView(isProtected: isProtectedLook, stampTrigger: store.blockedCount)
                .padding(.top, 20)
            Text(copy.title)
                .font(Theme.font(.title, weight: .heavy))
                .foregroundStyle(isProtectedLook ? Theme.protectedText : Theme.dangerText)
                .padding(.top, 14)
                .accessibilityAddTraits(.isHeader)
            Text(copy.detail)
                .font(Theme.font(.body))
                .foregroundStyle(Theme.muted)
                .monospacedDigit()
            if let action = copy.action {
                Button { sheet = .setup } label: {
                    Text(action)
                        .font(Theme.font(.headline, weight: .heavy))
                        .foregroundStyle(Theme.onDanger)
                        .padding(.horizontal, 24)
                        .frame(minHeight: 48)
                        .background(Theme.danger, in: Capsule())
                        .shadow(color: Theme.glowOff, radius: 12, y: 8)
                }
                .buttonStyle(PressableStyle())
                .padding(.top, 12)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 8)
        .padding(.bottom, 16)
    }

    // MARK: List

    private var listCard: some View {
        VStack(spacing: 0) {
            if store.rules.isEmpty {
                emptyState
            } else if visibleRules.isEmpty {
                Text("Không có số nào trong danh sách khớp với “\(lookupQuery)”.")
                    .font(Theme.font(.subheadline))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .padding(.horizontal, 16)
            } else {
                ForEach(Array(visibleRules.enumerated()), id: \.element.id) { index, rule in
                    if index > 0 {
                        Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, 16)
                    }
                    SwipeRow(width: cardWidth,
                             onEdit: { sheet = .block(.edit(rule.id)) },
                             onDelete: { pendingDelete = rule },
                             deleteTitle: removeVerb(rule)) {
                        row(rule)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .background(GeometryReader { proxy in Color.clear.preference(key: CardWidthKey.self, value: proxy.size.width) })
        .onPreferenceChange(CardWidthKey.self) { cardWidth = $0 }
        .background(Theme.surface)
        .clipShape(cardShape)
        .shadow(color: Theme.shadow, radius: 16, y: 10)
    }

    private var visibleRules: [BlockRule] { RuleLookup.filter(store.rules, query: lookupQuery) }

    private var lookup: some View {
        VStack(spacing: 8) {
            LookupField(query: $lookupQuery, focused: $lookupFocused)
            LookupVerdictCard(verdict: RuleLookup.verdict(for: lookupQuery, in: store.rules)) { number in
                lookupFocused = false
                sheet = .block(.create(prefill: number))
            }
        }
        .padding(.bottom, 8)
    }

    private var emptyState: some View {
        VStack(spacing: 4) {
            Text("Chưa chặn số nào")
                .font(Theme.font(.headline, weight: .heavy))
                .foregroundStyle(Theme.ink)
            Text("Nhập một số, hoặc vài số đầu để chặn cả dải số.")
                .font(Theme.font(.subheadline))
                .foregroundStyle(Theme.muted)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 16)
    }

    /// One row is one VoiceOver element: a switch named after the number, with
    /// "Sửa" and "Bỏ chặn" (or "Bỏ cảnh báo") as custom actions.
    private func row(_ rule: BlockRule) -> some View {
        let estimate = store.build.estimates.first { $0.id == rule.id }
        let detail = estimate?.invalid == true
            ? "Đầu số này quá ngắn nên chưa được chặn. Chạm để sửa."
            : Vietnamese.detail(for: rule, count: estimate?.count ?? 0)
        let isOn = Binding(get: { rule.enabled }, set: { Haptics.tap(); store.setEnabled(rule.id, $0) })
        let isWarn = rule.action == .warn
        let spoken = [Vietnamese.tag(for: rule), isWarn ? Vietnamese.actionName(.warn) : nil,
                      Vietnamese.name(for: rule), detail, rule.note.isEmpty ? nil : rule.note]
            .compactMap { $0 }.joined(separator: ", ")
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(Vietnamese.tag(for: rule))
                        .font(Theme.font(.caption2, weight: .heavy))
                        .foregroundStyle(Theme.tagInk)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Theme.tagBg, in: Capsule())
                    if isWarn {
                        Label(Vietnamese.actionName(.warn), systemImage: "bell.fill")
                            .font(Theme.font(.caption2, weight: .heavy))
                            .foregroundStyle(Theme.warnText)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Theme.field, in: Capsule())
                    }
                }
                Text(Vietnamese.title(for: rule))
                    .font(Theme.font(.headline, weight: .heavy))
                    .foregroundStyle(Theme.ink)
                    .monospacedDigit()
                if let detail {
                    Text(detail)
                        .font(Theme.font(.footnote))
                        .foregroundStyle(estimate?.invalid == true ? Theme.dangerText : Theme.muted)
                        .monospacedDigit()
                }
                if !rule.note.isEmpty {
                    Text(rule.note)
                        .font(Theme.font(.footnote))
                        .foregroundStyle(Theme.muted)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opacity(rule.enabled ? 1 : 0.5)
            .contentShape(Rectangle())
            .onTapGesture { sheet = .block(.edit(rule.id)) }

            Toggle(isWarn ? "Bật" : "Chặn", isOn: isOn)
                .labelsHidden()
                .tint(Theme.accent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Theme.surface)
        .accessibilityElement(children: .ignore)
        .accessibilityRepresentation {
            Toggle(spoken, isOn: isOn)
        }
        .accessibilityValue(rule.enabled ? (isWarn ? "Đang cảnh báo" : "Đang chặn") : "Tạm ngưng")
        .accessibilityAction(named: "Sửa") { sheet = .block(.edit(rule.id)) }
        .accessibilityAction(named: Text(removeVerb(rule))) { pendingDelete = rule }
    }

    // MARK: Dock and toast

    private var dock: some View {
        Button {
            Haptics.tap()
            sheet = .block(.create(prefill: ""))
        } label: {
            Text("Chặn số")
                .font(Theme.font(.headline, weight: .heavy))
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .frame(maxWidth: .infinity, minHeight: Theme.Size.buttonHeight)
                .foregroundStyle(Theme.onAccent)
                .background(Theme.accent, in: Capsule())
                .shadow(color: Theme.glowOn, radius: 14, y: 10)
        }
        .buttonStyle(PressableStyle())
        .accessibilityShowsLargeContentViewer { Text("Chặn số") }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(LinearGradient(colors: [Theme.bg.opacity(0), Theme.bg], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.45)).ignoresSafeArea())
    }

    @ViewBuilder
    private var toast: some View {
        if let banner = store.banner {
            ToastView(banner: banner, onRetry: store.reloadFailed ? { store.reloadFromUser() } : nil)
                .padding(.top, 56)
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                .onTapGesture { store.banner = nil }
                .accessibilityAddTraits(.isStaticText)
        }
    }

    private func scheduleToastDismissal(for banner: RuleStore.Banner?) {
        toastTask?.cancel()
        guard let banner else { return }
        if case .error = banner { return } // Errors stay until the user reads and taps them.
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : Theme.Motion.fast) { store.banner = nil }
        }
    }

    // MARK: First run and range offer

    /// Opens the guide on launch while it is not done, the list is empty and iOS has not
    /// reported the switch on. An owner who updates with numbers in the list never sees it,
    /// and a build that can never reach "Đã bật" stops once a number is added.
    private func openGuideOnFirstRun() async {
        guard !guideDone, demoInput == nil else { return }
        // Give the status check a moment so an enabled phone skips the guide.
        try? await Task.sleep(nanoseconds: 700_000_000)
        guard !guideDone, store.rules.isEmpty, status.phase != .enabled, sheet == nil else { return }
        sheet = .setup
    }

    private func offerRangeIfAny() {
        guard let suggestion = store.rangeSuggestion else { return }
        store.rangeSuggestion = nil
        offeredRange = suggestion
    }

    // MARK: Send and receive

    private func exportList() {
        do {
            exportPayload = ExportPayload(url: try store.exportFileURL())
        } catch {
            store.banner = .error("Không tạo được tệp danh sách. \(error.localizedDescription)")
        }
    }

    private func importFile(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            store.banner = .error("Không mở được tệp. \(error.localizedDescription)")
        case .success(let url):
            openReceived(ListFile.read(url))
        }
    }

    private func openReceived(_ result: Result<[BlockRule], ListImport.ReadError>) {
        switch result {
        case .failure(let error):
            store.banner = .error(ListFile.message(for: error))
        case .success(let incoming):
            sheet = .received(ReceivedList(rows: ListImport.plan(incoming: incoming, existing: store.rules)))
        }
    }
}

struct HomeView_Previews: PreviewProvider {
    static var previews: some View {
        HomeView()
            .environmentObject(RuleStore(preview: true))
            .environmentObject(ExtensionStatus(preview: .disabled))
    }
}
