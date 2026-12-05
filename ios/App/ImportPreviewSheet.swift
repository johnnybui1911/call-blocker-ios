import BlockerCore
import SwiftUI

/// A list someone sent, opened from a file.
struct ReceivedList: Identifiable {
    let id = UUID()
    let rows: [ListImport.Row]
}

/// Shows every row of a received list before anything changes. Each new row can be
/// unticked; rows already in the list, repeated or unreadable are shown but never added.
struct ImportPreviewSheet: View {
    @EnvironmentObject private var store: RuleStore
    @Environment(\.dismiss) private var dismiss
    let received: ReceivedList

    @State private var selected: Set<Int>

    init(received: ReceivedList) {
        self.received = received
        _selected = State(initialValue: Set(received.rows.filter(\.canMerge).map(\.id)))
    }

    private var mergeable: [ListImport.Row] { received.rows.filter(\.canMerge) }
    private var merged: [BlockRule] { ListImport.merged(existing: store.rules, rows: received.rows, selected: selected) }
    private var build: BlocklistBuild { BlocklistBuild.evaluate(rules: merged) }
    private var addedNumbers: UInt64 {
        let now = store.build.mergedCount
        let after = build.mergedCount
        return after > now ? after - now : 0
    }
    private var addedWarned: UInt64 {
        let now = store.build.warnedCount
        let after = build.warnedCount
        return after > now ? after - now : 0
    }
    private var canMerge: Bool { !selected.isEmpty && !build.hardCapExceeded }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(summary)
                        .font(Theme.font(.subheadline))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Chỉ giữ những số bạn muốn chặn hoặc cảnh báo. Người gửi tệp chịu trách nhiệm về nội dung của tệp.")
                        .font(Theme.font(.footnote))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    if mergeable.count > 1 {
                        HStack {
                            Spacer()
                            let all = selected.count == mergeable.count
                            Button {
                                Haptics.tap()
                                selected = all ? [] : Set(mergeable.map(\.id))
                            } label: {
                                CircleIcon(systemName: all ? "checklist.unchecked" : "checklist.checked",
                                           title: all ? "Bỏ chọn tất cả" : "Chọn tất cả")
                            }
                            .buttonStyle(PressableStyle())
                        }
                    }
                    VStack(spacing: 0) {
                        ForEach(Array(received.rows.enumerated()), id: \.element.id) { index, row in
                            if index > 0 {
                                Rectangle().fill(Theme.hairline).frame(height: 1).padding(.leading, 56)
                            }
                            rowView(row)
                        }
                    }
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.field, style: .continuous))
                    if build.hardCapExceeded {
                        Text(Vietnamese.hardCapMessage(count: build.totalCount))
                            .font(Theme.font(.footnote))
                            .foregroundStyle(Theme.warnText)
                    }
                }
                .padding(20)
            }
            .background(Theme.sheet.ignoresSafeArea())
            .navigationTitle("Nhận danh sách chặn")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { CircleIcon(systemName: "xmark", title: "Hủy") }
                        .buttonStyle(PressableStyle())
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(action: merge) {
                    Text(selected.isEmpty ? "Chưa chọn số nào" : "Thêm \(selected.count) mục vào danh sách")
                        .font(Theme.font(.headline, weight: .heavy))
                        .frame(maxWidth: .infinity, minHeight: Theme.Size.buttonHeight)
                        .foregroundStyle(canMerge ? Theme.onAccent : Theme.muted)
                        .background(canMerge ? Theme.accent : Theme.field, in: Capsule())
                }
                .buttonStyle(PressableStyle())
                .disabled(!canMerge)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
                .background(Theme.sheet)
            }
        }
        .tint(Theme.protectedText)
        .presentationDetents([.large])
    }

    private var summary: String {
        let skipped = received.rows.count - mergeable.count
        var text = "Tệp có \(received.rows.count) mục, \(mergeable.count) mục mới."
        if skipped > 0 { text += " \(skipped) mục đã có hoặc không đọc được sẽ được bỏ qua." }
        if !selected.isEmpty {
            text += " Sẽ chặn thêm \(Vietnamese.count(addedNumbers)) số."
            if addedWarned > 0 { text += " Cảnh báo thêm \(Vietnamese.count(addedWarned)) số." }
        }
        return text
    }

    private func rowView(_ row: ListImport.Row) -> some View {
        let isOn = selected.contains(row.id)
        return Button {
            guard row.canMerge else { return }
            Haptics.tap()
            if isOn { selected.remove(row.id) } else { selected.insert(row.id) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: row.canMerge ? (isOn ? "checkmark.circle.fill" : "circle") : "minus.circle")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(row.canMerge && isOn ? Theme.accent : Theme.muted)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.status == .invalid ? (row.rule.rawInput.isEmpty ? row.rule.pattern : row.rule.rawInput) : Vietnamese.title(for: row.rule))
                        .font(Theme.font(.headline, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                        .monospacedDigit()
                    Text(detail(row))
                        .font(Theme.font(.footnote))
                        .foregroundStyle(row.canMerge ? Theme.muted : Theme.warnText)
                        .monospacedDigit()
                    if !row.rule.note.isEmpty, row.status != .invalid {
                        Text(row.rule.note)
                            .font(Theme.font(.footnote))
                            .foregroundStyle(Theme.muted)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
            .opacity(row.canMerge ? 1 : 0.6)
        }
        .buttonStyle(.plain)
        .disabled(!row.canMerge)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(row.canMerge && isOn ? .isSelected : [])
    }

    private func detail(_ row: ListImport.Row) -> String {
        switch row.status {
        case .new:
            let paused = row.rule.enabled ? "" : " Tạm ngưng."
            let warn = row.rule.action == .warn ? " Chỉ cảnh báo." : ""
            return row.rule.kind == .prefix
                ? "Cả dải, \(Vietnamese.count(row.count)) số.\(warn)\(paused)"
                : "Một số.\(warn)\(paused)"
        case .alreadyInList: return "Đã có trong danh sách của bạn."
        case .repeatedInFile: return "Trùng với một dòng phía trên."
        case .invalid: return "Không đọc được số này."
        }
    }

    private func merge() {
        guard canMerge else { return }
        if store.merge(merged) {
            dismiss()
        }
    }
}
