import QtQuick
import QtQuick.Controls
import QtQuick.Shapes

// Opens an app outside Locus: in the Nitorel app or on the web.
Button {
    id: control

    required property LocusTheme theme
    property bool web: false
    property string appName: ""
    // On the scene strip rather than on a card.
    property bool glass: false

    readonly property string hint: web
        ? "Open " + appName + " on the web" : "Open " + appName + " in the Nitorel app"
    readonly property color tint: glass ? theme.heroInk
        : hovered || visualFocus ? theme.foreground : theme.muted

    implicitWidth: text ? 16 + 7 + label.implicitWidth + 24 : 28
    implicitHeight: text ? 36 : 28
    padding: 0
    hoverEnabled: true
    focusPolicy: Qt.TabFocus
    Accessible.name: hint

    contentItem: Item {
        Row {
            anchors.centerIn: parent
            spacing: 7
            Shape {
                width: 16
                height: 16
                anchors.verticalCenter: parent.verticalCenter
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: control.tint
                    strokeWidth: 1.4
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    PathSvg {
                        path: control.web
                            ? "M8 1.7 A6.3 6.3 0 1 1 7.99 1.7 Z M1.7 8 H14.3 M8 1.7 C4.4 5.2 4.4 10.8 8 14.3 C11.6 10.8 11.6 5.2 8 1.7"
                            : "M3.6 2.4 H12.4 A1.8 1.8 0 0 1 14.2 4.2 V11.8 A1.8 1.8 0 0 1 12.4 13.6 H3.6 A1.8 1.8 0 0 1 1.8 11.8 V4.2 A1.8 1.8 0 0 1 3.6 2.4 Z M1.8 5.8 H14.2"
                    }
                }
            }
            Text {
                id: label
                visible: text.length > 0
                anchors.verticalCenter: parent.verticalCenter
                text: control.text
                color: control.tint
                font.pixelSize: 13
                font.weight: Font.Medium
            }
        }
    }
    background: Rectangle {
        radius: control.glass ? control.theme.radiusSmall : 8
        color: control.glass
            ? control.hovered ? control.theme.heroGlassHover : control.theme.heroGlass
            : control.hovered ? control.theme.selection
            : Qt.alpha(control.theme.selection, 0)
        border.width: control.visualFocus ? 2 : control.glass ? 1 : 0
        border.color: control.visualFocus ? control.theme.accent : control.theme.heroLine
        Behavior on color { ColorAnimation { duration: 110 } }
    }
}
