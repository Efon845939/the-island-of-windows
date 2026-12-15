import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Controls as QQC2

Window {
    id: settingsWin
    title: "Efon Dynamic Island · Windows Ayarları"
    width: 860
    height: 640
    minimumWidth: 680
    minimumHeight: 500
    color: "#1b1b20"
    visible: false

    property int pageIndex: 0
    readonly property var pages: [
        { label: "Genel & Kısayol", src: "configGeneral.qml" },
        { label: "Görünüm & Boyut", src: "configLayout.qml" },
        { label: "Davranış", src: "configBehavior.qml" },
        { label: "Modüller", src: "configContent.qml" },
        { label: "Bildirim & Etkinlik", src: "configActivity.qml" },
        { label: "Yapay Zeka Asistanı", src: "configAssistant.qml" }
    ]

    function openSettings(tabIdx) {
        if (typeof tabIdx === "number" && tabIdx >= 0 && tabIdx < pages.length) {
            pageIndex = tabIdx;
        }
        visible = true;
        raise();
        requestActivate();
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        Rectangle {
            Layout.preferredWidth: 210
            Layout.fillHeight: true
            color: "#141418"

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 6

                Text {
                    text: "Dynamic Island"
                    color: "#f5f5f7"
                    font.pixelSize: 16
                    font.bold: true
                }
                Text {
                    text: "Windows Sürümü"
                    color: "#8e8e98"
                    font.pixelSize: 12
                    Layout.bottomMargin: 8
                }

                Repeater {
                    model: settingsWin.pages
                    delegate: QQC2.Button {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        Layout.preferredHeight: 36
                        text: modelData.label
                        checkable: true
                        checked: settingsWin.pageIndex === index
                        onClicked: settingsWin.pageIndex = index
                        background: Rectangle {
                            radius: 8
                            color: parent.checked ? "#2d2d35" : (parent.hovered ? "#222229" : "transparent")
                            border.width: parent.checked ? 1 : 0
                            border.color: "#44ffffff"
                        }
                        contentItem: Text {
                            text: parent.text
                            color: parent.checked ? "#ffffff" : "#b8b8c2"
                            font.pixelSize: 13
                            font.weight: parent.checked ? Font.DemiBold : Font.Normal
                            verticalAlignment: Text.AlignVCenter
                            leftPadding: 8
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                QQC2.Button {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    text: "Varsayılanlara Sıfırla"
                    onClicked: {
                        if (typeof winConfigStore !== "undefined" && winConfigStore) {
                            winConfigStore.resetDefaults();
                            const cur = settingsWin.pageIndex;
                            pageLoader.source = "";
                            pageLoader.source = Qt.resolvedUrl(settingsWin.pages[cur].src);
                        }
                    }
                    background: Rectangle {
                        radius: 8
                        color: parent.hovered ? "#352626" : "#262020"
                        border.width: 1
                        border.color: "#33ff6961"
                    }
                    contentItem: Text {
                        text: parent.text
                        color: "#ff8c86"
                        font.pixelSize: 12
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }

        Rectangle { Layout.preferredWidth: 1; Layout.fillHeight: true; color: "#25252c" }

        Loader {
            id: pageLoader
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 14
            source: Qt.resolvedUrl(settingsWin.pages[settingsWin.pageIndex].src)
        }
    }
}
