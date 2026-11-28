// qtrt-quick: Qt RT gl sdk smoke test. Qt Quick on ANGLE (OpenGL ES 2) or the software renderer: a spinning
// box, a list that scrolls by itself, Basic controls, scaled text and a ShaderEffect on a layer.
// After QTRT_SECONDS (default 10) it writes one result line (backend, GL renderer / version, frames, fps) and a
// frame read back from the GPU (grabWindow: works with the RDP session disconnected), then quits.
//   qtrt-quick.exe [--log <base>]   -> <base>.events.txt, <base>.result.txt, <base>.png (default: next to the exe)
#include <QtCore/QElapsedTimer>
#include <QtCore/QFile>
#include <QtCore/QTimer>
#include <QtGui/QGuiApplication>
#include <QtGui/QOpenGLContext>
#include <QtGui/QOpenGLFunctions>
#include <QtQml/QQmlApplicationEngine>
#include <QtQuick/QQuickWindow>
#include <QtQuick/QSGRendererInterface>

#include <atomic>
#include <mutex>

#include "../common/qtrt-crashlog.h"
#include "../common/qtrt-eventspath.h"

static QString basePath()
{
    const QStringList args = QCoreApplication::arguments();
    const qsizetype i = args.indexOf(QStringLiteral("--log"));
    if (i >= 0 && i + 1 < args.size())
        return args.at(i + 1);
    return QCoreApplication::applicationDirPath() + QStringLiteral("/qtrt-quick");
}

static QString apiName(QSGRendererInterface::GraphicsApi api)
{
    switch (api) {
    case QSGRendererInterface::Software: return QStringLiteral("software");
    case QSGRendererInterface::OpenGL: return QStringLiteral("opengl");
    case QSGRendererInterface::Direct3D11: return QStringLiteral("d3d11");
    case QSGRendererInterface::Direct3D12: return QStringLiteral("d3d12");
    case QSGRendererInterface::Vulkan: return QStringLiteral("vulkan");
    case QSGRendererInterface::Null: return QStringLiteral("null");
    default: return QStringLiteral("other(%1)").arg(int(api));
    }
}

int main(int argc, char *argv[])
{
    qtrtcrashlog::install(qtrtcrashlog::eventsPath(L"qtrt-quick-events.txt").c_str());
    QGuiApplication app(argc, argv);

    QQmlApplicationEngine engine;
    engine.loadFromModule("QtRtQuick", "Main");
    if (engine.rootObjects().isEmpty()) {
        qWarning("qtrt-quick: QML did not load");
        qtrtcrashlog::finish(1);
        return 1;
    }
    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst());
    if (!window) {
        qWarning("qtrt-quick: the root object is not a window");
        qtrtcrashlog::finish(1);
        return 1;
    }

    // frames are counted on the render thread (threaded render loop) or the gui thread (basic loop)
    std::atomic<int> frames{0};
    QElapsedTimer sinceFirst;
    std::mutex glMutex;
    QString glRenderer, glVersion;
    QObject::connect(window, &QQuickWindow::sceneGraphInitialized, window, [&] {
        if (QOpenGLContext *ctx = QOpenGLContext::currentContext()) {
            QOpenGLFunctions *f = ctx->functions();
            std::lock_guard<std::mutex> lock(glMutex);
            glRenderer = QString::fromLatin1(reinterpret_cast<const char *>(f->glGetString(GL_RENDERER)));
            glVersion = QString::fromLatin1(reinterpret_cast<const char *>(f->glGetString(GL_VERSION)));
            // for the events file: what the gl implementation offers (angle on d3d9 / d3d11 differ a lot)
            qInfo("GL_EXTENSIONS %s", reinterpret_cast<const char *>(f->glGetString(GL_EXTENSIONS)));
        }
    }, Qt::DirectConnection);
    QObject::connect(window, &QQuickWindow::frameSwapped, window, [&] {
        if (frames.fetch_add(1) == 0)
            sinceFirst.start();
    }, Qt::DirectConnection);

    const int seconds = qEnvironmentVariableIsSet("QTRT_SECONDS") ? qEnvironmentVariableIntValue("QTRT_SECONDS") : 10;
    QTimer::singleShot(seconds * 1000, &app, [&] {
        const int n = frames.load();
        const double secs = sinceFirst.isValid() ? sinceFirst.elapsed() / 1000.0 : 0.0;
        // the JS benchmark after the fps count (it blocks the gui thread while it runs)
        QVariant jsMs(-1);
        QMetaObject::invokeMethod(window, "bench", Q_RETURN_ARG(QVariant, jsMs));
        const QImage shot = window->grabWindow();
        const QString base = basePath();
        const bool saved = !shot.isNull() && shot.save(base + QStringLiteral(".png"));
        QString renderer, version;
        {
            std::lock_guard<std::mutex> lock(glMutex);
            renderer = glRenderer;
            version = glVersion;
        }
        const QString line = QStringLiteral("qtrt-quick backend=%1 gl_renderer=\"%2\" gl_version=\"%3\" frames=%4 "
                                            "seconds=%5 fps=%6 shot=%7 size=%8x%9 js=%10 js_ms=%11\n")
                .arg(apiName(window->rendererInterface()->graphicsApi()), renderer, version)
                .arg(n).arg(secs, 0, 'f', 1).arg(secs > 0 ? n / secs : 0.0, 0, 'f', 1)
                .arg(saved ? QStringLiteral("ok") : QStringLiteral("FAIL"))
                .arg(shot.width()).arg(shot.height())
                .arg(qEnvironmentVariableIsSet("QV4_FORCE_INTERPRETER") ? QStringLiteral("interpreter")
                                                                         : QStringLiteral("jit"))
                .arg(jsMs.toInt());
        QFile out(base + QStringLiteral(".result.txt"));
        if (out.open(QIODevice::WriteOnly | QIODevice::Truncate))
            out.write(line.toUtf8());
        qInfo("%s", qPrintable(line.trimmed()));
        app.quit();
    });

    const int rc = app.exec();
    qtrtcrashlog::finish(rc);
    return rc;
}
