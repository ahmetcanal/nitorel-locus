import QtQuick
import QtQuick.Controls

Column {
    id: panel
    signal backRequested()
    spacing: 16

    function focusEditor() {
        editor.forceActiveFocus()
    }

    Row {
        spacing: 14

        Image {
            width: 48
            height: 48
            source: "assets/dump.svg"
            fillMode: Image.PreserveAspectFit
        }

        Column {
            spacing: 4

            Text {
                text: "Nitorel Dump"
                color: "#F3EFE6"
                font.family: "Fraunces"
                font.pixelSize: 28
            }

            Text {
                text: "Capture thoughts."
                color: "#B4B9C4"
                font.pixelSize: 13
            }
        }
    }

    Text {
        text: "Aklında ne var?"
        color: "#F3EFE6"
        font.pixelSize: 20
    }

    ScrollView {
        width: parent.width
        height: 200
        clip: true

        TextArea {
            id: editor
            color: "#F3EFE6"
            placeholderText: "Aklındakini yaz..."
            placeholderTextColor: "#B4B9C4"
            font.pixelSize: 16
            wrapMode: TextEdit.Wrap
            padding: 16

            background: Rectangle {
                color: "#171D29"
                radius: 12
                border.width: 1
                border.color: "#F2C48D"
            }

            onTextChanged: {
                if (length > 2000)
                    remove(2000, length)
            }

            Keys.onEscapePressed: panel.backRequested()
        }
    }

    Text {
        text: editor.length + " / 2000"
        color: "#B4B9C4"
        font.pixelSize: 12
    }

    Text {
        width: parent.width
        wrapMode: Text.WordWrap
        text: "Kayıt bağlantısı henüz etkin değil."
        color: "#F2C48D"
        font.pixelSize: 12
    }

    Row {
        spacing: 12

        Button {
            text: "Geri dön"
            onClicked: panel.backRequested()
        }

        Button {
            text: "Kaydet"
            enabled: false
        }
    }
}
