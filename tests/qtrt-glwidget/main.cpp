// qtrt-glwidget: Qt RT gl sdk smoke test. A QOpenGLWidget (spinning triangle, OpenGL ES 2 shaders) next to plain
// widgets, so the window composes widgets and GL through the backing store's RHI path. After QTRT_SECONDS (default
// 10) it writes one result line and grabFramebuffer() as a PNG, then quits. The result line: gl_renderer /
// gl_version, first_frame_ms (process start -> first paintGL), fps and cpu_pct over the time after a 2 s warm-up
// (cpu_pct: process cpu time in % of one core), shot_colours (distinct colours on a 32x32 grid: 1 = blank),
// link_ms (compiling + linking the shaders, or loading them from Qt's shader disk cache: they are added as
// cacheable shaders). QTRT_APP_NAME sets the application name, so a kit run gets its own cache folder
// (%LOCALAPPDATA%\<name>\cache\qtshadercache-*).
// A watchdog ends the process if it is still running 60 s after it should have quit.
//   qtrt-glwidget.exe [--log <base>]   -> <base>.events.txt, <base>.result.txt, <base>.png (default: next to the exe)
#include <QtCore/QElapsedTimer>
#include <QtCore/QFile>
#include <QtCore/QTimer>
#include <QtGui/QOpenGLFunctions>
#include <QtOpenGL/QOpenGLShaderProgram>
#include <QtOpenGLWidgets/QOpenGLWidget>
#include <QtWidgets/QApplication>
#include <QtWidgets/QHBoxLayout>
#include <QtWidgets/QLabel>
#include <QtWidgets/QVBoxLayout>
#include <QtWidgets/QWidget>

#include "../common/qtrt-crashlog.h"
#include "../common/qtrt-eventspath.h"
#include "../common/qtrt-gltest.h"

static QString basePath()
{
    const QStringList args = QCoreApplication::arguments();
    const qsizetype i = args.indexOf(QStringLiteral("--log"));
    if (i >= 0 && i + 1 < args.size())
        return args.at(i + 1);
    return QCoreApplication::applicationDirPath() + QStringLiteral("/qtrt-glwidget");
}

static constexpr qint64 kWarmupMs = 2000;

class Triangle : public QOpenGLWidget, protected QOpenGLFunctions
{
public:
    explicit Triangle(const QElapsedTimer &sinceStart) : m_sinceStart(sinceStart) {}

    int frames = 0;
    qint64 firstFrameMs = -1;
    int warmFrames = -1;
    qint64 warmMs = -1;
    qint64 warmCpuMs = -1;
    double linkMs = -1;
    QString renderer, version;

protected:
    void initializeGL() override
    {
        initializeOpenGLFunctions();
        renderer = QString::fromLatin1(reinterpret_cast<const char *>(glGetString(GL_RENDERER)));
        version = QString::fromLatin1(reinterpret_cast<const char *>(glGetString(GL_VERSION)));
        qInfo("GL_EXTENSIONS %s", reinterpret_cast<const char *>(glGetString(GL_EXTENSIONS)));
        // cacheable: link() loads a program binary from Qt's disk cache when it has one, else compiles
        m_program.addCacheableShaderFromSourceCode(QOpenGLShader::Vertex,
            "attribute vec2 pos;\n"
            "attribute vec3 col;\n"
            "uniform float angle;\n"
            "varying vec3 vcol;\n"
            "void main() {\n"
            "    float c = cos(angle), s = sin(angle);\n"
            "    gl_Position = vec4(c * pos.x - s * pos.y, s * pos.x + c * pos.y, 0.0, 1.0);\n"
            "    vcol = col;\n"
            "}\n");
        m_program.addCacheableShaderFromSourceCode(QOpenGLShader::Fragment,
            "#ifdef GL_ES\n"
            "precision mediump float;\n"
            "#endif\n"
            "varying vec3 vcol;\n"
            "void main() { gl_FragColor = vec4(vcol, 1.0); }\n");
        m_program.bindAttributeLocation("pos", 0);
        m_program.bindAttributeLocation("col", 1);
        QElapsedTimer linkTimer;
        linkTimer.start();
        if (!m_program.link())
            qWarning("qtrt-glwidget: shader link failed: %s", qPrintable(m_program.log()));
        linkMs = linkTimer.nsecsElapsed() / 1000000.0;
    }
    void paintGL() override
    {
        static const GLfloat pos[] = { 0.0f, 0.8f, -0.7f, -0.6f, 0.7f, -0.6f };
        static const GLfloat col[] = { 1, 0.3f, 0.2f, 0.2f, 1, 0.3f, 0.3f, 0.4f, 1 };
        glClearColor(0.12f, 0.15f, 0.19f, 1.0f);
        glClear(GL_COLOR_BUFFER_BIT);
        m_program.bind();
        m_program.setUniformValue("angle", float(m_angle));
        glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, 0, pos);
        glVertexAttribPointer(1, 3, GL_FLOAT, GL_FALSE, 0, col);
        glEnableVertexAttribArray(0);
        glEnableVertexAttribArray(1);
        glDrawArrays(GL_TRIANGLES, 0, 3);
        glDisableVertexAttribArray(0);
        glDisableVertexAttribArray(1);
        m_program.release();
        const qint64 now = m_sinceStart.elapsed();
        if (++frames == 1)
            firstFrameMs = now;
        if (warmFrames < 0 && now - firstFrameMs >= kWarmupMs) {
            warmCpuMs = qtrtgltest::processCpuMs();
            warmMs = now;
            warmFrames = frames;
        }
        m_angle += 0.02;
        update();
    }

private:
    const QElapsedTimer &m_sinceStart;
    QOpenGLShaderProgram m_program;
    double m_angle = 0;
};

int main(int argc, char *argv[])
{
    qtrtcrashlog::install(qtrtcrashlog::eventsPath(L"qtrt-glwidget-events.txt").c_str());
    const int seconds = qEnvironmentVariableIsSet("QTRT_SECONDS") ? qEnvironmentVariableIntValue("QTRT_SECONDS") : 10;
    qtrtgltest::startWatchdog(seconds + 60);
    QElapsedTimer sinceStart;
    sinceStart.start();

    QApplication app(argc, argv);
    if (qEnvironmentVariableIsSet("QTRT_APP_NAME")) // its own shader cache folder (see the top)
        QCoreApplication::setApplicationName(qEnvironmentVariable("QTRT_APP_NAME"));

    QWidget window;
    window.setWindowTitle(QStringLiteral("qtrt-glwidget"));
    auto *gl = new Triangle(sinceStart);
    gl->setMinimumSize(480, 360);
    auto *side = new QVBoxLayout;
    auto *label = new QLabel(QStringLiteral("plain widgets next to a QOpenGLWidget"));
    side->addWidget(label);
    side->addStretch();
    auto *row = new QHBoxLayout(&window);
    row->addWidget(gl, 1);
    row->addLayout(side);
    window.resize(800, 420);
    window.show();

    QTimer::singleShot(seconds * 1000, &app, [&] {
        const qint64 now = sinceStart.elapsed();
        const qint64 cpuNow = qtrtgltest::processCpuMs();
        const double warmSecs = gl->warmFrames >= 0 ? (now - gl->warmMs) / 1000.0 : 0.0;
        const double fps = warmSecs > 0 ? (gl->frames - gl->warmFrames) / warmSecs : 0.0;
        const qint64 cpuMs = (gl->warmFrames >= 0 && cpuNow >= 0) ? cpuNow - gl->warmCpuMs : -1;
        const double cpuPct = (warmSecs > 0 && cpuMs >= 0) ? cpuMs / (warmSecs * 10.0) : -1.0;
        const QImage shot = gl->grabFramebuffer();
        const QString base = basePath();
        const bool saved = !shot.isNull() && shot.save(base + QStringLiteral(".png"));
        const QString line = QStringLiteral("qtrt-glwidget gl_renderer=\"%1\" gl_version=\"%2\" ")
                .arg(gl->renderer, gl->version)
                + QStringLiteral("first_frame_ms=%1 frames=%2 fps=%3 cpu_pct=%4 ")
                .arg(gl->firstFrameMs).arg(gl->frames).arg(fps, 0, 'f', 1).arg(cpuPct, 0, 'f', 0)
                + QStringLiteral("shot=%1 shot_colours=%2 size=%3x%4 link_ms=%5\n")
                .arg(saved ? QStringLiteral("ok") : QStringLiteral("FAIL"))
                .arg(qtrtgltest::shotColours(shot)).arg(shot.width()).arg(shot.height())
                .arg(gl->linkMs, 0, 'f', 1);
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
