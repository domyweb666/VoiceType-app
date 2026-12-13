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

    func test只開人聲處理_改用播放加錄音類別不帶藍牙() {
        let choice = RecordingAudioSession.Choice(
            usesVoiceProcessing: true,
            usesAirPodsHighQuality: false
        )
        let setup = RecordingAudioSession.setup(for: choice)
        XCTAssertEqual(setup.category, .playAndRecord)
        XCTAssertEqual(setup.options, [])
    }

    func test只開AirPods高音質_錄音類別帶藍牙通話與高音質() {
        let choice = RecordingAudioSession.Choice(
            usesVoiceProcessing: false,
            usesAirPodsHighQuality: true
        )
        let setup = RecordingAudioSession.setup(for: choice)
        XCTAssertEqual(setup.category, .record)
        assertAirPodsOptions(setup.options)
    }

    func test兩個都開_播放加錄音類別帶藍牙通話與高音質() {
        let choice = RecordingAudioSession.Choice(
            usesVoiceProcessing: true,
            usesAirPodsHighQuality: true
        )
        let setup = RecordingAudioSession.setup(for: choice)
        XCTAssertEqual(setup.category, .playAndRecord)
        assertAirPodsOptions(setup.options)
    }

    /// iOS 26 以前沒有高音質，開了也不帶藍牙（帶了只會走通話音質）。
    private func assertAirPodsOptions(
        _ options: AVAudioSession.CategoryOptions,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        if #available(iOS 26.0, *) {
            XCTAssertEqual(
                options,
                [.allowBluetoothHFP, .bluetoothHighQualityRecording],
                file: file,
                line: line
            )
        } else {
            XCTAssertEqual(options, [], file: file, line: line)
        }
    }
}
