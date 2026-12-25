import Accessibility
import Foundation

/// 畫面上的字自己變了、焦點沒有動的時候，請讀屏主動唸。
enum PlusSpeech {
    /// 優先級設高：剛按下去時讀屏正在唸那顆鈕，一般優先級會被蓋掉。
    static func announce(_ text: String) {
        var announcement = AttributedString(text)
        announcement.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(announcement).post()
    }
}
