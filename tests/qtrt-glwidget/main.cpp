// qtrt-glwidget: Qt RT gl sdk smoke test. A QOpenGLWidget (spinning triangle, OpenGL ES 2 shaders) next to plain
// widgets, so the window composes widgets and GL through the backing store's RHI path. After QTRT_SECONDS (default
// 10) it writes one result line (GL renderer / version, frames, fps) and grabFramebuffer() as a PNG, then quits.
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

static QString basePath()
{
    const QStringList args = QCoreApplication::arguments();
    const qsizetype i = args.indexOf(QStringLiteral("--log"));
    if (i >= 0 && i + 1 < args.size())
        return args.at(i + 1);
    return QCoreApplication::applicationDirPath() + QStringLiteral("/qtrt-glwidget");
}

class Triangle : public QOpenGLWidget, protected QOpenGLFunctions
{
public:
    int frames = 0;
    QElapsedTimer sinceFirst;
    QString renderer, version;

protected:
    void initializeGL() override
    {
        initializeOpenGLFunctions();
        renderer = QString::fromLatin1(reinterpret_cast<const char *>(glGetString(GL_RENDERER)));
        version = QString::fromLatin1(reinterpret_cast<const char *>(glGetString(GL_VERSION)));
        qInfo("GL_EXTENSIONS %s", reinterpret_cast<const char *>(glGetString(GL_EXTENSIONS)));
        m_program.addShaderFromSourceCode(QOpenGLShader::Vertex,
            "attribute vec2 pos;\n"
            "attribute vec3 col;\n"
            "uniform float angle;\n"
            "varying vec3 vcol;\n"
            "void main() {\n"
            "    float c = cos(angle), s = sin(angle);\n"
            "    gl_Position = vec4(c * pos.x - s * pos.y, s * pos.x + c * pos.y, 0.0, 1.0);\n"
            "    vcol = col;\n"
            "}\n");
        m_program.addShaderFromSourceCode(QOpenGLShader::Fragment,
            "#ifdef GL_ES\n"
            "precision mediump float;\n"
            "#endif\n"
            "varying vec3 vcol;\n"
            "void main() { gl_FragColor = vec4(vcol, 1.0); }\n");
        m_program.bindAttributeLocation("pos", 0);
        m_program.bindAttributeLocation("col", 1);
        if (!m_program.link())
            qWarning("qtrt-glwidget: shader link failed: %s", qPrintable(m_program.log()));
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
        if (frames++ == 0)
            sinceFirst.start();
        m_angle += 0.02;
        update();
    }

private:
    QOpenGLShaderProgram m_program;
    double m_angle = 0;
};

int main(int argc, char *argv[])
{
    qtrtcrashlog::install(qtrtcrashlog::eventsPath(L"qtrt-glwidget-events.txt").c_str());
    QApplication app(argc, argv);

    QWidget window;
    window.setWindowTitle(QStringLiteral("qtrt-glwidget"));
    auto *gl = new Triangle;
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

    const int seconds = qEnvironmentVariableIsSet("QTRT_SECONDS") ? qEnvironmentVariableIntValue("QTRT_SECONDS") : 10;
    QTimer::singleShot(seconds * 1000, &app, [&] {
        const double secs = gl->sinceFirst.isValid() ? gl->sinceFirst.elapsed() / 1000.0 : 0.0;
        const QImage shot = gl->grabFramebuffer();
        const QString base = basePath();
        const bool saved = !shot.isNull() && shot.save(base + QStringLiteral(".png"));
        const QString line = QStringLiteral("qtrt-glwidget gl_renderer=\"%1\" gl_version=\"%2\" frames=%3 seconds=%4 "
                                            "fps=%5 shot=%6 size=%7x%8\n")
                .arg(gl->renderer, gl->version).arg(gl->frames).arg(secs, 0, 'f', 1)
                .arg(secs > 0 ? gl->frames / secs : 0.0, 0, 'f', 1)
                .arg(saved ? QStringLiteral("ok") : QStringLiteral("FAIL"))
                .arg(shot.width()).arg(shot.height());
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
