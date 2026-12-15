import QtCore
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
SettingsPage {
    id: assistantPage
    pageTitle: "Assistant"
    pageDescription: "Local AI server and folders the assistant may read or edit. Without granted folders, the assistant cannot access local files."
    // Same ids and order as AssistantBackend.serverList.
    readonly property var serverIds: ["ollama", "llamacpp", "lmstudio", "jan", "openclaw"]
    readonly property var serverNames: ["Ollama", "llama.cpp", "LM Studio", "Jan", "OpenClaw"]
    readonly property var folders: cfg_assistantFolders.split("\n").map(line => line.trim()).filter(line => line)
    function setFolders(list) { cfg_assistantFolders = list.join("\n"); }
    function addFolder(url) {
        const path = decodeURIComponent(String(url).replace(/^file:\/\//, ""));
        if (path && folders.indexOf(path) < 0) setFolders(folders.concat([path]));
    }
    FolderDialog {
        id: picker
        title: "Choose folder for assistant"
        onAccepted: assistantPage.addFolder(selectedFolder)
    }
    headerSection: Component {
      ColumnLayout {
        spacing: 10
        QQC2.Frame {
            Layout.fillWidth: true
            padding: 12
            background: Rectangle { radius: 10; color: "#29292e" }
            contentItem: ColumnLayout {
                spacing: 8
                RowLayout {
                    Layout.fillWidth: true
                    QQC2.Label { Layout.fillWidth: true; text: "Local server"; font.bold: true }
                    QQC2.ComboBox {
                        objectName: "serverChoice"
                        model: assistantPage.serverNames
                        currentIndex: Math.max(0, assistantPage.serverIds.indexOf(assistantPage.cfg_assistantServer))
                        onActivated: assistantPage.cfg_assistantServer = assistantPage.serverIds[currentIndex]
                        Accessible.name: "Local AI server"
                    }
                }
                QQC2.Label {
                    Layout.fillWidth: true; wrapMode: Text.WordWrap; opacity: 0.65; font.pixelSize: 12
                    text: "Dynamic Island does not install these servers; it detects one already running locally on 127.0.0.1 fixed ports: Ollama 11434, llama.cpp 8080, LM Studio 1234, Jan 1337, OpenClaw 18789."
                }
                RowLayout {
                    Layout.fillWidth: true
                    QQC2.Label { text: "Jan API key" }
                    QQC2.TextField {
                        objectName: "janKeyField"
                        Layout.fillWidth: true
                        echoMode: TextInput.Password
                        placeholderText: "Jan › Settings › Local API Server"
                        text: assistantPage.cfg_assistantJanKey
                        onTextEdited: assistantPage.cfg_assistantJanKey = text
                        Accessible.name: "Jan API key"
                    }
                }
                QQC2.Label {
                    Layout.fillWidth: true; wrapMode: Text.WordWrap; opacity: 0.65; font.pixelSize: 12
                    text: "Key is stored locally in widget settings and sent only to Jan (127.0.0.1:1337); never exposed to the model or logs."
                }
                RowLayout {
                    Layout.fillWidth: true
                    QQC2.Label { text: "OpenClaw token" }
                    QQC2.TextField {
                        objectName: "openclawTokenField"
                        Layout.fillWidth: true
                        echoMode: TextInput.Password
                        placeholderText: "OpenClaw gateway.auth.token (127.0.0.1:18789)"
                        text: assistantPage.cfg_assistantOpenClawToken
                        onTextEdited: assistantPage.cfg_assistantOpenClawToken = text
                        Accessible.name: "OpenClaw gateway token"
                    }
                }
                QQC2.CheckBox {
                    objectName: "autonomousModeCheck"
                    text: "Autonomous mode (edit files and run shell commands without asking)"
                    checked: assistantPage.cfg_assistantAutonomous
                    onToggled: assistantPage.cfg_assistantAutonomous = checked
                }
            }
        }
        QQC2.Frame {
            Layout.fillWidth: true
            padding: 12
            background: Rectangle { radius: 10; color: "#29292e" }
            contentItem: ColumnLayout {
                spacing: 8
                RowLayout {
                    Layout.fillWidth: true
                    QQC2.Label { Layout.fillWidth: true; text: assistantPage.folders.length ? "Allowed folders" : "No allowed folders"; font.bold: true }
                    QQC2.Button {
                        text: "Add Desktop / Documents"
                        onClicked: {
                            const rawLocs = [
                                StandardPaths.writableLocation(StandardPaths.DesktopLocation),
                                StandardPaths.writableLocation(StandardPaths.DocumentsLocation),
                                StandardPaths.writableLocation(StandardPaths.DownloadLocation)
                            ];
                            const merged = assistantPage.folders.slice();
                            for (const raw of rawLocs) {
                                const clean = decodeURIComponent(String(raw || "").replace(/^file:\/\//, ""));
                                if (clean && merged.indexOf(clean) < 0) merged.push(clean);
                            }
                            assistantPage.setFolders(merged);
                        }
                    }
                    QQC2.Button { text: "Add folder"; icon.name: "folder-open"; onClicked: picker.open() }
                }
                Repeater {
                    model: assistantPage.folders
                    delegate: RowLayout {
                        id: folderRow
                        required property string modelData
                        Layout.fillWidth: true
                        QQC2.Label { Layout.fillWidth: true; text: folderRow.modelData; elide: Text.ElideMiddle }
                        QQC2.ToolButton {
                            icon.name: "edit-delete"; display: QQC2.AbstractButton.IconOnly; flat: true
                            Accessible.name: "Remove " + folderRow.modelData
                            onClicked: assistantPage.setFolders(assistantPage.folders.filter(item => item !== folderRow.modelData))
                        }
                    }
                }
            }
        }
      }
    }
    extraSection: Component {
        QQC2.Frame {
            padding: 12
            background: Rectangle { radius: 10; color: "#29292e" }
            contentItem: QQC2.Label {
                wrapMode: Text.WordWrap
                text: "The assistant can read text files in these folders. When Autonomous mode is off, file edits require your confirmation card; when enabled, changes apply directly with backups and PowerShell commands can run automatically.\n\nHidden files and filenames containing secrets, keys, or tokens stay blocked outside your home directories.\n\nChat history stays local on this machine (up to 50 text-only chats)."
            }
        }
    }
}
