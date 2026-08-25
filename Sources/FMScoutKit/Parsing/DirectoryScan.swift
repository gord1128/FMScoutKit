import Foundation

/// 폴더 하나를 **항목마다 `stat` 하지 않고** 한 번에 읽는다.
///
/// `FileManager.contentsOfDirectory(at:includingPropertiesForKeys:)` 로 읽은 뒤
/// URL 마다 `resourceValues(forKeys: [.isDirectoryKey])` 를 물으면, 프리페치를 걸어 놔도
/// **항목마다 파일 시스템에 다시 묻는다.** 내장 디스크에서는 티가 안 나지만 엠블럼 팩이
/// 외장으로 옮겨 간 뒤 이것이 드러났다 — `00 logos/Clubs/Normal` 한 폴더가 78,522장인데,
/// 폴더를 읽는 것 자체는 1초인 반면 규칙 하나를 배우는 데 **24초**가 걸렸다.
///
/// `readdir` 은 항목마다 `d_type` 을 함께 준다. 파일인지 폴더인지가 이미 손에 있으므로
/// 되물을 일이 없다. 이 기계의 외장은 APFS 라 `d_type` 이 늘 채워져 오지만, 안 채워 주는
/// 파일 시스템도 있으므로 그때만 그 항목 하나를 `stat` 한다.
enum DirectoryScan {
    struct Listing {
        /// 파일 이름만. 하위 폴더 이름은 안 들어 있다.
        let files: [String]
        let subdirectories: [URL]
    }

    /// 못 읽으면 빈 것으로 돌려준다 — 팩이 외장에 있으면 안 붙어 있을 수 있고,
    /// 그때는 팩이 없는 것으로 다루면 된다.
    static func read(_ dir: URL) -> Listing {
        guard let handle = opendir(dir.path) else { return Listing(files: [], subdirectories: []) }
        defer { closedir(handle) }

        var files = [String]()
        var subdirectories = [URL]()

        while let entry = readdir(handle) {
            var record = entry.pointee
            let name = withUnsafeBytes(of: &record.d_name) { raw -> String in
                let bytes = raw.bindMemory(to: UInt8.self)
                return String(decoding: bytes[0..<Int(record.d_namlen)], as: UTF8.self)
            }
            // 숨김 파일과 `.` · `..` 을 함께 거른다.
            guard !name.hasPrefix(".") else { continue }

            let child = dir.appendingPathComponent(name)
            switch Int32(record.d_type) {
            case Int32(DT_DIR):
                subdirectories.append(child)
            case Int32(DT_UNKNOWN):
                // 이 파일 시스템은 종류를 안 준다. 이 항목만 되묻는다.
                var st = stat()
                if lstat(child.path, &st) == 0, (st.st_mode & S_IFMT) == S_IFDIR {
                    subdirectories.append(child)
                } else {
                    files.append(name)
                }
            default:
                files.append(name)
            }
        }
        return Listing(files: files, subdirectories: subdirectories)
    }
}
