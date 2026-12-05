import BlockerCore
import Foundation
import UniformTypeIdentifiers

/// The file a block list travels in, through AirDrop, Zalo, Mail or Files.
/// Its content is the backup format (a JSON array of entries); only the name and
/// type change, so iOS offers AntiCall when someone opens it.
enum ListFile {
    static let fileExtension = "anticall"
    static let exportFileName = "AntiCall-danh-sach." + fileExtension

    /// Declared in Info.plist as conforming to `public.json`.
    static var contentType: UTType {
        UTType(filenameExtension: fileExtension, conformingTo: .json) ?? .json
    }

    /// Types the in-app picker accepts: the list file and older `.json` backups.
    static var readableTypes: [UTType] { [contentType, .json] }

    /// Reads a received file. Files from the picker need security-scoped access;
    /// files iOS copies into the app's Inbox are removed once read.
    static func read(_ url: URL) -> Result<[BlockRule], ListImport.ReadError> {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
            if url.path.contains("/Documents/Inbox/") { try? FileManager.default.removeItem(at: url) }
        }
        if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > ListImport.maximumFileBytes {
            return .failure(.tooLarge)
        }
        guard let data = try? Data(contentsOf: url) else { return .failure(.notAList) }
        return ListImport.decode(data)
    }

    static func message(for error: ListImport.ReadError) -> String {
        switch error {
        case .tooLarge: return "Tệp này quá lớn, không phải danh sách của AntiCall."
        case .notAList: return "Tệp này không phải danh sách chặn của AntiCall."
        case .empty: return "Danh sách trong tệp này trống."
        case .tooManyRows(let count): return "Tệp có \(Vietnamese.count(UInt64(count))) dòng, nhiều hơn mức \(Vietnamese.count(UInt64(ListImport.maximumRows))) dòng nhận được."
        }
    }
}
