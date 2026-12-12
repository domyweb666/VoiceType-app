import Foundation

/// 轉錄用哪一個（2026-12-09 米：「兩個並存，先比」；2026-12-10 起預設 Apple 本機）。
/// Apple 本機要 iOS 26、手機支援、而且有臺灣華語的模型才選得到（`AppleTranscriber.isSupported`）。
enum TranscriptionEngine: String {
    case openAI
    case appleOnDevice
}
