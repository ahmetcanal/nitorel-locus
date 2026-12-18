import QtQuick

Item {
    id: preview
    required property color accent
    property bool night: false
    property bool split: false
    implicitHeight: 78
    Rectangle {
        anchors.fill: parent
        radius: 9
        color: preview.night ? "#171B25" : "#E3E6EB"
        clip: true
        Row {
            anchors.fill: parent
            Repeater {
                model: preview.split ? 2 : 1
                Item {
                    id: sample
                    required property int index
                    readonly property bool dark: preview.split ? index === 1 : preview.night
                    readonly property color canvas: dark ? "#161922" : "#E5E8EF"
                    readonly property color panel: dark ? "#242936" : "#F8F9FC"
                    readonly property color detail: dark ? "#3A4354" : "#D1D7E0"
                    width: parent.width / (preview.split ? 2 : 1)
                    height: parent.height
                    Rectangle {
                        anchors.fill: parent
                        color: sample.canvas
                    }
                    Rectangle {
                        x: 6
                        y: 6
                        width: Math.max(10, sample.width - 12)
                        height: sample.height - 12
                        radius: 7
                        color: sample.panel
                        Rectangle {
                            x: 6
                            y: 6
                            width: 7
                            height: 7
                            radius: 4
                            color: preview.accent
                        }
                        Rectangle {
                            x: 17
                            y: 7
                            width: Math.max(4, Math.min(32, parent.width - 24))
                            height: 4
                            radius: 2
                            color: sample.detail
                        }
                        Rectangle {
                            x: 6
                            y: 19
                            width: Math.max(10, parent.width * 0.26)
                            height: parent.height - 25
                            radius: 4
                            color: sample.detail
                            Column {
                                anchors.fill: parent
                                anchors.margins: 3
                                spacing: 4
                                Repeater {
                                    model: 3
                                    Rectangle {
                                        required property int index
                                        width: parent.width
                                        height: 4
                                        radius: 2
                                        color: index === 0 ? preview.accent : sample.panel
                                    }
                                }
                            }
                        }
                        Item {
                            x: 10 + Math.max(10, parent.width * 0.26)
                            y: 19
                            width: Math.max(4, parent.width - x - 6)
                            height: parent.height - 25
                            Rectangle {
                                width: parent.width
                                height: 13
                                radius: 4
                                color: preview.accent
                                opacity: 0.85
                            }
                            Row {
                                y: 17
                                width: parent.width
                                height: Math.max(3, parent.height - 17)
                                spacing: 3
                                Repeater {
                                    model: 2
                                    Rectangle {
                                        width: Math.max(2, (parent.width - 3) / 2)
                                        height: parent.height
                                        radius: 4
                                        color: sample.detail
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        border.width: 1
        border.color: preview.night ? "#394255" : "#D1D6DF"
    }
}
