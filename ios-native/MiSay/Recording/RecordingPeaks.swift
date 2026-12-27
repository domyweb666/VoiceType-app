import Foundation

/// 一段錄好的 WAV 畫成幾根柱子：平均取幾個點，每個點看一小段最大聲多大。
/// 不讀整個檔，一小時的錄音也一樣快。讀不到回空的，畫面就不畫。
enum RecordingPeaks {
    /// 每根柱子看 0.1 秒。
    private static let windowByteCount = WAVFileWriter.sampleRate / 10 * 2

    /// 0 到 1，最大聲的那根是 1。
    static func load(from url: URL, count: Int) -> [Double] {
        guard count >= 1, let handle = try? FileHandle(forReadingFrom: url) else {
            return []
        }
        defer { try? handle.close() }
        let headerSize = UInt64(WAVFileWriter.headerByteCount)
        guard let fileSize = try? handle.seekToEnd(), fileSize > headerSize else {
            return []
        }
        let step = (fileSize - headerSize) / UInt64(count)
        var levels: [Double] = []
        for index in 0 ..< count {
            // 一個樣本兩個 byte，要從偶數的位置讀起。
            let offset = headerSize + step * UInt64(index) / 2 * 2
            guard (try? handle.seek(toOffset: offset)) != nil,
                  let data = try? handle.read(upToCount: windowByteCount)
            else {
                return []
            }
            levels.append(loudest(in: data))
        }
        let highest = levels.max() ?? 0
        return highest > 0 ? levels.map { $0 / highest } : levels
    }

    private static func loudest(in data: Data) -> Double {
        data.withUnsafeBytes { raw -> Double in
            var highest = 0
            for offset in stride(from: 0, to: raw.count - 1, by: 2) {
                let sample = raw.loadUnaligned(fromByteOffset: offset, as: Int16.self)
                highest = max(highest, abs(Int(Int16(littleEndian: sample))))
            }
            return Double(highest)
        }
    }
}
