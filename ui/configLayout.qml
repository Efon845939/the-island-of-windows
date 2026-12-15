import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Dialogs as Dialogs
import "ShortcutOrder.js" as Shortcuts
import "I18n.js" as I18n
SettingsPage {
    id: layoutPage
    pageTitle: I18n.t(layoutPage, "nav.settings")
    pageDescription: "Island size, appearance, language, and screen placement. Changes preview live."
    previewEnabled: true
    // Shortcut row: cfg_shortcutOrder plus the existing per-module visibility keys (declared in SettingsPage).
    // Uygulamalar, Bildirimler and Pano are no longer in the row (see ShortcutOrder.js).
    readonly property var shortcutIds: Shortcuts.normalize(cfg_shortcutOrder)
    function moveShortcut(index, delta) {
        const ids = Shortcuts.normalize(cfg_shortcutOrder);
        const target = index + delta;
        if (target < 0 || target >= ids.length) return;
        const moved = ids[index]; ids[index] = ids[target]; ids[target] = moved;
        cfg_shortcutOrder = Shortcuts.serialize(ids);
    }
    extraSection: Component {
      ColumnLayout {
        spacing: 12
        QQC2.Frame {
            Layout.fillWidth: true
            padding: 8
            background: Rectangle { radius: 10; color: "#29292e" }
            contentItem: ColumnLayout {
                spacing: 0
                Repeater {
                    model: layoutPage.shortcutIds
                    delegate: RowLayout {
                        id: shortcutRow
                        required property int index
                        required property var modelData
                        readonly property var entry: Shortcuts.catalog[modelData]
                        Layout.fillWidth: true
                        spacing: 4
                        QQC2.CheckBox {
                            Layout.fillWidth: true
                            text: shortcutRow.entry.i18nKey ? I18n.t(layoutPage, shortcutRow.entry.i18nKey) : shortcutRow.entry.title
                            checked: !!layoutPage["cfg_" + shortcutRow.entry.key]
                            onToggled: {
                                layoutPage["cfg_" + shortcutRow.entry.key] = checked;
                                // Restore the binding so the row follows the cfg_ value after a toggle.
                                checked = Qt.binding(() => !!layoutPage["cfg_" + shortcutRow.entry.key]);
                            }
                        }
                        QQC2.ToolButton {
                            icon.name: "go-up"
                            display: QQC2.AbstractButton.IconOnly
                            flat: true
                            enabled: shortcutRow.index > 0
                            Accessible.name: shortcutRow.entry.title + " up"
                            onClicked: layoutPage.moveShortcut(shortcutRow.index, -1)
                        }
                        QQC2.ToolButton {
                            icon.name: "go-down"
                            display: QQC2.AbstractButton.IconOnly
                            flat: true
                            enabled: shortcutRow.index < layoutPage.shortcutIds.length - 1
                            Accessible.name: shortcutRow.entry.title + " down"
                            onClicked: layoutPage.moveShortcut(shortcutRow.index, 1)
                        }
                    }
                }
            }
        }

        // Own background picture (any image file); empty = the built-in eagle photo.
        QQC2.Frame {
            Layout.fillWidth: true
            padding: 12
            background: Rectangle { radius: 10; color: "#29292e" }
            contentItem: ColumnLayout {
                spacing: 8
                QQC2.Label { text: "Background image: custom artwork"; font.bold: true }
                QQC2.Label {
                    Layout.fillWidth: true; wrapMode: Text.Wrap; opacity: 0.75
                    text: layoutPage.cfg_backgroundImage === "" ? "Current: eagle artwork (public domain, Wikimedia Commons)." : "Current: " + layoutPage.cfg_backgroundImage
                }
                RowLayout {
                    spacing: 8
                    QQC2.Button { text: "Choose image…"; onClicked: imagePicker.open() }
                    QQC2.Button { text: "Reset default"; enabled: layoutPage.cfg_backgroundImage !== ""; onClicked: layoutPage.cfg_backgroundImage = "" }
                }
                QQC2.Label { Layout.fillWidth: true; wrapMode: Text.Wrap; opacity: 0.6; text: "A transparent PNG produces the cleanest overlay behind the dark island card." }
            }
        }
        Dialogs.FileDialog {
            id: imagePicker
            title: "Choose background image"
            nameFilters: ["Images (*.png *.jpg *.jpeg *.webp *.svg)"]
            onAccepted: layoutPage.cfg_backgroundImage = String(selectedFile)
        }
      }
    }
    function applyPreset(width, height, idle, media, scale) {
        cfg_sizeMode = 2; cfg_customExpandedWidth = width; cfg_compactHeight = height;
        cfg_idleWidth = idle; cfg_mediaWidth = media; cfg_islandScale = scale;
    }
    headerSection: Component {
        QQC2.Frame {
            padding: 12
            background: Rectangle { radius: 10; color: "#29292e" }
            contentItem: RowLayout {
                spacing: 8
                QQC2.Label { Layout.fillWidth: true; text: "Size presets" }
                QQC2.Button { text: "Small"; onClicked: layoutPage.applyPreset(480, 30, 120, 260, 90) }
                QQC2.Button { text: "Medium"; onClicked: layoutPage.applyPreset(540, 34, 130, 320, 100) }
                QQC2.Button { text: "Large"; onClicked: layoutPage.applyPreset(640, 42, 170, 420, 110) }
            }
        }
    }
    rows: [
        {"type":"section","label":I18n.t(layoutPage,"set.lang")},
        {"type":"choice","key":"uiLanguage","label":I18n.t(layoutPage,"set.lang"),"choices":I18n.languageChoices,"hint":I18n.t(layoutPage,"set.lang_hint")},
        {"type":"section","label":"Size"},
        {"type":"slider","key":"customExpandedWidth","label":"Expanded island width","minimum":480,"maximum":720,"step":10,"unit":" px"},
        {"type":"slider","key":"openHeightExtra","label":"Expanded extra height","minimum":-30,"maximum":200,"step":10,"unit":" px","hint":"Adds vertical room across expanded views. 0 is the standard height."},
        {"type":"slider","key":"islandScale","label":"Expanded island scale","minimum":80,"maximum":120,"unit":" %","hint":"Scales the entire expanded island and its inner controls proportionally."},
        {"type":"slider","key":"compactHeight","label":"Compact pill height","minimum":28,"maximum":56,"unit":" px"},
        {"type":"slider","key":"idleWidth","label":"Idle pill width","minimum":100,"maximum":300,"step":10,"unit":" px","hint":"Minimum pill width while idle; auto-expands if clock/date needs more room."},
        {"type":"bool","key":"compactRest","label":"Shrink idle pill automatically","hint":"Collapses to clock-only after inactivity. Restores on hover, notifications, music, or OSD alerts."},
        {"type":"int","key":"compactRestDelay","label":"Delay before shrinking (sec)","minimum":2,"maximum":120},
        {"type":"slider","key":"mediaWidth","label":"Pill width during media playback","minimum":240,"maximum":600,"step":10,"unit":" px"},
        {"type":"slider","key":"fontScale","label":"Font scale","minimum":100,"maximum":135,"unit":" %"},
        {"type":"section","label":I18n.t(layoutPage,"set.layout.sec_look")},
        {"type":"slider","key":"cornerRadius","label":"Expanded corner radius","minimum":20,"maximum":56,"unit":" px"},
        {"type":"bool","key":"glassEnabled","label":"KWin blurred glass surface","hint":"Blurs the background behind the open island. The closed pill remains crisp solid obsidian."},
        {"type":"slider","key":"glassStrength","label":"Glass blur intensity","minimum":0,"maximum":100,"unit":" %"},
        {"type":"slider","key":"glassCoverage","label":"Bottom glass coverage","minimum":0,"maximum":100,"step":5,"unit":" %","hint":"0% = uniform obsidian glass; higher values fade KWin blur across the lower body."},
        {"type":"bool","key":"outlineEnabled","label":"Subtle hairline border"},
        {"type":"section","label":"Background artwork"},
        {"type":"bool","key":"backgroundImageEnabled","label":"Show watermark image behind expanded island","hint":"Defaults to eagle artwork or pick a custom transparent PNG below."},
        {"type":"slider","key":"backgroundOpacity","label":"Watermark opacity","minimum":0,"maximum":40,"unit":" %","hint":"Lower opacity keeps cards and typography legible."},
        {"type":"slider","key":"backgroundSize","label":"Watermark size","minimum":20,"maximum":100,"step":2,"unit":" %","hint":"Relative to the expanded island width while preserving aspect ratio."},
        {"type":"choice","key":"backgroundPosition","label":"Alignment","choices":I18n.t(layoutPage,"set.layout.pos_choices")},
        {"type":"section","label":I18n.t(layoutPage,"set.layout.pos")},
        {"type":"slider","key":"islandOffsetX","label":"Horizontal offset","minimum":-300,"maximum":300,"step":10,"unit":" px"},
        {"type":"slider","key":"passiveTopInset","label":"Top edge margin","minimum":0,"maximum":80,"unit":" px","hint":"Applied to the open island and notification cards."},
        {"type":"section","label":I18n.t(layoutPage,"set.layout.shortcuts")}
    ]
}
