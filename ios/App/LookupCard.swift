import BlockerCore
import SwiftUI

/// The search field above the list. It filters the list and, for a complete number,
/// says whether calls from it are blocked and by which entry.
struct LookupField: View {
    @Binding var query: String
    @FocusState.Binding var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.muted)
                .accessibilityHidden(true)
            TextField("Tra số hoặc tìm trong danh sách", text: $query)
                .font(Theme.font(.body))
                .keyboardType(.numbersAndPunctuation)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($focused)
                .accessibilityLabel("Tra số hoặc tìm trong danh sách")
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(Theme.muted)
                        .frame(width: Theme.Size.touchTarget, height: Theme.Size.touchTarget)
                }
                .accessibilityLabel("Xóa ô tra số")
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, query.isEmpty ? 16 : 0)
        .frame(minHeight: 52)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.field, style: .continuous))
        .shadow(color: Theme.shadow, radius: 8, y: 4)
    }
}

/// The answer under the search field.
struct LookupVerdictCard: View {
    let verdict: RuleLookup.Verdict
    /// Opens Chặn số with this number.
    let onBlock: (String) -> Void

    var body: some View {
        if let copy {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: copy.icon)
                    .font(.system(size: 22, weight: .heavy))
                    .foregroundStyle(copy.tone)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(copy.title)
                        .font(Theme.font(.headline, weight: .heavy))
                        .foregroundStyle(copy.tone)
                    if let detail = copy.detail {
                        Text(detail)
                            .font(Theme.font(.footnote))
                            .foregroundStyle(Theme.muted)
                            .monospacedDigit()
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if case .notBlocked(let pattern) = verdict {
                    Button { onBlock(NumberDisplay.national(pattern)) } label: {
                        CircleIcon(systemName: "hand.raised.fill", title: "Chặn số này")
                    }
                    .buttonStyle(PressableStyle())
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(copy.background, in: RoundedRectangle(cornerRadius: Theme.Radius.field, style: .continuous))
            .accessibilityElement(children: .combine)
        }
    }

    private struct Copy {
        var icon: String
        var title: String
        var detail: String?
        var tone: Color
        var background: Color
    }

    private var copy: Copy? {
        switch verdict {
        case .none:
            return nil
        case .invalid:
            return Copy(icon: "exclamationmark.circle", title: "Không phải số Việt Nam",
                        detail: "Nhập số bắt đầu bằng 0 hoặc +84.", tone: Theme.warnText, background: Theme.field)
        case .blocked(let rules):
            return Copy(icon: "checkmark.shield.fill", title: "Đang bị chặn",
                        detail: Self.by(rules), tone: Theme.okInk, background: Theme.okBg)
        case .rangeBlocked(let rules):
            return Copy(icon: "checkmark.shield.fill", title: "Cả dải này đang bị chặn",
                        detail: Self.by(rules), tone: Theme.okInk, background: Theme.okBg)
        case .warned(let rules):
            return Copy(icon: "bell.fill", title: "Chỉ cảnh báo, không chặn",
                        detail: Self.warnedDetail(rules), tone: Theme.warnText, background: Theme.field)
        case .rangeWarned(let rules):
            return Copy(icon: "bell.fill", title: "Cả dải này chỉ được cảnh báo",
                        detail: Self.warnedDetail(rules), tone: Theme.warnText, background: Theme.field)
        case .paused(let rules):
            return Copy(icon: "pause.circle.fill", title: "Chưa chặn: đang tạm ngưng",
                        detail: "Có trong danh sách (\(rules.map(Vietnamese.title(for:)).joined(separator: ", "))) nhưng đang tắt, nên máy vẫn đổ chuông.",
                        tone: Theme.warnText, background: Theme.field)
        case .notBlocked:
            return Copy(icon: "phone.fill", title: "Chưa chặn",
                        detail: "Không có trong danh sách. Số này gọi đến máy vẫn đổ chuông.", tone: Theme.ink, background: Theme.field)
        }
    }

    /// Which entry warns, and the label iOS shows.
    private static func warnedDetail(_ rules: [BlockRule]) -> String {
        let label = rules.first.map { Vietnamese.warnLabel(for: $0.note) } ?? Vietnamese.fallbackWarnLabel
        return by(rules) + "\nMáy vẫn đổ chuông và hiện “\(label)”."
    }

    private static func by(_ rules: [BlockRule]) -> String {
        rules.map { rule in
            rule.kind == .prefix ? "Bởi đầu số \(Vietnamese.title(for: rule))" : "Bởi số \(Vietnamese.name(for: rule)) trong danh sách"
        }.joined(separator: "\n")
    }
}
