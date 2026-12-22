#include "pdfdoc.h"
#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QFontDatabase>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPainter>
#include <QPainterPath>
#include <QPointer>
#include <QQuickWindow>
#include <QSGSimpleTextureNode>
#include <QStandardPaths>
#include <QTimer>
#include <QtConcurrent>
#include <cmath>

static QString helper() {
    const QString here = QCoreApplication::applicationDirPath();
    for (const QString &p : { here + "/frame-pdf", here + "/../lib/framecraft/frame-pdf" }) if (QFileInfo(p).isExecutable()) return QFileInfo(p).canonicalFilePath();
    return {};
}
static QJsonArray ints(const QVariantList &l) { QJsonArray a; for (const QVariant &v : l) a << v.toInt(); return a; }

PdfDoc::PdfDoc(QObject *parent) : QObject(parent), m_e(std::make_shared<Engine>()) { m_cache.setMaxCost(160 * 1024); }
PdfDoc::~PdfDoc() { ++m_findId; for (QProcess *p : std::as_const(m_procs)) { p->disconnect(); p->kill(); p->waitForFinished(500); delete p; } }
QString PdfDoc::name() const { return QFileInfo(m_path).fileName(); }
QVariantList PdfDoc::sizes() const { QVariantList l; for (const QSizeF &s : m_sizes) l << QVariant::fromValue(s); return l; }
bool PdfDoc::writable() const { const QFileInfo f(m_path); return f.isWritable() && QFileInfo(f.absolutePath()).isWritable(); }

bool PdfDoc::open(const QString &path) {
    m_path = path; m_error.clear(); m_cache.clear(); m_pageRev.clear(); ++m_allRev; m_hist = { 0 }; m_pos = 0; m_saved = 0;
    const Engine::Opened r = m_e->open(path, {});
    m_locked = r == Engine::NeedsPassword; m_ready = r == Engine::Ok;
    if (r == Engine::Failed) { m_error = m_e->error.isEmpty() ? "It isn't a PDF that can be read" : m_e->error; emit failed(m_error); }
    m_sizes = m_e->sizes(); m_waiting = m_ready ? m_e->waitingBlackOuts() : 0; ++m_rev;
    emit opened(); emit changed(-1);
    return m_ready;
}
void PdfDoc::release() {
    ++m_findId; cancelJobs(); m_cache.clear(); m_e = std::make_shared<Engine>(); m_ready = m_locked = false; m_sizes.clear(); m_found = {}; m_path.clear(); m_password.clear();
    ++m_rev; ++m_allRev; emit opened(); emit changed(-1); emit foundChanged();
}
bool PdfDoc::unlock(const QString &pw) {
    if (m_e->open(m_path, pw) != Engine::Ok) return false;
    m_password = pw; m_locked = false; m_ready = true; m_sizes = m_e->sizes(); ++m_rev; ++m_allRev;
    emit opened(); emit changed(-1); return true;
}

// After each change: remember it for undo, and tell the pages to draw again
bool PdfDoc::step(int page, bool ok, bool moved) {
    if (!ok) { m_error = m_e->error; emit failed(m_error); return false; }
    m_hist.resize(m_pos + 1); m_hist << ++m_next; ++m_pos;
    if (moved || page < 0) { ++m_allRev; m_sizes = m_e->sizes(); } else ++m_pageRev[page];
    m_waiting = m_e->waitingBlackOuts(); ++m_rev; emit changed(moved ? -1 : page);
    return true;
}
bool PdfDoc::markText(int p, qreal ax, qreal ay, qreal bx, qreal by, int kind, const QColor &c) { return step(p, m_e->markText(p, { ax, ay }, { bx, by }, kind, c)); }
int PdfDoc::addText(int p, qreal x, qreal y, qreal w, qreal h, const QString &t, qreal size, const QColor &c) { const int i = m_e->addText(p, { x, y, w, h }, t, size, c); step(p, i >= 0); return i; }
int PdfDoc::addImage(int p, qreal x, qreal y, qreal w, qreal h, const QString &file) { const int i = m_e->addImage(p, { x, y, w, h }, file); step(p, i >= 0); return i; }
int PdfDoc::addInk(int p, const QVariantList &s, const QColor &c, qreal width) { const int i = m_e->addInk(p, s, c, width); step(p, i >= 0); return i; }
int PdfDoc::addNote(int p, qreal x, qreal y, const QString &t) { const int i = m_e->addNote(p, { x, y }, t); step(p, i >= 0); return i; }
int PdfDoc::addBox(int p, qreal x, qreal y, qreal w, qreal h, int kind, const QColor &c, qreal width) { const int i = m_e->addBox(p, { x, y, w, h }, kind, c, width); step(p, i >= 0); return i; }
bool PdfDoc::moveMark(int p, int i, qreal x, qreal y, qreal w, qreal h) { return step(p, m_e->moveMark(p, i, { x, y, w, h })); }
bool PdfDoc::removeMark(int p, int i) { return step(p, m_e->removeMark(p, i)); }
bool PdfDoc::setMark(int p, int i, const QString &t, qreal size, const QColor &c) { return step(p, m_e->setMark(p, i, t, size, c)); }
bool PdfDoc::blackOut() { int n = 0; return step(-1, m_e->blackOut(&n), true); }
bool PdfDoc::editLine(int p, int line, const QString &now) { return step(p, m_e->editLine(p, line, now)); }
// when the words can't be changed in place: white over the old line, the new words on top, as one step
bool PdfDoc::coverLine(int p, const QVariantMap &l, const QString &now) {
    const QRectF r(l["x"].toDouble(), l["y"].toDouble(), l["w"].toDouble(), l["h"].toDouble());
    const qreal size = l["size"].toDouble(); const QColor c = l["color"].value<QColor>();
    Engine *e = m_e.get();
    const bool ok = e->change("Retype", [&] {
        if (e->addBox(p, r.adjusted(-1, -0.5, 1, 0.5), 0, Qt::white, 0) < 0 || e->addText(p, { r.x() - 2, r.y() - size * 0.12, qMax(r.width(), size * now.size() * 0.62) + 8, r.height() }, now, size, c) < 0)
            fz_throw(e->m_ctx, FZ_ERROR_GENERIC, "%s", e->error.toUtf8().constData());
    });
    return step(p, ok);
}
bool PdfDoc::setField(int p, int i, const QString &v) { return step(p, m_e->setField(p, i, v)); }
bool PdfDoc::rotate(const QVariantList &pages, int by) { QList<int> l; for (const QVariant &v : pages) l << v.toInt(); return step(-1, m_e->rotate(l, by), true); }
bool PdfDoc::removePages(const QVariantList &pages) { QList<int> l; for (const QVariant &v : pages) l << v.toInt(); return step(-1, m_e->removePages(l), true); }
bool PdfDoc::movePage(int from, int to) { return step(-1, m_e->movePage(from, to), true); }
bool PdfDoc::addBlank(int at) { return step(-1, m_e->addBlank(at), true); }
int PdfDoc::insertFile(int at, const QString &file) { int n = 0; return step(-1, m_e->insertFile(at, file, &n), true) ? n : 0; }
bool PdfDoc::undo() {
    if (!canUndo() || !m_e->undo()) return false;
    --m_pos; ++m_allRev; m_sizes = m_e->sizes(); m_waiting = m_e->waitingBlackOuts(); ++m_rev; emit changed(-1); return true;
}
bool PdfDoc::redo() {
    if (!canRedo() || !m_e->redo()) return false;
    ++m_pos; ++m_allRev; m_sizes = m_e->sizes(); m_waiting = m_e->waitingBlackOuts(); ++m_rev; emit changed(-1); return true;
}

QImage PdfDoc::cached(int page, int width) { const QImage *i = m_cache.object(QString("%1/%2/%3").arg(page).arg(pageRev(page)).arg(width)); return i ? *i : QImage(); }
void PdfDoc::keep(int page, int width, const QImage &i) { m_cache.insert(QString("%1/%2/%3").arg(page).arg(pageRev(page)).arg(width), new QImage(i), qMax<qsizetype>(1, i.sizeInBytes() / 1024)); }

void PdfDoc::find(const QString &text) {
    const int id = ++m_findId; m_found = {}; m_searching = !text.trimmed().isEmpty(); emit foundChanged();
    if (!m_searching) return;
    QPointer<PdfDoc> me(this); auto e = m_e; bool first = true;
    (void)QtConcurrent::run([=]() mutable {
        e->find(text, [&](int page, const QVariantList &hits) {
            if (!me || me->m_findId != id) return false;
            if (!hits.isEmpty()) QMetaObject::invokeMethod(me, [me, id, hits, page, first] { if (!me || me->m_findId != id) return; me->m_found += hits; emit me->foundChanged(); if (first) emit me->foundOn(page); }, Qt::QueuedConnection);
            if (!hits.isEmpty()) first = false;
            return true;
        });
        QMetaObject::invokeMethod(me, [me, id] { if (me && me->m_findId == id) { me->m_searching = false; emit me->foundChanged(); } }, Qt::QueuedConnection);
    });
}

// ---- saving and exports
QString PdfDoc::freeName(const QString &dir, const QString &base, const QString &ext) const {
    QString p = dir + "/" + base + ext; for (int i = 2; QFileInfo::exists(p); ++i) p = QString("%1/%2 (%3)%4").arg(dir, base).arg(i).arg(ext);
    return p;
}
void PdfDoc::run(const QString &title, const QJsonObject &task, const std::function<void(bool, const QString &)> &after) {
    const QString h = helper();
    if (h.isEmpty()) { after(false, "The PDF helper program is missing, reinstall Framecraft"); return; }
    const int id = ++m_jobId; auto *p = new QProcess; m_procs[id] = p;
    m_jobs << QVariantMap{ { "id", id }, { "title", title }, { "progress", -1.0 } }; emit jobsChanged();
    auto msg = std::make_shared<QString>(); auto ok = std::make_shared<bool>(false);
    connect(p, &QProcess::readyReadStandardOutput, this, [this, p, id, msg, ok] {
        while (p->canReadLine()) {
            const QString l = QString::fromUtf8(p->readLine()).trimmed();
            if (l.startsWith("progress ")) { for (QVariant &j : m_jobs) { QVariantMap m = j.toMap(); if (m["id"] == id) { m["progress"] = l.mid(9).toDouble(); j = m; } } emit jobsChanged(); }
            else if (l == "ok") *ok = true;
            else if (l.startsWith("error ")) *msg = l.mid(6);
        }
    });
    connect(p, &QProcess::finished, this, [this, p, id, msg, ok, after](int code, QProcess::ExitStatus st) {
        p->readAllStandardOutput();
        m_procs.remove(id); p->deleteLater();
        for (int i = 0; i < m_jobs.size(); ++i) if (m_jobs[i].toMap()["id"] == id) m_jobs.removeAt(i);
        emit jobsChanged();
        const bool good = *ok && code == 0 && st == QProcess::NormalExit;
        after(good, good ? QString() : !msg->isEmpty() ? *msg : st == QProcess::CrashExit ? "The PDF library tripped over this file" : "It stopped before it was done");
    });
    p->setProcessChannelMode(QProcess::SeparateChannels);
    p->start(h, {});
    p->write(QJsonDocument(task).toJson(QJsonDocument::Compact) + "\n"); p->closeWriteChannel();
}
void PdfDoc::cancelJobs() { for (QProcess *p : std::as_const(m_procs)) p->kill(); }

void PdfDoc::save() {
    const QFileInfo f(m_path); const QString tmp = f.absolutePath() + "/." + f.completeBaseName() + ".saving.pdf";
    if (!m_e->snapshot(tmp)) { emit done("save", m_path, false, m_e->error); return; }
    const int at = m_hist.value(m_pos); const QString out = tmp + ".new";
    run("Saving " + f.fileName(), { { "op", "write" }, { "from", tmp }, { "to", out }, { "password", m_password } }, [=, this](bool ok, const QString &why) {
        QFile::remove(tmp);
        if (ok) {
            // the old version goes to the trash, so a save can always be taken back
            QString trashed;
            if (!QFile::moveToTrash(m_path, &trashed)) { const QString old = m_path + ".old"; QFile::remove(old); if (!QFile::rename(m_path, old)) { QFile::remove(out); emit done("save", m_path, false, "The old file couldn't be moved out of the way"); return; } QFile::rename(out, m_path); QFile::remove(old); }
            else if (!QFile::rename(out, m_path)) { QFile::rename(trashed, m_path); QFile::remove(out); emit done("save", m_path, false, "It couldn't be written there"); return; }
            m_saved = at; ++m_rev; emit changed(-2);
        } else QFile::remove(out);
        emit done("save", m_path, ok, why);
    });
}
void PdfDoc::saveAs(const QString &to, bool keepOpen) {
    const QString tmp = QFileInfo(to).absolutePath() + "/." + QFileInfo(to).fileName() + ".saving";
    if (!m_e->snapshot(tmp)) { emit done("copy", to, false, m_e->error); return; }
    const int at = m_hist.value(m_pos);
    run("Saving " + QFileInfo(to).fileName(), { { "op", "write" }, { "from", tmp }, { "to", to }, { "password", m_password } }, [=, this](bool ok, const QString &why) {
        QFile::remove(tmp);
        if (ok && keepOpen) { m_path = to; m_saved = at; emit opened(); ++m_rev; emit changed(-2); }
        emit done("copy", to, ok, why);
    });
}
void PdfDoc::exportTo(const QString &to, const QString &format, const QVariantMap &o) {
    const QString tmp = QDir::tempPath() + QString("/framecraft-export-%1-%2.pdf").arg(QCoreApplication::applicationPid()).arg(m_jobId + 1);
    if (!m_e->snapshot(tmp)) { emit done(format, to, false, m_e->error); return; }
    QJsonObject t{ { "op", format }, { "from", tmp }, { "to", to }, { "bake", o.value("bake").toBool() }, { "password", o.value("password").toString() }, { "pages", ints(o.value("pages").toList()) }, { "dpi", o.value("dpi", 150).toInt() }, { "language", o.value("language", "eng").toString() } };
    const QStringList titles{ "pdf", "Saving a copy", "smaller", "Making it smaller", "pdfa", "Making a PDF/A copy", "ocr", "Reading the pages", "png", "Saving pictures", "jpg", "Saving pictures", "svg", "Saving drawings", "text", "Saving the text", "markdown", "Saving as Markdown", "html", "Saving as a web page", "docx", "Saving as a Word file" };
    const int k = titles.indexOf(format);
    run(k >= 0 ? titles[k + 1] : "Exporting", t, [=, this](bool ok, const QString &why) { QFile::remove(tmp); if (!ok) { QFile::remove(to); QFile::remove(to + ".part"); } emit done(format, to, ok, why); });
}

// ---- one page on screen
PdfPage::PdfPage(QQuickItem *parent) : QQuickItem(parent) {
    setFlag(ItemHasContents);
    m_timer = new QTimer(this); m_timer->setSingleShot(true); m_timer->setInterval(30);
    connect(m_timer, &QTimer::timeout, this, &PdfPage::draw);
    connect(this, &PdfPage::docChanged, this, [this] {
        disconnect(m_conn);
        if (m_doc) m_conn = connect(m_doc, &PdfDoc::changed, this, [this](int p) { if (p == -1 || p == m_page) later(); });
        later();
    });
    connect(this, &PdfPage::pageChanged, this, [this] { m_img = {}; m_part = {}; m_newImg = m_newPart = true; update(); emit drawnChanged(); later(); });
    connect(this, &PdfPage::viewChanged, this, &PdfPage::later);
}
PdfPage::~PdfPage() { if (m_stop) *m_stop = true; }
void PdfPage::geometryChange(const QRectF &n, const QRectF &o) { QQuickItem::geometryChange(n, o); if (n.size() != o.size()) { update(); later(); } }
void PdfPage::itemChange(ItemChange c, const ItemChangeData &d) { QQuickItem::itemChange(c, d); if (c == ItemSceneChange || c == ItemDevicePixelRatioHasChanged || c == ItemVisibleHasChanged) later(); }
void PdfPage::later() { m_timer->start(m_img.isNull() ? 0 : 30); }

void PdfPage::draw() {
    if (!m_doc || !m_doc->ready() || m_page < 0 || m_page >= m_doc->pages() || width() < 2 || !window() || !isVisible()) return;
    const qreal dpr = window()->effectiveDevicePixelRatio();
    const QSizeF pt = m_doc->size(m_page);
    const int rev = m_doc->pageRev(m_page);
    // the whole page, up to about 12 million pixels; more than that only for the part in view
    const qreal want = width() * dpr / pt.width(), cap = std::sqrt(12e6 / (pt.width() * pt.height()));
    const qreal scale = qMin(want, cap); const int w = qRound(pt.width() * scale);
    const bool partNeeded = want > cap * 1.05 && !m_view.isEmpty();
    QRectF part; if (partNeeded) part = QRectF(m_view.topLeft() * dpr, m_view.size() * dpr).adjusted(-64, -64, 64, 64).intersected(QRectF(0, 0, width() * dpr, height() * dpr));
    const bool fullOk = !m_img.isNull() && m_imgRev == rev && m_img.width() == w;
    const bool partOk = !partNeeded || (!m_part.isNull() && m_imgRev == rev && m_partRect.contains(QRectF(m_view.topLeft() * dpr, m_view.size() * dpr).intersected(QRectF(0, 0, width() * dpr, height() * dpr))) && qAbs(m_part.devicePixelRatio() - want) < 1e-6);
    if (fullOk && partOk) return;
    if (!fullOk) { const QImage c = m_doc->cached(m_page, w); if (!c.isNull()) { m_img = c; m_imgRev = rev; m_newImg = true; update(); emit drawnChanged(); if (partOk) return; } }
    if (m_stop) *m_stop = true;
    auto stop = m_stop = std::make_shared<std::atomic<bool>>(false);
    auto e = m_doc->engine(); const int page = m_page; const bool marks = m_marks; const bool needFull = m_img.isNull() || m_imgRev != rev || m_img.width() != w;
    QPointer<PdfPage> me(this); QPointer<PdfDoc> doc(m_doc);
    (void)QtConcurrent::run([=] {
        QImage full, piece;
        if (needFull) full = e->render(page, scale, {}, stop.get(), marks);
        if (*stop) return;
        if (partNeeded) { piece = e->render(page, want, part, stop.get(), marks); piece.setDevicePixelRatio(want); }
        if (*stop) return;
        QMetaObject::invokeMethod(me, [=] {
            if (!me || *stop || me->m_page != page) return;
            if (!full.isNull()) { me->m_img = full; me->m_newImg = true; if (doc) doc->keep(page, w, full); }
            if (!piece.isNull()) { me->m_part = piece; me->m_partRect = part; me->m_newPart = true; } else if (!partNeeded) { me->m_part = {}; me->m_newPart = true; }
            me->m_imgRev = rev; me->update(); emit me->drawnChanged();
        }, Qt::QueuedConnection);
    });
}

QSGNode *PdfPage::updatePaintNode(QSGNode *old, UpdatePaintNodeData *) {
    QSGNode *root = old;
    if (!root) { root = new QSGNode; m_fullNode = m_partNode = nullptr; m_newImg = m_newPart = true; }
    auto layer = [&](QSGSimpleTextureNode *&n, const QImage &img, bool front) {
        if (n) { root->removeChildNode(n); delete n; n = nullptr; }
        if (img.isNull()) return;
        n = new QSGSimpleTextureNode; n->setOwnsTexture(true); n->setFiltering(QSGTexture::Linear); n->setTexture(window()->createTextureFromImage(img));
        if (front) root->prependChildNode(n); else root->appendChildNode(n);
    };
    if (m_newImg) { m_newImg = false; layer(m_fullNode, m_img, true); }
    if (m_newPart) { m_newPart = false; layer(m_partNode, m_part, false); }
    const qreal dpr = window() ? window()->effectiveDevicePixelRatio() : 1;
    if (m_fullNode) m_fullNode->setRect(boundingRect());
    // the sharp part only counts while the page is still shown at the size it was drawn for
    if (m_partNode) { const bool fits = m_doc && qAbs(width() * dpr / m_doc->size(m_page).width() - m_part.devicePixelRatio()) < 1e-3; m_partNode->setRect(fits ? QRectF(m_partRect.topLeft() / dpr, m_partRect.size() / dpr) : QRectF()); }
    return root;
}

// ---- signatures
Signatures::Signatures(QObject *parent) : QObject(parent) {
    QDir().mkpath(dir());
    const QString fonts = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/framecraft/fonts";
    for (const QFileInfo &f : QDir(fonts).entryInfoList({ "*.ttf", "*.otf" }, QDir::Files)) QFontDatabase::addApplicationFont(f.filePath());
}
QString Signatures::dir() const { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/framecraft/signatures"; }
QStringList Signatures::fonts() const {
    QStringList out; const QStringList want{ "Dancing Script", "Caveat", "Great Vibes", "Homemade Apple", "Sacramento", "Allura" };
    const QStringList have = QFontDatabase::families();
    for (const QString &f : want) if (have.contains(f)) out << f;
    if (out.isEmpty()) out << QFontDatabase::systemFont(QFontDatabase::GeneralFont).family();
    return out;
}
QVariantList Signatures::list() const {
    QVariantList l;
    for (const QFileInfo &f : QDir(dir()).entryInfoList({ "*.png" }, QDir::Files, QDir::Time)) {
        const QSize s = QImageReader(f.filePath()).size();
        l << QVariantMap{ { "file", f.filePath() }, { "url", QUrl::fromLocalFile(f.filePath()).toString() + "?" + QString::number(f.lastModified().toMSecsSinceEpoch()) }, { "w", s.width() }, { "h", s.height() } };
    }
    return l;
}
QSizeF Signatures::sizeOf(const QString &file) const { return QImageReader(file).size(); }
void Signatures::remove(const QString &file) { if (QFileInfo(file).absolutePath() == dir()) { QFile::moveToTrash(file); emit listChanged(); } }
QString Signatures::store(const QImage &i, const QString &kind) {
    if (i.isNull()) return {};
    const QString p = dir() + "/" + kind + "-" + QDateTime::currentDateTime().toString("yyyyMMdd-hhmmss-zzz") + ".png";
    if (!i.save(p)) return {};
    emit listChanged(); return p;
}
QImage Signatures::trim(const QImage &in, int pad) {
    int x0 = in.width(), y0 = in.height(), x1 = -1, y1 = -1;
    for (int y = 0; y < in.height(); ++y) { const QRgb *l = reinterpret_cast<const QRgb *>(in.constScanLine(y)); for (int x = 0; x < in.width(); ++x) if (qAlpha(l[x]) > 24) { x0 = qMin(x0, x); x1 = qMax(x1, x); y0 = qMin(y0, y); y1 = qMax(y1, y); } }
    if (x1 < 0) return {};
    return in.copy(QRect(QPoint(x0, y0), QPoint(x1, y1)).adjusted(-pad, -pad, pad, pad).intersected(in.rect()));
}
// A photo or scan of ink on paper: the paper (even with shadows across it) becomes see-through, the ink keeps its colour
QImage Signatures::clean(const QImage &src, QColor *inkOut) {
    QImage in = src.convertToFormat(QImage::Format_ARGB32);
    if (in.width() > 2400 || in.height() > 2400) in = in.scaled(2400, 2400, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    const int W = in.width(), H = in.height();
    // already see-through? keep it as it is
    qint64 clear = 0; for (int y = 0; y < H; y += 3) { const QRgb *l = reinterpret_cast<const QRgb *>(in.constScanLine(y)); for (int x = 0; x < W; x += 3) clear += qAlpha(l[x]) < 200; }
    if (clear > qint64(W / 3) * (H / 3) / 20) return trim(in, 6);
    // paper brightness everywhere: a small blurred copy with the ink taken out
    const int sw = qMax(4, W / 24), sh = qMax(4, H / 24);
    QImage bg = in.scaled(sw, sh, Qt::IgnoreAspectRatio, Qt::SmoothTransformation).convertToFormat(QImage::Format_Grayscale8), m = bg;
    for (int k = 0; k < 2; ++k) { for (int y = 0; y < sh; ++y) for (int x = 0; x < sw; ++x) { int v = 0; for (int dy = -1; dy <= 1; ++dy) for (int dx = -1; dx <= 1; ++dx) v = qMax(v, int(bg.constScanLine(qBound(0, y + dy, sh - 1))[qBound(0, x + dx, sw - 1)])); m.scanLine(y)[x] = v; } bg = m; }
    bg = bg.scaled(W, H, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    QList<int> diffs; diffs.reserve(W * H / 4); QVector<float> d(W * H);
    for (int y = 0; y < H; ++y) { const QRgb *l = reinterpret_cast<const QRgb *>(in.constScanLine(y)); const uchar *b = bg.constScanLine(y); for (int x = 0; x < W; ++x) { const float v = qMax(0.f, float(b[x]) - qGray(l[x])); d[y * W + x] = v; if (((x ^ y) & 1) == 0) diffs << int(v); } }
    std::sort(diffs.begin(), diffs.end());
    const float strong = qMax(40, diffs.value(int(diffs.size() * 0.995)));
    double r = 0, g = 0, b = 0, n = 0;
    QImage out(W, H, QImage::Format_ARGB32); out.fill(Qt::transparent);
    auto smooth = [](float e0, float e1, float x) { const float t = qBound(0.f, (x - e0) / (e1 - e0), 1.f); return t * t * (3 - 2 * t); };
    for (int y = 0; y < H; ++y) { const QRgb *l = reinterpret_cast<const QRgb *>(in.constScanLine(y)); for (int x = 0; x < W; ++x) { const float a = smooth(0.18f, 0.6f, d[y * W + x] / strong); if (a > 0.9f) { r += qRed(l[x]); g += qGreen(l[x]); b += qBlue(l[x]); ++n; } reinterpret_cast<QRgb *>(out.scanLine(y))[x] = qRgba(0, 0, 0, int(a * 255)); } }
    QColor ink = n ? QColor(int(r / n), int(g / n), int(b / n)) : QColor(20, 20, 30);
    // darken a little so pencil-grey ink still reads on paper
    ink = QColor::fromHslF(ink.hslHueF() < 0 ? 0 : ink.hslHueF(), ink.hslSaturationF(), qMin(ink.lightnessF(), 0.32));
    for (int y = 0; y < H; ++y) { QRgb *l = reinterpret_cast<QRgb *>(out.scanLine(y)); for (int x = 0; x < W; ++x) l[x] = qRgba(ink.red(), ink.green(), ink.blue(), qAlpha(l[x])); }
    // specks of dust go
    QImage t = trim(out, 8);
    if (inkOut) *inkOut = ink;
    return t;
}
QString Signatures::fromPicture(const QString &file) {
    QImageReader r(file); r.setAutoTransform(true); const QImage i = r.read();
    if (i.isNull()) return {};
    QImage c = clean(i); if (c.isNull()) return {};
    if (c.width() > 1600) c = c.scaledToWidth(1600, Qt::SmoothTransformation);
    return store(c, "picture");
}
QString Signatures::fromStrokes(const QVariantList &strokes, qreal w, qreal h, const QColor &c, qreal width) {
    const qreal k = 3; QImage img(int(w * k), int(h * k), QImage::Format_ARGB32_Premultiplied); img.fill(Qt::transparent);
    QPainter p(&img); p.setRenderHint(QPainter::Antialiasing); p.scale(k, k); p.setPen(QPen(c, width, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
    for (const QVariant &s : strokes) {
        const QVariantList pts = s.toList(); if (pts.size() < 2) continue;
        QPainterPath path(QPointF(pts[0].toDouble(), pts[1].toDouble()));
        if (pts.size() == 2) { p.drawPoint(path.currentPosition()); continue; }
        for (int i = 2; i + 3 < pts.size(); i += 2) { const QPointF a(pts[i].toDouble(), pts[i + 1].toDouble()), b(pts[i + 2].toDouble(), pts[i + 3].toDouble()); path.quadTo(a, (a + b) / 2); }
        path.lineTo(pts[pts.size() - 2].toDouble(), pts.last().toDouble()); p.drawPath(path);
    }
    p.end(); return store(trim(img.convertToFormat(QImage::Format_ARGB32), 10), "drawn");
}
QString Signatures::fromText(const QString &text, const QString &font, const QColor &c) {
    QFont f(font); f.setPixelSize(150); const QFontMetricsF m(f);
    QImage img(int(m.horizontalAdvance(text) + 200), int(m.height() + 120), QImage::Format_ARGB32_Premultiplied); img.fill(Qt::transparent);
    QPainter p(&img); p.setRenderHint(QPainter::Antialiasing); p.setRenderHint(QPainter::TextAntialiasing); p.setFont(f); p.setPen(c); p.drawText(QPointF(100, 60 + m.ascent()), text); p.end();
    return store(trim(img.convertToFormat(QImage::Format_ARGB32), 10), "typed");
}
