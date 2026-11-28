import QtQuick
import QtQuick.Controls.Basic

Window {
    id: win
    width: 1024
    height: 640
    visible: true
    title: "qtrt-quick"
    color: "#202830"

    // plain JS work for the QML JIT vs the interpreter (QV4_FORCE_INTERPRETER=1). main.cpp calls bench()
    // once at the end; work() runs 40 times, so the JIT compiles it after its first few calls. About 0.1 s
    // on this server with the JIT; long enough on the tablets for the difference to show.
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

    // a spinning box with a gradient
    Rectangle {
        x: 40; y: 40; width: 160; height: 160; radius: 24
        gradient: Gradient {
            GradientStop { position: 0; color: "#4fc3f7" }
            GradientStop { position: 1; color: "#7e57c2" }
        }
        RotationAnimation on rotation { from: 0; to: 360; duration: 3000; loops: Animation.Infinite }
    }

    // a list that scrolls by itself
    ListView {
        id: list
        x: 240; y: 20; width: 360; height: win.height - 40
        clip: true
        model: 300
        delegate: Rectangle {
            required property int index
            width: ListView.view.width; height: 44
            color: index % 2 ? "#2b3540" : "#33404d"
            Text {
                anchors.verticalCenter: parent.verticalCenter
                x: 12
                text: "row " + parent.index + "  the quick brown fox"
                color: "white"
                font.pixelSize: 18
            }
        }
        NumberAnimation on contentY { from: 0; to: 300 * 44 - list.height; duration: 8000; loops: Animation.Infinite }
    }

    // Basic controls, text that scales (distance field text)
    Column {
        x: 640; y: 40; spacing: 16
        Button { text: "Button" }
        Slider {
            id: slider
            width: 300; from: 0; to: 1
            NumberAnimation on value { from: 0; to: 1; duration: 2000; loops: Animation.Infinite }
        }
        ProgressBar { width: 300; indeterminate: true }
        Text {
            text: "Distance field text"
            color: "white"
            font.pixelSize: 28
            scale: 1 + 0.3 * slider.value
            transformOrigin: Item.Left
        }
    }

    // a ShaderEffect that reads a layer (an offscreen texture)
    Rectangle {
        id: effectSource
        x: 640; y: 320; width: 320; height: 200
        color: "#ff7043"
        Text { anchors.centerIn: parent; text: "ShaderEffect"; font.pixelSize: 36; color: "white" }
    }
    ShaderEffect {
        x: 640; y: 320; width: 320; height: 200
        property variant source: ShaderEffectSource { sourceItem: effectSource; hideSource: true }
        property real time: 0
        NumberAnimation on time { from: 0; to: 6.2832; duration: 2000; loops: Animation.Infinite }
        fragmentShader: "qrc:/shaders/wobble.frag.qsb"
    }
}
