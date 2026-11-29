// qtrt-quick: Qt RT gl sdk smoke test. Qt Quick on ANGLE (OpenGL ES 2) or the software renderer: a spinning
// box, a list that scrolls by itself, Basic controls, scaled text and a ShaderEffect on a layer.
// After QTRT_SECONDS (default 10) it writes one result line and a frame read back from the GPU (grabWindow:
// works with the RDP session disconnected), then quits. The result line:
//   backend, gl_renderer / gl_version, first_frame_ms (process start -> first frame on screen),
//   fps and cpu_pct over the time after a 2 s warm-up (cpu_pct: process cpu time in % of one core; at the same
//   capped fps it shows which renderer works less), shot_colours (distinct colours on a 32x32 grid of the frame:
//   1 = blank), js_mode / js_ms (a plain JS loop after the measurement: the QML JIT unless QV4_FORCE_INTERPRETER),
//   cache (on; legacy = QSG_RHI_DISABLE_DISK_CACHE, only Qt's per-program disk cache; off =
//   QT_DISABLE_SHADER_DISK_CACHE, no shader cache at all), pipeline_ms (time Qt spent creating graphics
//   pipelines: compiling and linking shaders, or loading them from a cache; -1 without an RHI).
// QTRT_APP_NAME sets the application name, so a kit run gets its own cache folders
// (%LOCALAPPDATA%\<name>\cache\qtpipelinecache-* and qtshadercache-*).
// A watchdog ends the process if it is still running 60 s after it should have quit.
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
#include <rhi/qrhi.h>

#include <atomic>
#include <memory>
#include <mutex>

#include "../common/qtrt-crashlog.h"
#include "../common/qtrt-eventspath.h"
#include "../common/qtrt-gltest.h"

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

namespace {
constexpr qint64 kWarmupMs = 2000;

// shared by the gui thread and the render thread (threaded render loop). Held by the connections through a
// shared_ptr, so a late frameSwapped during shutdown can't touch freed memory.
struct Stats
{
    QElapsedTimer sinceStart; // started in main() before any other thread, only read afterwards
    std::atomic<qint64> firstFrameMs{-1};
    std::atomic<int> frames{0};
    std::atomic<int> warmFrames{-1}; // frame count when the warm-up ended
    std::atomic<qint64> warmMs{-1};
    std::atomic<qint64> warmCpuMs{-1};
    std::mutex glMutex;
    QString glRenderer, glVersion;
};
} // namespace

int main(int argc, char *argv[])
{
    qtrtcrashlog::install(qtrtcrashlog::eventsPath(L"qtrt-quick-events.txt").c_str());
    const int seconds = qEnvironmentVariableIsSet("QTRT_SECONDS") ? qEnvironmentVariableIntValue("QTRT_SECONDS") : 10;
    qtrtgltest::startWatchdog(seconds + 60);
    auto stats = std::make_shared<Stats>();
    stats->sinceStart.start();

    QGuiApplication app(argc, argv);
    if (qEnvironmentVariableIsSet("QTRT_APP_NAME")) // its own shader cache folders (see the top)
        QCoreApplication::setApplicationName(qEnvironmentVariable("QTRT_APP_NAME"));

    QQmlApplicationEngine engine;
    // QTRT_TOUR=1: pages of Qt Quick Controls, lists, text, animations and effects that change by themselves
    const bool tour = qEnvironmentVariableIsSet("QTRT_TOUR");
    engine.loadFromModule("QtRtQuick", tour ? "Tour" : "Main");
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
    qInfo("qtrt-quick: qml loaded"); // in the events file: before or after the scene graph came up

    QObject::connect(window, &QQuickWindow::sceneGraphInitialized, window, [stats] {
        if (QOpenGLContext *ctx = QOpenGLContext::currentContext()) {
            QOpenGLFunctions *f = ctx->functions();
            std::lock_guard<std::mutex> lock(stats->glMutex);
            stats->glRenderer = QString::fromLatin1(reinterpret_cast<const char *>(f->glGetString(GL_RENDERER)));
            stats->glVersion = QString::fromLatin1(reinterpret_cast<const char *>(f->glGetString(GL_VERSION)));
            // for the events file: what the gl implementation offers (angle on d3d9 / d3d11 differ a lot)
            qInfo("GL_EXTENSIONS %s", reinterpret_cast<const char *>(f->glGetString(GL_EXTENSIONS)));
        } else {
            qInfo("qtrt-quick: sceneGraphInitialized without a current GL context");
        }
    }, Qt::DirectConnection);
    QObject::connect(window, &QQuickWindow::frameSwapped, window, [stats] {
        const qint64 now = stats->sinceStart.elapsed();
        const int n = stats->frames.fetch_add(1) + 1;
        if (n == 1) {
            stats->firstFrameMs.store(now);
            // the GL strings, when sceneGraphInitialized gave none (the tour's bench runs on the Surface RT
            // had an empty gl_renderer); the context is current right after the swap
            if (QOpenGLContext *ctx = QOpenGLContext::currentContext()) {
                std::lock_guard<std::mutex> lock(stats->glMutex);
                if (stats->glRenderer.isEmpty()) {
                    QOpenGLFunctions *f = ctx->functions();
                    stats->glRenderer = QString::fromLatin1(reinterpret_cast<const char *>(f->glGetString(GL_RENDERER)));
                    stats->glVersion = QString::fromLatin1(reinterpret_cast<const char *>(f->glGetString(GL_VERSION)));
                    qInfo("qtrt-quick: GL strings read at the first frame");
                }
            }
        }
        const qint64 first = stats->firstFrameMs.load();
        if (stats->warmFrames.load() < 0 && first >= 0 && now - first >= kWarmupMs) {
            stats->warmCpuMs.store(qtrtgltest::processCpuMs());
            stats->warmMs.store(now);
            stats->warmFrames.store(n);
        }
    }, Qt::DirectConnection);

    QTimer::singleShot(seconds * 1000, &app, [&app, window, stats] {
        const qint64 now = stats->sinceStart.elapsed();
        const qint64 cpuNow = qtrtgltest::processCpuMs();
        const int n = stats->frames.load();
        const int warmFrames = stats->warmFrames.load();
        const double warmSecs = warmFrames >= 0 ? (now - stats->warmMs.load()) / 1000.0 : 0.0;
        const double fps = warmSecs > 0 ? (n - warmFrames) / warmSecs : 0.0;
        const qint64 cpuMs = (warmFrames >= 0 && cpuNow >= 0) ? cpuNow - stats->warmCpuMs.load() : -1;
        const double cpuPct = (warmSecs > 0 && cpuMs >= 0) ? cpuMs / (warmSecs * 10.0) : -1.0;
        // the JS benchmark after the measurement (it blocks the gui thread while it runs)
        QVariant jsMs(-1);
        QMetaObject::invokeMethod(window, "bench", Q_RETURN_ARG(QVariant, jsMs));
        // before grabWindow, which may make pipelines of its own
        qint64 pipelineMs = -1;
        if (QRhi *rhi = window->rhi())
            pipelineMs = rhi->statistics().totalPipelineCreationTime;
        const char *cacheMode = qEnvironmentVariableIntValue("QT_DISABLE_SHADER_DISK_CACHE") ? "off"
                : qEnvironmentVariableIntValue("QSG_RHI_DISABLE_DISK_CACHE") ? "legacy" : "on";
        const QImage shot = window->grabWindow();
        const QString base = basePath();
        const bool saved = !shot.isNull() && shot.save(base + QStringLiteral(".png"));
        QString renderer, version;
        {
            std::lock_guard<std::mutex> lock(stats->glMutex);
            renderer = stats->glRenderer;
            version = stats->glVersion;
        }
        const QString line = QStringLiteral("qtrt-quick scene=%1 backend=%2 gl_renderer=\"%3\" gl_version=\"%4\" ")
                .arg(qEnvironmentVariableIsSet("QTRT_TOUR") ? QStringLiteral("tour") : QStringLiteral("main"),
                     apiName(window->rendererInterface()->graphicsApi()), renderer, version)
                + QStringLiteral("first_frame_ms=%1 frames=%2 fps=%3 cpu_pct=%4 ")
                .arg(stats->firstFrameMs.load()).arg(n).arg(fps, 0, 'f', 1).arg(cpuPct, 0, 'f', 0)
                + QStringLiteral("shot=%1 shot_colours=%2 size=%3x%4 js_mode=%5 js_ms=%6 cache=%7 pipeline_ms=%8\n")
                .arg(saved ? QStringLiteral("ok") : QStringLiteral("FAIL"))
                .arg(qtrtgltest::shotColours(shot)).arg(shot.width()).arg(shot.height())
                .arg(qEnvironmentVariableIsSet("QV4_FORCE_INTERPRETER") ? QStringLiteral("interpreter")
                                                                         : QStringLiteral("default"))
                .arg(jsMs.toInt()).arg(QLatin1StringView(cacheMode)).arg(pipelineMs);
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
