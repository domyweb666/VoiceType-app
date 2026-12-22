import AVFoundation
@testable import MiSay
import XCTest

/// 片 AP2：開音訊工作階段的類別與選項。只驗算出來的設定，不真的開工作階段。
final class RecordingAudioSessionTests: XCTestCase {
    func test兩個都關_照舊錄音類別不帶任何選項() {
        let setup = RecordingAudioSession.setup(for: RecordingAudioSession.Choice())
        XCTAssertEqual(setup.category, .record)
        XCTAssertEqual(setup.options, [])
        XCTAssertFalse(setup.allowsBluetooth)
    }

    func test只開人聲處理_改用播放加錄音類別帶藍牙通話() {
        let choice = RecordingAudioSession.Choice(
            usesVoiceProcessing: true,
            usesAirPodsHighQuality: false
        )
        let setup = RecordingAudioSession.setup(for: choice)
        XCTAssertEqual(setup.category, .playAndRecord)
        XCTAssertEqual(setup.options, [.allowBluetoothHFP])
    }

    func test只開AirPods高音質_錄音類別帶藍牙通話與高音質() {
        let choice = RecordingAudioSession.Choice(
            usesVoiceProcessing: false,
            usesAirPodsHighQuality: true
        )
        let setup = RecordingAudioSession.setup(for: choice)
        XCTAssertEqual(setup.category, .record)
        XCTAssertEqual(setup.options, [.allowBluetoothHFP, .bluetoothHighQualityRecording])
    }

    func test兩個都開_播放加錄音類別帶藍牙通話與高音質() {
        let choice = RecordingAudioSession.Choice(
            usesVoiceProcessing: true,
            usesAirPodsHighQuality: true
        )
        let setup = RecordingAudioSession.setup(for: choice)
        XCTAssertEqual(setup.category, .playAndRecord)
        XCTAssertEqual(setup.options, [.allowBluetoothHFP, .bluetoothHighQualityRecording])
    }
}
