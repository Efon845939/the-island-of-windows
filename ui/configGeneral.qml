import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2

SettingsPage {
    id: generalPage
    pageTitle: "General · Windows"
    pageDescription: "Motion, glass appearance, and Windows shortcuts"
    previewEnabled: true

    headerSection: Component {
        QQC2.Frame {
            padding: 12
            background: Rectangle { radius: 10; color: "#29292e" }
            contentItem: ColumnLayout {
                spacing: 6
                QQC2.Label {
                    text: "Windows Sistem Kısayolları"
                    font.bold: true
                    font.pixelSize: 13
                }
                QQC2.Label {
                    opacity: 0.78
                    wrapMode: Text.WordWrap
                    font.pixelSize: 12
                    text: "• Adayı Aç / Başlatıcı: " + String(generalPage.cfg_winOpenHotkey || "Ctrl+Alt+Space")
                        + "\n• Emoji & GIF Menüsü: " + String(generalPage.cfg_winEmojiHotkey || "Ctrl+Alt+.")
                        + "\n• Sekme Geçişi: Ada açıkken Ctrl+Tab / Ctrl+Shift+Tab"
                        + "\n• Windows Precision Touchpad 3-parmak hareketleri ve Win+* tuşları korunur."
                }
            }
        }
    }

    rows: [
        { "type": "section", "label": "Görünüm ve Hareket" },
        { "type": "bool", "key": "animationsEnabled", "label": "Yay animasyonlarını etkinleştir" },
        { "type": "bool", "key": "glassEnabled", "label": "Sıvı cam bulanıklığı (Windows Acrylic)" },
        { "type": "bool", "key": "autoStart", "label": "Windows açılışında otomatik başlat" }
    ]
}
