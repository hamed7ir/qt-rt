import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

// qtrt-quick tour (QTRT_TOUR=1): pages of Qt Quick and Qt Quick Controls that change every 5 s by themselves,
// for the pgo counting runs (and as a broader device test): a form of controls, lists with sections and a grid,
// wrapped and rich text in a Flickable, many animated shapes plus a Canvas, layers and a live ShaderEffect.
Window {
    id: win
    width: 1024
    height: 640
    visible: true
    title: "qtrt-quick tour"
    color: "#202830"

    // the same JS loop as Main.qml (main.cpp calls bench() at the end)
    function work(n) {
        var a = 0
        for (var i = 0; i < n; ++i)
            a = (a + i * 7) % 1000003
        return a
    }
    function bench() {
        var t0 = Date.now()
        var s = 0
        for (var r = 0; r < 40; ++r)
            s += work(50000)
        return Date.now() - t0 + (s < 0 ? 1 : 0)
    }

    property int page: 0
    readonly property var pages: [controlsPage, listsPage, textPage, motionPage, effectsPage]

    StackView {
        id: stack
        anchors.fill: parent
        initialItem: controlsPage
    }
    Timer {
        interval: 5000
        running: true
        repeat: true
        onTriggered: {
            win.page = (win.page + 1) % win.pages.length
            stack.replace(win.pages[win.page])
        }
    }

    Component {
        id: controlsPage
        Item {
            id: cp
            property int tick: 0
            Timer { interval: 150; running: true; repeat: true; onTriggered: cp.tick++ }
            Timer { interval: 1300; running: true; repeat: true; onTriggered: combo.popup.visible = !combo.popup.visible }
            ColumnLayout {
                x: 40
                y: 24
                spacing: 10
                RowLayout {
                    spacing: 12
                    Button { text: "Button " + (cp.tick % 10) }
                    CheckBox { text: "CheckBox"; checked: cp.tick % 8 < 4 }
                    RadioButton { text: "one"; checked: cp.tick % 6 < 3 }
                    RadioButton { text: "two"; checked: cp.tick % 6 >= 3 }
                    Switch { text: "Switch"; checked: cp.tick % 10 < 5 }
                }
                RowLayout {
                    spacing: 12
                    ComboBox { id: combo; model: 20; currentIndex: cp.tick % 20; implicitWidth: 140 }
                    SpinBox { value: cp.tick % 100 }
                    Dial { value: (cp.tick % 50) / 50; implicitWidth: 80; implicitHeight: 80 }
                    Tumbler { model: 10; currentIndex: cp.tick % 10; implicitHeight: 100 }
                }
                Slider { from: 0; to: 1; value: (cp.tick % 40) / 40; Layout.preferredWidth: 420 }
                RangeSlider {
                    from: 0; to: 1
                    first.value: (cp.tick % 20) / 40
                    second.value: 0.5 + (cp.tick % 20) / 40
                    Layout.preferredWidth: 420
                }
                ProgressBar { from: 0; to: 100; value: cp.tick % 100; Layout.preferredWidth: 420 }
                TextField { text: "typing " + "abcdefghijklmnop".substring(0, cp.tick % 17); Layout.preferredWidth: 420 }
                TextArea {
                    text: "line one\nline two, tick " + cp.tick + "\nline three"
                    Layout.preferredWidth: 420
                    Layout.preferredHeight: 80
                }
            }
        }
    }

    Component {
        id: listsPage
        Item {
            ListModel { id: lm }
            Component.onCompleted: {
                for (var i = 0; i < 200; ++i)
                    lm.append({ name: "item " + i, group: "group " + Math.floor(i / 10) })
            }
            ListView {
                id: lv
                x: 20; y: 20; width: 460; height: parent.height - 40
                clip: true
                model: lm
                section.property: "group"
                section.delegate: Rectangle {
                    required property string section
                    width: ListView.view.width; height: 28
                    color: "#455a64"
                    Text { x: 8; anchors.verticalCenter: parent.verticalCenter; text: parent.section; color: "white" }
                }
                delegate: ItemDelegate {
                    required property string name
                    width: ListView.view.width
                    text: name
                }
                Timer {
                    interval: 16; running: true; repeat: true
                    onTriggered: lv.contentY = (lv.contentY + 6) % Math.max(1, lv.contentHeight - lv.height)
                }
            }
            GridView {
                id: gv
                x: 500; y: 20; width: 500; height: parent.height - 40
                clip: true
                cellWidth: 100; cellHeight: 80
                model: 120
                delegate: Rectangle {
                    required property int index
                    width: 92; height: 72; radius: 6
                    color: Qt.hsla((index * 0.07) % 1, 0.6, 0.5, 1)
                    Text { anchors.centerIn: parent; text: parent.index; color: "white"; font.pixelSize: 20 }
                }
                Timer {
                    interval: 16; running: true; repeat: true
                    onTriggered: gv.contentY = (gv.contentY + 4) % Math.max(1, gv.contentHeight - gv.height)
                }
            }
        }
    }

    Component {
        id: textPage
        Item {
            Flickable {
                id: fl
                anchors.fill: parent
                anchors.margins: 30
                contentHeight: col.height
                clip: true
                Column {
                    id: col
                    width: fl.width
                    spacing: 16
                    Repeater {
                        model: 12
                        Text {
                            required property int index
                            width: col.width
                            wrapMode: Text.WordWrap
                            color: "#eceff1"
                            font.pixelSize: 14 + (index % 4) * 4
                            text: "Paragraph " + index + ". " + "The quick brown fox jumps over the lazy dog. ".repeat(6)
                        }
                    }
                    Text {
                        textFormat: Text.RichText
                        color: "white"
                        font.pixelSize: 22
                        text: "<b>rich</b> <i>text</i> with <u>styles</u>, <span style='color:#80cbc4'>colour</span> and <s>more</s>"
                    }
                }
                Timer {
                    interval: 16; running: true; repeat: true
                    onTriggered: fl.contentY = (fl.contentY + 3) % Math.max(1, fl.contentHeight - fl.height)
                }
            }
        }
    }

    Component {
        id: motionPage
        Item {
            id: mp
            property bool flip: false
            Timer { interval: 900; running: true; repeat: true; onTriggered: mp.flip = !mp.flip }
            Repeater {
                model: 40
                Rectangle {
                    required property int index
                    width: 36; height: 36
                    radius: index % 2 ? 18 : 6
                    antialiasing: true
                    color: Qt.hsla((index * 0.025) % 1, 0.7, 0.55, 1)
                    x: mp.flip ? 40 + (index % 10) * 90 : 900 - (index % 10) * 90
                    y: 60 + Math.floor(index / 10) * 110 + (mp.flip ? 0 : 40)
                    rotation: mp.flip ? 0 : 180
                    opacity: mp.flip ? 1 : 0.5
                    scale: mp.flip ? 1 : 1.4
                    Behavior on x { NumberAnimation { duration: 800; easing.type: Easing.InOutCubic } }
                    Behavior on y { NumberAnimation { duration: 800; easing.type: Easing.OutBounce } }
                    Behavior on rotation { RotationAnimation { duration: 800 } }
                    Behavior on opacity { NumberAnimation { duration: 800 } }
                    Behavior on scale { NumberAnimation { duration: 800 } }
                }
            }
            // drawn with QPainter (the Canvas item paints on the cpu), new every frame
            Canvas {
                id: cv
                x: 40; y: 520; width: 400; height: 100
                property real phase: 0
                NumberAnimation on phase { from: 0; to: 6.2832; duration: 2000; loops: Animation.Infinite }
                onPhaseChanged: requestPaint()
                onPaint: {
                    var c = getContext("2d")
                    c.reset()
                    c.strokeStyle = "#80cbc4"
                    c.lineWidth = 2
                    c.beginPath()
                    for (var i = 0; i <= 400; i += 4)
                        c.lineTo(i, 50 + 40 * Math.sin(i / 30 + phase))
                    c.stroke()
                }
            }
        }
    }

    Component {
        id: effectsPage
        Item {
            Column {
                id: content
                x: 40; y: 40
                spacing: 10
                layer.enabled: true
                layer.smooth: true
                Repeater {
                    model: 6
                    Rectangle {
                        required property int index
                        width: 400; height: 40; radius: 8
                        color: Qt.hsla(index / 6, 0.6, 0.5, 1)
                        Text { anchors.centerIn: parent; text: "layer row " + parent.index; color: "white"; font.pixelSize: 18 }
                    }
                }
            }
            ShaderEffect {
                x: 500; y: 40; width: 400; height: 290
                property variant source: ShaderEffectSource { sourceItem: content; live: true }
                property real time: 0
                NumberAnimation on time { from: 0; to: 6.2832; duration: 2000; loops: Animation.Infinite }
                fragmentShader: "qrc:/shaders/wobble.frag.qsb"
            }
            Rectangle {
                x: 40; y: 360; width: 860; height: 200; radius: 12
                color: "#37474f"
                opacity: 0.8
                layer.enabled: true
                Text { anchors.centerIn: parent; text: "an opacity layer with text"; color: "white"; font.pixelSize: 28 }
            }
        }
    }
}
