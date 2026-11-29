// qtrt-vlcqt: checks the Qt pieces VLC 3.0.24's Qt 6 interface needs (see qtrt-vlcqt.pro): QtSvg (QSvgRenderer),
// the svg icon engine (a QIcon from an .svg), the svg / jpeg / ico image formats (static plugins), the qwindows
// platform with the modern windows style, and Qt's private gui headers (gui-private).
// It prints "ok   <check>" or "FAIL <check>" lines and a summary line, and writes them to <base>.result.txt
// (default next to the exe; qtrt-vlcqt.exe [--log <base>]). The exit code is the number of failures.
#include <QtCore/QBuffer>
#include <QtCore/QFile>
#include <QtGui/QIcon>
#include <QtGui/QImage>
#include <QtGui/QImageReader>
#include <QtGui/QPainter>
#include <QtGui/private/qguiapplication_p.h>
#include <QtSvg/QSvgRenderer>
#include <QtWidgets/QApplication>
#include <QtWidgets/QStyle>
#include <QtWidgets/QStyleFactory>

#include <cstdio>

static QStringList g_lines;
static int g_failures = 0;

static void check(bool ok, const QString &name, const QString &detail = QString())
{
    QString line = (ok ? QStringLiteral("ok   ") : QStringLiteral("FAIL ")) + name;
    if (!detail.isEmpty())
        line += QStringLiteral("  ") + detail;
    g_lines << line;
    if (!ok)
        ++g_failures;
    std::fprintf(stdout, "%s\n", qPrintable(line));
    std::fflush(stdout);
}

static bool near(QRgb c, int r, int g, int b)
{
    return qAbs(qRed(c) - r) < 24 && qAbs(qGreen(c) - g) < 24 && qAbs(qBlue(c) - b) < 24;
}

static QString rgb(QRgb c)
{
    return QStringLiteral("rgb(%1,%2,%3)").arg(qRed(c)).arg(qGreen(c)).arg(qBlue(c));
}

int main(int argc, char *argv[])
{
    QApplication app(argc, argv);

    // the image formats VLC links as static plugins
    const QList<QByteArray> formats = QImageReader::supportedImageFormats();
    for (const char *f : { "svg", "jpg", "ico" })
        check(formats.contains(QByteArray(f)), QStringLiteral("image format %1").arg(QLatin1StringView(f)));

    // QtSvg: a blue square with a red circle (test.svg)
    QSvgRenderer svg(QStringLiteral(":/qtrt-vlcqt/test.svg"));
    QImage img(64, 64, QImage::Format_ARGB32_Premultiplied);
    img.fill(Qt::transparent);
    {
        QPainter p(&img);
        svg.render(&p);
    }
    check(svg.isValid() && near(img.pixel(32, 32), 224, 48, 32) && near(img.pixel(3, 3), 32, 96, 192),
          QStringLiteral("QSvgRenderer"), rgb(img.pixel(32, 32)) + QLatin1Char(' ') + rgb(img.pixel(3, 3)));

    // the svg icon engine (qsvgicon), as VLC's toolbar icons use it
    const QIcon icon(QStringLiteral(":/qtrt-vlcqt/test.svg"));
    const QImage ic = icon.pixmap(48, 48).toImage();
    const bool icOk = !ic.isNull() && ic.width() >= 48 && near(ic.pixel(ic.width() / 2, ic.height() / 2), 224, 48, 32);
    check(icOk, QStringLiteral("svg icon engine"),
          QStringLiteral("%1x%2 %3").arg(ic.width()).arg(ic.height())
                  .arg(ic.isNull() ? QStringLiteral("null") : rgb(ic.pixel(ic.width() / 2, ic.height() / 2))));

    // jpeg and ico: write and read back
    for (const char *f : { "JPG", "ICO" }) {
        QByteArray data;
        QBuffer buf(&data);
        buf.open(QIODevice::WriteOnly);
        const bool written = img.convertToFormat(QImage::Format_RGB32).save(&buf, f);
        QImage back;
        const bool read = written && back.loadFromData(data, f);
        check(written && read && near(back.pixel(32, 32), 224, 48, 32),
              QStringLiteral("%1 write + read").arg(QLatin1StringView(f)), QStringLiteral("%1 bytes").arg(data.size()));
    }

    // platform and style (VLC asks for qwindows and qmodernwindowsstyle)
    check(QGuiApplication::platformName() == QLatin1StringView("windows"), QStringLiteral("platform plugin"),
          QGuiApplication::platformName());
    check(!QStyleFactory::keys().isEmpty(), QStringLiteral("styles"),
          QStyleFactory::keys().join(QLatin1Char(',')) + QStringLiteral(" current=") + app.style()->name());

    // Qt's private gui headers (VLC's private-gui.pro): the platform integration through QGuiApplicationPrivate
    check(QGuiApplicationPrivate::platformIntegration() != nullptr, QStringLiteral("gui-private"));

    const QString summary = QStringLiteral("qtrt-vlcqt checks=%1 failures=%2 qt=%3")
            .arg(g_lines.size()).arg(g_failures).arg(QLatin1StringView(qVersion()));
    g_lines << summary;
    std::fprintf(stdout, "%s\n", qPrintable(summary));

    QString base = QCoreApplication::applicationDirPath() + QStringLiteral("/qtrt-vlcqt");
    const QStringList args = QCoreApplication::arguments();
    const qsizetype i = args.indexOf(QStringLiteral("--log"));
    if (i >= 0 && i + 1 < args.size())
        base = args.at(i + 1);
    QFile out(base + QStringLiteral(".result.txt"));
    if (out.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text))
        out.write(g_lines.join(QLatin1Char('\n')).toUtf8() + '\n');
    return g_failures;
}
