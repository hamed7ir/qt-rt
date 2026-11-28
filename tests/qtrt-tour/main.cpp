// qtrt-tour: drives Qt Widgets through a fixed tour on its own (styles, item views, text, painting,
// dialogs, menus, resizing) and logs how long each step took. It is the workload for the PGO
// profiling runs and a benchmark for comparing builds.
//   qtrt-tour.exe [--rounds N] [--log file]      default 3 rounds, log qtrt-tour-log.txt next to the exe
#include <QtWidgets/QtWidgets>

#include <functional>

#include "../common/qtrt-crashlog.h"
#include "../common/qtrt-eventspath.h"

using namespace Qt::StringLiterals;

namespace {

class PaintBox : public QWidget
{
public:
    int frame = 0;

protected:
    void paintEvent(QPaintEvent *) override
    {
        QPainter p(this);
        p.setRenderHint(QPainter::Antialiasing);
        const QRectF r = rect();
        QLinearGradient lg(r.topLeft(), r.bottomRight());
        lg.setColorAt(0, QColor::fromHsv((frame * 7) % 360, 160, 230));
        lg.setColorAt(1, QColor::fromHsv((frame * 7 + 180) % 360, 160, 120));
        p.fillRect(r, lg);
        QPainterPath path;
        for (int i = 0; i < 40; ++i) {
            const qreal a = (i + frame) * 0.157;
            path.lineTo(r.center() + QPointF(std::cos(a) * r.width() * 0.4, std::sin(a * 1.3) * r.height() * 0.4));
        }
        p.setPen(QPen(Qt::white, 2.5));
        p.drawPath(path);
        QRadialGradient rg(r.center(), r.width() / 3);
        rg.setColorAt(0, QColor(255, 255, 255, 160));
        rg.setColorAt(1, Qt::transparent);
        p.setBrush(rg);
        p.drawEllipse(r.center(), r.width() / 4, r.height() / 4);
        QImage img(96, 96, QImage::Format_ARGB32_Premultiplied);
        img.fill(Qt::transparent);
        {
            QPainter ip(&img);
            ip.setRenderHint(QPainter::Antialiasing);
            ip.setBrush(Qt::darkCyan);
            ip.drawRoundedRect(img.rect().adjusted(4, 4, -4, -4), 16, 16);
            ip.setPen(Qt::white);
            ip.drawText(img.rect(), Qt::AlignCenter, QString::number(frame));
        }
        p.translate(r.width() * 0.8, r.height() * 0.25);
        p.rotate(frame * 3);
        p.drawImage(QPointF(-48, -48), img.scaled(96, 96, Qt::KeepAspectRatio, Qt::SmoothTransformation));
        p.resetTransform();
        QFont f = font();
        for (int i = 0; i < 6; ++i) {
            f.setPointSizeF(8 + i * 3);
            f.setItalic(i % 2);
            f.setBold(i % 3 == 0);
            p.setFont(f);
            p.setPen(Qt::black);
            p.drawText(QPointF(10, 30 + i * 34), u"Qt RT tour, frame %1"_s.arg(frame));
        }
    }
};

struct Tour
{
    QMainWindow win;
    QTabWidget *tabs = nullptr;
    QTableView *table = nullptr;
    QTreeView *tree = nullptr;
    QListView *list = nullptr;
    QSortFilterProxyModel *proxy = nullptr;
    QPlainTextEdit *plain = nullptr;
    QTextEdit *rich = nullptr;
    PaintBox *paint = nullptr;
    QFile log;
    QElapsedTimer total;
    QList<std::pair<QString, std::function<void()>>> steps;

    void build()
    {
        tabs = new QTabWidget;
        writeLog(u"phase build controls"_s);
        // 1: controls
        auto controls = new QWidget;
        auto grid = new QGridLayout(controls);
        for (int i = 0; i < 6; ++i) {
            grid->addWidget(new QPushButton(u"button %1"_s.arg(i)), 0, i);
            auto cb = new QCheckBox(u"check %1"_s.arg(i));
            cb->setChecked(i % 2);
            grid->addWidget(cb, 1, i);
            grid->addWidget(new QRadioButton(u"radio %1"_s.arg(i)), 2, i);
            auto combo = new QComboBox;
            for (int j = 0; j < 20; ++j)
                combo->addItem(u"item %1.%2"_s.arg(i).arg(j));
            grid->addWidget(combo, 3, i);
            auto spin = new QSpinBox;
            spin->setRange(0, 1000);
            spin->setValue(i * 100);
            grid->addWidget(spin, 4, i);
            auto slider = new QSlider(Qt::Horizontal);
            slider->setValue(i * 15);
            grid->addWidget(slider, 5, i);
            auto prog = new QProgressBar;
            prog->setValue(i * 20);
            grid->addWidget(prog, 6, i);
            grid->addWidget(new QLineEdit(u"line edit %1"_s.arg(i)), 7, i);
            grid->addWidget(new QDateTimeEdit(QDateTime::currentDateTime()), 8, i);
        }
        auto box = new QToolBox;
        for (int i = 0; i < 4; ++i)
            box->addItem(new QLabel(u"page %1 of the tool box"_s.arg(i)), u"section %1"_s.arg(i));
        grid->addWidget(box, 9, 0, 1, 6);
        tabs->addTab(controls, u"controls"_s);

        writeLog(u"phase build views"_s);
        // 2: views
        auto model = new QStandardItemModel(2000, 6, &win);
        for (int r = 0; r < 2000; ++r)
            for (int c = 0; c < 6; ++c)
                model->setItem(r, c, new QStandardItem(u"r%1 c%2 %3"_s.arg(r).arg(c).arg((r * 7919 + c * 104729) % 100000)));
        proxy = new QSortFilterProxyModel(&win);
        proxy->setSourceModel(model);
        proxy->setFilterKeyColumn(-1);
        table = new QTableView;
        table->setModel(proxy);
        table->setSortingEnabled(true);
        auto treeModel = new QStandardItemModel(&win);
        // one shared icon: every standardIcon() call builds its own icon (pixmaps up to 256 px), and
        // 1000 of them took ~300 MB, enough to run a 2 GB tablet out of memory (std::bad_alloc, 11-28)
        const QIcon fileIcon = QApplication::style()->standardIcon(QStyle::SP_FileIcon);
        for (int i = 0; i < 40; ++i) {
            auto top = new QStandardItem(u"folder %1"_s.arg(i));
            for (int j = 0; j < 25; ++j)
                top->appendRow(new QStandardItem(fileIcon, u"file %1.%2"_s.arg(i).arg(j)));
            treeModel->appendRow(top);
        }
        tree = new QTreeView;
        tree->setModel(treeModel);
        list = new QListView;
        list->setViewMode(QListView::IconMode);
        list->setModel(treeModel);
        list->setRootIndex(treeModel->index(0, 0));
        auto views = new QSplitter;
        views->addWidget(table);
        views->addWidget(tree);
        views->addWidget(list);
        tabs->addTab(views, u"views"_s);

        writeLog(u"phase build text"_s);
        // 3: text
        QString text;
        for (int i = 0; i < 3000; ++i)
            text += u"%1: the quick brown fox jumps over the lazy dog, line %1\n"_s.arg(i);
        plain = new QPlainTextEdit(text);
        rich = new QTextEdit;
        QString html = u"<h2>rich text</h2><ul>"_s;
        for (int i = 0; i < 30; ++i)
            html += u"<li><b>bold %1</b> <i>italic</i> <span style='color:#a04'>colour</span></li>"_s.arg(i);
        html += u"</ul><table border=1>"_s;
        for (int r = 0; r < 30; ++r) {
            html += u"<tr>"_s;
            for (int c = 0; c < 5; ++c)
                html += u"<td>%1,%2</td>"_s.arg(r).arg(c);
            html += u"</tr>"_s;
        }
        rich->setHtml(html + u"</table>"_s);
        auto texts = new QSplitter(Qt::Vertical);
        texts->addWidget(plain);
        texts->addWidget(rich);
        tabs->addTab(texts, u"text"_s);

        writeLog(u"phase build paint"_s);
        // 4: painting
        paint = new PaintBox;
        tabs->addTab(paint, u"paint"_s);

        win.setCentralWidget(tabs);
        auto menu = win.menuBar()->addMenu(u"&file"_s);
        for (int i = 0; i < 8; ++i)
            menu->addAction(u"action %1"_s.arg(i));
        win.statusBar()->showMessage(u"qtrt-tour"_s);
        win.resize(1000, 700);
    }

    void step(const QString &name, const std::function<void()> &fn) { steps.append({ name, fn }); }

    static void settle()
    {
        QCoreApplication::processEvents(QEventLoop::AllEvents, 100);
        QCoreApplication::sendPostedEvents();
    }

    void plan(int rounds)
    {
        const QStringList styles{ u"Fusion"_s, u"Windows"_s, u"windowsvista"_s };
        for (int round = 0; round < rounds; ++round) {
            for (const QString &style : styles) {
                if (!QStyleFactory::keys().contains(style, Qt::CaseInsensitive))
                    continue;
                const QString tag = u"r%1 %2 "_s.arg(round).arg(style);
                step(tag + u"set style"_s, [style] { QApplication::setStyle(style); });
                if (style == u"Fusion"_s) {
                    step(tag + u"dark palette"_s, [] {
                        QPalette p;
                        p.setColor(QPalette::Window, QColor(37, 37, 42));
                        p.setColor(QPalette::WindowText, Qt::white);
                        p.setColor(QPalette::Base, QColor(25, 25, 30));
                        p.setColor(QPalette::Text, Qt::white);
                        p.setColor(QPalette::Button, QColor(50, 50, 58));
                        p.setColor(QPalette::ButtonText, Qt::white);
                        p.setColor(QPalette::Highlight, QColor(140, 80, 200));
                        QApplication::setPalette(p);
                    });
                }
                for (int t = 0; t < 4; ++t)
                    step(tag + u"tab %1"_s.arg(t), [this, t] { tabs->setCurrentIndex(t); win.repaint(); });
                step(tag + u"table scroll"_s, [this] {
                    tabs->setCurrentIndex(1);
                    for (int v = 0; v <= 100; v += 5) {
                        table->verticalScrollBar()->setValue(table->verticalScrollBar()->maximum() * v / 100);
                        table->viewport()->repaint();
                    }
                });
                step(tag + u"table sort"_s, [this] {
                    for (int c = 0; c < 6; ++c)
                        table->sortByColumn(c, c % 2 ? Qt::DescendingOrder : Qt::AscendingOrder);
                    table->viewport()->repaint();
                });
                step(tag + u"table filter"_s, [this] {
                    for (const char *f : { "1", "12", "123", "r19", "" })
                        proxy->setFilterFixedString(QString::fromLatin1(f));
                    table->viewport()->repaint();
                });
                step(tag + u"tree expand"_s, [this] {
                    tree->expandAll();
                    tree->viewport()->repaint();
                    tree->collapseAll();
                    list->viewport()->repaint();
                });
                step(tag + u"plain text edit"_s, [this] {
                    tabs->setCurrentIndex(2);
                    QTextCursor c = plain->textCursor();
                    c.movePosition(QTextCursor::Start);
                    for (int i = 0; i < 200; ++i) {
                        c.insertText(u"inserted %1 "_s.arg(i));
                        c.movePosition(QTextCursor::Down);
                    }
                    plain->setTextCursor(c);
                    for (int v = 0; v <= 100; v += 10) {
                        plain->verticalScrollBar()->setValue(plain->verticalScrollBar()->maximum() * v / 100);
                        plain->viewport()->repaint();
                    }
                    plain->selectAll();
                    plain->copy();
                    plain->undo();
                });
                step(tag + u"rich text"_s, [this] {
                    rich->selectAll();
                    rich->setFontPointSize(10 + QRandomGenerator::global()->bounded(8));
                    rich->viewport()->repaint();
                    rich->document()->toPlainText();
                });
                step(tag + u"painting"_s, [this] {
                    tabs->setCurrentIndex(3);
                    for (int i = 0; i < 30; ++i) {
                        ++paint->frame;
                        paint->repaint();
                    }
                });
                step(tag + u"resize"_s, [this] {
                    for (QSize s : { QSize(640, 480), QSize(1200, 800), QSize(800, 600), QSize(1000, 700) }) {
                        win.resize(s);
                        settle();
                        win.repaint();
                    }
                });
                step(tag + u"menu"_s, [this] {
                    QMenu m;
                    for (int i = 0; i < 12; ++i)
                        m.addAction(QApplication::style()->standardIcon(QStyle::SP_DirIcon), u"entry %1"_s.arg(i));
                    QTimer::singleShot(150, &m, &QMenu::close);
                    m.exec(win.mapToGlobal(QPoint(60, 60)));
                });
                step(tag + u"dialogs"_s, [this] {
                    QMessageBox mb(QMessageBox::Information, u"qtrt-tour"_s, u"a message box"_s,
                                   QMessageBox::Ok | QMessageBox::Cancel, &win);
                    QTimer::singleShot(150, &mb, &QDialog::accept);
                    mb.exec();
                    QInputDialog in(&win);
                    in.setLabelText(u"value"_s);
                    in.setTextValue(u"text"_s);
                    QTimer::singleShot(150, &in, &QDialog::accept);
                    in.exec();
                    QColorDialog cd(Qt::magenta, &win);
                    cd.setOption(QColorDialog::DontUseNativeDialog);
                    QTimer::singleShot(200, &cd, &QDialog::accept);
                    cd.exec();
                    QFontDialog fd(&win);
                    fd.setOption(QFontDialog::DontUseNativeDialog);
                    QTimer::singleShot(250, &fd, &QDialog::accept);
                    fd.exec();
                });
                if (style == u"Fusion"_s)
                    step(tag + u"default palette"_s, [] { QApplication::setPalette(QPalette()); });
            }
        }
    }

    void writeLog(const QString &line)
    {
        log.write((line + u"\r\n"_s).toUtf8());
        log.flush();
    }

    void run(int index)
    {
        if (index >= steps.size()) {
            writeLog(u"total %1 ms, %2 steps"_s.arg(total.elapsed()).arg(steps.size()));
            QCoreApplication::quit();
            return;
        }
        // flushed before the step runs, so after a crash the log's last line names the step
        writeLog(u"begin %1"_s.arg(steps[index].first));
        QElapsedTimer t;
        t.start();
        steps[index].second();
        settle();
        writeLog(u"%1 ms  %2"_s.arg(t.elapsed(), 6).arg(steps[index].first));
        QTimer::singleShot(0, [this, index] { run(index + 1); });
    }
};

} // namespace

int main(int argc, char **argv)
{
    qtrtcrashlog::install(qtrtcrashlog::eventsPath(L"qtrt-tour-events.txt").c_str());
    QApplication app(argc, argv);
    QCommandLineParser cl;
    QCommandLineOption roundsOpt(u"rounds"_s, u"tour rounds"_s, u"n"_s, u"3"_s);
    QCommandLineOption logOpt(u"log"_s, u"log file"_s, u"file"_s);
    cl.addOptions({ roundsOpt, logOpt });
    cl.process(app);
    Tour tour;
    tour.log.setFileName(cl.isSet(logOpt) ? cl.value(logOpt)
                                          : QCoreApplication::applicationDirPath() + u"/qtrt-tour-log.txt"_s);
    if (!tour.log.open(QIODevice::WriteOnly | QIODevice::Text))
        tour.log.setFileName(QString());
    tour.writeLog(u"qtrt-tour %1, %2"_s.arg(QString::fromLatin1(QLibraryInfo::build()),
                                           QSysInfo::prettyProductName()));
    tour.writeLog(u"phase build"_s);
    tour.build();
    tour.writeLog(u"phase plan"_s);
    tour.plan(qMax(1, cl.value(roundsOpt).toInt()));
    tour.writeLog(u"phase show, %1 steps"_s.arg(tour.steps.size()));
    tour.win.show();
    tour.total.start();
    QTimer::singleShot(300, [&tour] { tour.run(0); });
    const int rc = app.exec();
    qtrtcrashlog::finish(rc);
    return rc;
}
