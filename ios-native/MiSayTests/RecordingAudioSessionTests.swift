import AVFoundation
@testable import MiSay
import XCTest

/// 片 AP2：開音訊工作階段的選項。只驗算出來的設定，不真的開工作階段。
final class RecordingAudioSessionTests: XCTestCase {
    func test沒開AirPods_不帶藍牙() {
        XCTAssertEqual(RecordingAudioSession.options(usesAirPods: false), [])
    }

    func test開了AirPods高音質_帶藍牙通話與高音質() {
        XCTAssertEqual(
            RecordingAudioSession.options(usesAirPods: true),
            [.allowBluetoothHFP, .bluetoothHighQualityRecording]
        )
    }

    func test重播停了_已經換成錄音的工作階段不准關() {
        XCTAssertTrue(RecordingAudioSession.canDeactivateAfterPlayback(.playback))
        XCTAssertFalse(RecordingAudioSession.canDeactivateAfterPlayback(.record))
    }
}
