# qtrt-vlcqt: the Qt 6 setup of VLC 3.0.24's interface, built with qmake like VLC's configure does.
# from VLC's modules/gui/qt/qt6.pro: QT = core gui svg widgets, QTPLUGIN = qsvgicon qsvg qjpeg qico, and on
# Windows qwindows + qmodernwindowsstyle (qwindowsvistastyle before Qt 6.7); plus gui-private (VLC's
# private-gui.pro check). a console check app: one line per check, see main.cpp.
TEMPLATE = app
QT = core gui svg widgets gui-private
QTPLUGIN = qsvgicon qsvg qjpeg qico
win32 {
    QTPLUGIN += qwindows
    versionAtLeast(QT_VERSION, 6.7.0) {
        QTPLUGIN += qmodernwindowsstyle
    } else {
        QTPLUGIN += qwindowsvistastyle
    }
}
CONFIG -= debug_and_release
CONFIG += no_include_pwd console
SOURCES = main.cpp
RESOURCES = qtrt-vlcqt.qrc
