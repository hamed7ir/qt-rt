// qtrt-probe: checks what a Qt RT SDK build can do on the device and writes a report.
//   qtrt-probe.exe          window with the report (Copy / Save buttons)
//   qtrt-probe.exe --auto   runs the checks, writes the report, exits (exit code = number of FAILs)
// The report goes to qtrt-probe-report.txt next to the exe (or to Documents if that folder is read-only).
#include <QtConcurrent/QtConcurrent>
#include <QtNetwork/QtNetwork>
#include <QtSql/QtSql>
#include <QtWidgets/QtWidgets>
#include <QtXml/QtXml>

#include <stdexcept>

#include <windows.h>

#include "../common/qtrt-crashlog.h"
#include "../common/qtrt-eventspath.h"

using namespace Qt::StringLiterals;

namespace {

struct Report
{
    QStringList lines;
    int fails = 0;
    void ok(const QString &name, const QString &detail = {}) { add(u"ok  "_s, name, detail); }
    void info(const QString &name, const QString &detail = {}) { add(u"info"_s, name, detail); }
    void fail(const QString &name, const QString &detail = {}) { add(u"FAIL"_s, name, detail); ++fails; }
    void check(bool good, const QString &name, const QString &detail = {})
    {
        good ? ok(name, detail) : fail(name, detail);
    }

private:
    void add(const QString &tag, const QString &name, const QString &detail)
    {
        lines << (detail.isEmpty() ? tag + u' ' + name : tag + u' ' + name + u": "_s + detail);
    }
};

Q_NEVER_INLINE int probeThrow(volatile int v)
{
    if (v > 0)
        throw std::runtime_error("probe exception");
    return v;
}

bool moduleLoaded(const wchar_t *name)
{
    return GetModuleHandleW(name) != nullptr;
}

void probeSystem(Report &r)
{
    r.info(u"Qt"_s, QString::fromLatin1(QLibraryInfo::build()));
    r.info(u"OS"_s, QSysInfo::prettyProductName() + u", kernel "_s + QSysInfo::kernelVersion()
               + u", "_s + QOperatingSystemVersion::current().name() + u' '
               + QOperatingSystemVersion::current().version().toString());
    r.info(u"CPU"_s, QSysInfo::currentCpuArchitecture() + u" (built for "_s
               + QSysInfo::buildCpuArchitecture() + u"), "_s
               + QString::number(QThread::idealThreadCount()) + u" threads"_s);
    using GetProcessDpiAwarenessFn = HRESULT(WINAPI *)(HANDLE, int *);
    int awareness = -1;
    if (HMODULE shcore = LoadLibraryW(L"shcore.dll")) {
        if (auto fn = reinterpret_cast<GetProcessDpiAwarenessFn>(
                    reinterpret_cast<void *>(GetProcAddress(shcore, "GetProcessDpiAwareness"))))
            fn(nullptr, &awareness);
    }
    r.info(u"DPI awareness"_s, QString::number(awareness) + u" (0 unaware, 1 system, 2 per monitor)"_s);
}

void probeScreens(Report &r)
{
    const auto screens = QGuiApplication::screens();
    r.check(!screens.isEmpty(), u"screens"_s, QString::number(screens.size()));
    for (QScreen *s : screens) {
        r.info(u"screen "_s + s->name(),
               QStringLiteral("%1x%2 logical, dpr %3, logical dpi %4, physical dpi %5, refresh %6 Hz")
                       .arg(s->geometry().width()).arg(s->geometry().height())
                       .arg(s->devicePixelRatio()).arg(s->logicalDotsPerInch())
                       .arg(s->physicalDotsPerInch()).arg(s->refreshRate()));
    }
}

void probeStylesFonts(Report &r)
{
    const QStringList styles = QStyleFactory::keys();
    r.check(!styles.isEmpty(), u"styles"_s, styles.join(u", "_s) + u"; current "_s
                + QApplication::style()->name());
    for (const QString &want : { u"Fusion"_s, u"Windows"_s, u"windowsvista"_s }) {
        std::unique_ptr<QStyle> st(QStyleFactory::create(want));
        r.check(st != nullptr, u"style "_s + want);
    }
    const QStringList families = QFontDatabase::families();
    r.check(families.size() > 5, u"font families"_s, QString::number(families.size()));
    const QFont def = QApplication::font();
    r.info(u"default font"_s, def.family() + u' ' + QString::number(def.pointSizeF()) + u"pt"_s);

    QImage img(240, 60, QImage::Format_ARGB32_Premultiplied);
    img.fill(Qt::white);
    {
        QPainter p(&img);
        p.setPen(Qt::black);
        QFont f = def;
        f.setPixelSize(28);
        p.setFont(f);
        p.drawText(img.rect(), Qt::AlignCenter, u"Qt RT ok"_s);
    }
    int dark = 0;
    for (int y = 0; y < img.height(); ++y)
        for (int x = 0; x < img.width(); ++x)
            dark += qGray(img.pixel(x, y)) < 128;
    r.check(dark > 100, u"text rendering"_s, QString::number(dark) + u" dark pixels"_s);
    r.info(u"loaded"_s, QStringList{
            moduleLoaded(L"dwrite.dll") ? u"dwrite"_s : u"-dwrite"_s,
            moduleLoaded(L"d2d1.dll") ? u"d2d1"_s : u"-d2d1"_s,
            moduleLoaded(L"d3d11.dll") ? u"d3d11"_s : u"-d3d11"_s,
            moduleLoaded(L"uxtheme.dll") ? u"uxtheme"_s : u"-uxtheme"_s,
            moduleLoaded(L"combase.dll") ? u"combase"_s : u"-combase"_s,
            moduleLoaded(L"UIAutomationCore.dll") ? u"uiautomationcore"_s : u"-uiautomationcore"_s }
                               .join(u' '));
}

void probeLocale(Report &r)
{
    const QLocale loc = QLocale::system();
    r.check(!loc.name().isEmpty(), u"locale"_s, loc.name() + u", ui languages "_s
                + loc.uiLanguages().join(u',') + u", "_s
                + loc.toString(QDateTime::currentDateTime(), QLocale::LongFormat));
#if QT_CONFIG(timezone)
    const QTimeZone tz = QTimeZone::systemTimeZone();
    r.check(tz.isValid(), u"time zone"_s, QString::fromUtf8(tz.id()) + u", "_s
                + QString::number(QTimeZone::availableTimeZoneIds().size()) + u" ids, offset "_s
                + QString::number(tz.offsetFromUtc(QDateTime::currentDateTime())) + u" s"_s);
#endif
    QCollator coll(loc);
    r.check(coll.compare(u"apple"_s, u"Banana"_s) < 0, u"collator"_s);
}

void probeFiles(Report &r)
{
    for (auto loc : { QStandardPaths::AppDataLocation, QStandardPaths::DocumentsLocation,
                      QStandardPaths::TempLocation, QStandardPaths::FontsLocation }) {
        const QString p = QStandardPaths::writableLocation(loc);
        r.check(!p.isEmpty(), u"path "_s + QString::number(int(loc)), p);
    }
    QTemporaryDir dir;
    r.check(dir.isValid(), u"temp dir"_s, dir.path());
    {
        QSettings ini(dir.filePath(u"t.ini"_s), QSettings::IniFormat);
        ini.setValue(u"a/b"_s, 42);
        ini.sync();
        QSettings reg(u"HKEY_CURRENT_USER\\Software\\QtRtProbe"_s, QSettings::NativeFormat);
        reg.setValue(u"probe"_s, u"x"_s);
        reg.sync();
        const bool regOk = reg.value(u"probe"_s).toString() == u"x"_s;
        reg.remove(QString());
        r.check(ini.value(u"a/b"_s).toInt() == 42 && regOk, u"settings ini+registry"_s);
    }
    QFileSystemWatcher watcher({ dir.path() });
    bool changed = false;
    QObject::connect(&watcher, &QFileSystemWatcher::directoryChanged, [&] { changed = true; });
    QFile f(dir.filePath(u"touch.txt"_s));
    f.open(QIODevice::WriteOnly);
    f.write("x");
    f.close();
    QElapsedTimer t;
    t.start();
    while (!changed && t.elapsed() < 3000)
        QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
    r.check(changed, u"file system watcher"_s, QString::number(t.elapsed()) + u" ms"_s);
}

void probeThreads(Report &r)
{
    QThread th;
    th.setObjectName(u"probe-thread"_s);
    QString name;
    QObject::connect(&th, &QThread::started, [&] { name = QThread::currentThread()->objectName(); });
    th.start();
    th.quit();
    r.check(th.wait(5000) && name == u"probe-thread"_s, u"QThread"_s);

    const QList<int> in{ 1, 2, 3, 4, 5, 6, 7, 8 };
    const QList<int> sq = QtConcurrent::blockingMapped(in, [](int v) { return v * v; });
    r.check(sq.size() == 8 && sq.last() == 64, u"QtConcurrent mapped"_s);

    try {
        probeThrow(1);
        r.fail(u"C++ exception"_s, u"not thrown"_s);
    } catch (const std::runtime_error &e) {
        r.ok(u"C++ exception"_s, QString::fromLatin1(e.what()));
    }
    auto fut = QtConcurrent::run([] { probeThrow(1); });
    try {
        fut.waitForFinished();
        r.fail(u"exception across QtConcurrent"_s, u"not rethrown"_s);
    } catch (const QUnhandledException &) {
        r.ok(u"exception across QtConcurrent"_s);
    } catch (...) {
        r.ok(u"exception across QtConcurrent"_s, u"other type"_s);
    }
}

void probeSqlXml(Report &r)
{
    {
        QSqlDatabase db = QSqlDatabase::addDatabase(u"QSQLITE"_s, u"probe"_s);
        db.setDatabaseName(u":memory:"_s);
        bool good = db.open();
        QSqlQuery q(db);
        good = good && q.exec(u"create table t(a integer, b text)"_s)
                && q.exec(u"insert into t values(1, 'one'), (2, 'two')"_s)
                && q.exec(u"select sum(a), group_concat(b) from t"_s) && q.next();
        r.check(good && q.value(0).toInt() == 3, u"sqlite"_s,
                good ? q.value(1).toString() : db.lastError().text() + q.lastError().text());
    }
    QSqlDatabase::removeDatabase(u"probe"_s);

    QXmlStreamReader xr("<a><b x='1'>t</b><b x='2'/></a>");
    int bs = 0;
    while (!xr.atEnd())
        if (xr.readNext() == QXmlStreamReader::StartElement && xr.name() == u"b"_s)
            ++bs;
    QDomDocument dom;
    const bool domOk = bool(dom.setContent(QByteArray("<r><i>1</i><i>2</i></r>")));
    r.check(!xr.hasError() && bs == 2 && domOk && dom.elementsByTagName(u"i"_s).size() == 2,
            u"xml stream + dom"_s);
}

void probeMisc(Report &r)
{
    QProcess pr;
    pr.start(u"cmd.exe"_s, { u"/c"_s, u"ver"_s });
    const bool ran = pr.waitForFinished(10000);
    r.check(ran && pr.exitCode() == 0, u"QProcess"_s,
            QString::fromLocal8Bit(pr.readAllStandardOutput()).trimmed());

    QStringList fmts;
    for (const QByteArray &f : QImageReader::supportedImageFormats())
        fmts << QString::fromLatin1(f);
    r.info(u"image formats"_s, fmts.join(u' '));
    QImage src(64, 64, QImage::Format_RGB32);
    src.fill(QColor(10, 200, 30));
    for (const char *fmt : { "png", "jpg", "bmp", "ico" }) {
        QByteArray data;
        QBuffer buf(&data);
        buf.open(QIODevice::WriteOnly);
        const bool wrote = src.save(&buf, fmt);
        QImage back;
        back.loadFromData(data, fmt);
        r.check(wrote && back.size() == src.size(), u"image "_s + QLatin1StringView(fmt),
                QString::number(data.size()) + u" bytes"_s);
    }
    QGuiApplication::clipboard()->setText(u"qtrt-probe"_s);
    r.check(QGuiApplication::clipboard()->text() == u"qtrt-probe"_s, u"clipboard"_s);
    QElapsedTimer et;
    et.start();
    QThread::msleep(20);
    r.check(et.elapsed() >= 15 && et.elapsed() < 500, u"timers"_s,
            QString::number(et.nsecsElapsed() / 1000) + u" us for 20 ms sleep"_s);
}

void probeNetwork(Report &r)
{
    r.info(u"tls backends"_s, QSslSocket::availableBackends().join(u", "_s) + u"; active "_s
               + QSslSocket::activeBackend());
    r.check(QSslSocket::supportsSsl(), u"tls support"_s);
    QNetworkInformation::loadDefaultBackend();
    if (auto ni = QNetworkInformation::instance())
        r.info(u"network information"_s, ni->backendName() + u", reachability "_s
                   + QString::number(int(ni->reachability())));
    const QHostInfo hi = QHostInfo::fromName(u"github.com"_s);
    r.check(hi.error() == QHostInfo::NoError && !hi.addresses().isEmpty(), u"dns"_s,
            hi.error() == QHostInfo::NoError ? hi.addresses().first().toString() : hi.errorString());

    QNetworkAccessManager nam;
    QNetworkRequest req(QUrl(u"https://api.github.com/zen"_s));
    req.setHeader(QNetworkRequest::UserAgentHeader, u"qtrt-probe"_s);
    req.setTransferTimeout(20000);
    QNetworkReply *reply = nam.get(req);
    QEventLoop loop;
    QObject::connect(reply, &QNetworkReply::finished, &loop, &QEventLoop::quit);
    QTimer::singleShot(25000, &loop, &QEventLoop::quit);
    loop.exec();
    const QSslConfiguration ssl = reply->sslConfiguration();
    const QString proto = ssl.sessionProtocol() == QSsl::TlsV1_2 ? u"TLS 1.2"_s
                        : ssl.sessionProtocol() == QSsl::TlsV1_3 ? u"TLS 1.3"_s
                                                                  : QString::number(int(ssl.sessionProtocol()));
    const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    r.check(reply->isFinished() && reply->error() == QNetworkReply::NoError && status == 200,
            u"https get"_s, QStringLiteral("status %1, %2, cipher %3, %4")
                                    .arg(status).arg(proto, ssl.sessionCipher().name(),
                                                     reply->isFinished() ? reply->errorString()
                                                                         : u"timeout"_s));
    reply->deleteLater();
}

QString runAll()
{
    Report r;
    QElapsedTimer total;
    total.start();
    for (auto step : { probeSystem, probeScreens, probeStylesFonts, probeLocale, probeFiles,
                       probeThreads, probeSqlXml, probeMisc, probeNetwork }) {
        try {
            step(r);
        } catch (const std::exception &e) {
            r.fail(u"unexpected exception"_s, QString::fromLatin1(e.what()));
        }
    }
    r.info(u"total"_s, QString::number(total.elapsed()) + u" ms, "_s + QString::number(r.fails)
               + u" FAIL"_s);
    return r.lines.join(u'\n') + u'\n';
}

QString saveReport(const QString &text)
{
    QStringList dirs{ QCoreApplication::applicationDirPath(),
                      QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation) };
    for (const QString &d : dirs) {
        QFile f(d + u"/qtrt-probe-report.txt"_s);
        if (f.open(QIODevice::WriteOnly | QIODevice::Text)) {
            f.write(text.toUtf8());
            return f.fileName();
        }
    }
    return {};
}

} // namespace

int main(int argc, char **argv)
{
    qtrtcrashlog::install(qtrtcrashlog::eventsPath(L"qtrt-probe-events.txt").c_str());
    QApplication app(argc, argv);
    QApplication::setApplicationName(u"qtrt-probe"_s);
    const bool autoMode = app.arguments().contains(u"--auto"_s);

    const QString text = runAll();
    const QString path = saveReport(text);
    const int fails = int(text.count(u"\nFAIL "_s) + (text.startsWith(u"FAIL "_s) ? 1 : 0));
    if (autoMode) {
        qtrtcrashlog::finish(fails);
        return fails;
    }

    QWidget w;
    w.setWindowTitle(u"qtrt-probe - "_s + QString::number(fails) + u" FAIL"_s);
    auto edit = new QPlainTextEdit(text + u"\nreport: "_s + path + u'\n');
    edit->setReadOnly(true);
    edit->setFont(QFontDatabase::systemFont(QFontDatabase::FixedFont));
    auto copy = new QPushButton(u"Copy"_s);
    QObject::connect(copy, &QPushButton::clicked, [&] { QGuiApplication::clipboard()->setText(text); });
    auto quit = new QPushButton(u"Close"_s);
    QObject::connect(quit, &QPushButton::clicked, &app, &QApplication::quit);
    auto buttons = new QHBoxLayout;
    buttons->addStretch();
    buttons->addWidget(copy);
    buttons->addWidget(quit);
    auto lay = new QVBoxLayout(&w);
    lay->addWidget(edit);
    lay->addLayout(buttons);
    w.resize(900, 640);
    w.show();
    const int rc = app.exec();
    qtrtcrashlog::finish(rc);
    return rc;
}
