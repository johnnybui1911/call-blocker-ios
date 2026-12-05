import BlockerCore
import CallKit
import Foundation

/// User-facing Vietnamese copy. The words "quy tắc", "extension", "CallKit" and
/// "E.164" stay out of anything a user reads.
enum Vietnamese {
    static func count(_ value: UInt64) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "vi_VN")
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// `028 888…` for a range, `090 123 4567` for one number.
    static func title(for rule: BlockRule) -> String {
        let number = NumberDisplay.formatted(pattern: rule.pattern)
        return rule.kind == .prefix ? number + "…" : number
    }

    static func name(for rule: BlockRule) -> String {
        NumberDisplay.formatted(pattern: rule.pattern)
    }

    static func tag(for rule: BlockRule) -> String {
        rule.kind == .prefix ? "Đầu số" : "Một số"
    }

    static func detail(for rule: BlockRule, count: UInt64) -> String? {
        guard rule.kind == .prefix else { return nil }
        return "\(self.count(count)) số bắt đầu bằng \(name(for: rule))"
    }

    static func message(for error: RuleValidationError) -> String {
        switch error {
        case .normalization(let normalizeError):
            return message(for: normalizeError)
        case .targetLengthOutOfRange:
            return "Độ dài số phải từ \(Limits.minimumTargetLength - 1) đến \(Limits.maximumTargetLength - 1) chữ số."
        case .prefixTooShort:
            return "Nhập ít nhất \(Limits.minimumPrefixDigits) số đầu, ví dụ 028 888. iPhone không cho chặn dải số rộng hơn."
        case .prefixNotShorterThanTarget:
            return "Số này đã đủ dài. Chọn “Một số” trong phần Nâng cao, hoặc tăng độ dài số."
        case .fullNumberTooShort:
            return "Số này còn thiếu chữ số."
        case .fullNumberTooLong:
            return "Số này dài quá. Kiểm tra lại giúp nhé."
        case .expansionExceedsHardCap:
            return "Dải số này quá lớn. Nhập thêm chữ số để thu hẹp."
        case .expansionOverflow:
            return "Dải số này quá lớn. Nhập thêm chữ số để thu hẹp."
        }
    }

    static func message(for error: NormalizeError) -> String {
        switch error {
        case .empty:
            return "Nhập số bạn muốn chặn."
        case .invalidCharacters:
            return "Số điện thoại chỉ gồm chữ số."
        case .notVietnamese:
            return "Hiện chỉ chặn được số Việt Nam (bắt đầu bằng 0 hoặc +84)."
        case .tooLong:
            return "Số này dài quá. Kiểm tra lại giúp nhé."
        }
    }

    static func reloadMessage(for error: Error) -> String {
        let nsError = error as NSError
        guard nsError.domain == CXErrorDomainCallDirectoryManager,
              let code = CXErrorCodeCallDirectoryManagerError.Code(rawValue: nsError.code) else {
            return "Chưa cập nhật được danh sách chặn. Chạm “Thử lại”."
        }
        switch code {
        case .unknown:
            return "Chưa cập nhật được danh sách chặn. Chạm “Thử lại”."
        case .noExtensionFound:
            return "Bản cài này thiếu phần chặn cuộc gọi. Hãy cài lại ứng dụng."
        case .loadingInterrupted:
            return "Cập nhật chưa xong. Chạm “Thử lại”."
        case .entriesOutOfOrder, .duplicateEntries:
            return "Có lỗi từ phía ứng dụng. Số của bạn vẫn được lưu. Chạm “Thử lại”."
        case .maximumEntriesExceeded:
            return "iPhone không nhận vì danh sách quá lớn. Bỏ bớt dải số rồi thử lại."
        case .extensionDisabled:
            return "Chưa bật chặn cuộc gọi trong Cài đặt. Chạm “Bật ngay”."
        case .currentlyLoading:
            return "Đang cập nhật danh sách. Đợi vài giây nhé."
        case .unexpectedIncrementalRemoval:
            return "Cập nhật chưa xong. Chạm “Thử lại”."
        @unknown default:
            return "Chưa cập nhật được danh sách chặn. Chạm “Thử lại”."
        }
    }

    static func hardCapMessage(count: UInt64) -> String {
        "Danh sách đã đầy (\(self.count(count))/\(self.count(Limits.hardCap)) số). Bỏ bớt một dải số rồi thử lại."
    }

    static var softCapMessage: String {
        "Danh sách đang rất lớn. Nếu thấy chặn không ổn định, hãy bỏ bớt dải số."
    }

    static let alreadyInList = "Số này đã có trong danh sách."

    // MARK: Chỉ cảnh báo

    /// What iOS shows for a warn-only number whose note is empty. Neutral on purpose:
    /// the app never calls a number a scam on the user's behalf.
    static let fallbackWarnLabel = "Cảnh báo (AntiCall)"

    static func actionName(_ action: RuleAction) -> String {
        action == .block ? "Chặn" : "Chỉ cảnh báo"
    }

    /// One line under the choice in the add sheet.
    static func actionHint(_ action: RuleAction) -> String {
        switch action {
        case .block:
            return "Máy không đổ chuông khi số này gọi đến."
        case .warn:
            return "Máy vẫn đổ chuông và hiện dòng ghi chú bên dưới thay cho số. Hợp với dải số bạn chưa chắc."
        }
    }

    /// The label iOS will show for this note, as the sheet previews it.
    static func warnLabel(for note: String) -> String {
        WarnLabel.clean(note) ?? fallbackWarnLabel
    }

    /// Hero line under "Đang bảo vệ".
    static func coverage(blocked: UInt64, warned: UInt64) -> String {
        switch (blocked, warned) {
        case (_, 0):
            return "Đang chặn \(count(blocked)) số."
        case (0, _):
            return "Đang cảnh báo \(count(warned)) số."
        default:
            return "Đang chặn \(count(blocked)) số, cảnh báo \(count(warned)) số."
        }
    }

    static let localOnlySaved = "Đã lưu trên máy. Bản cài thử này chưa chặn được cuộc gọi."

    /// The question after a second number that starts like one already blocked.
    static func rangeOffer(_ suggestion: RangeSuggestion) -> String {
        let name = NumberDisplay.formatted(pattern: suggestion.pattern)
        let kind = suggestion.targetLength >= 12 ? "số bàn" : "số"
        return "Bạn đã chặn \(suggestion.coveredRuleIDs.count) số bắt đầu bằng \(name). "
            + "Chặn cả dải sẽ chặn \(count(suggestion.count)) \(kind), "
            + "từ \(NumberDisplay.formatted(number: suggestion.first)) đến \(NumberDisplay.formatted(number: suggestion.last))."
    }
}
