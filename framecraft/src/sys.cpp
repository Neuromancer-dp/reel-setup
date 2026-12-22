#include "sys.h"
#include "desk.h"
#include "entry.h"
#include "ops.h"
#include <QBuffer>
#include <QClipboard>
#include <QDateTime>
#include <QDir>
#include <QDrag>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImageReader>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <QMimeData>
#include <QPainter>
#include <QPixmap>
#include <QProcess>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QStringDecoder>
#include <sys/stat.h>
#include <unistd.h>

Sys::Sys(QObject *parent) : QObject(parent) {
    m_pool.setMaxThreadCount(3); m_pool.setExpiryTimeout(8000);
    connect(qApp->clipboard(), &QClipboard::dataChanged, this, [this] { if (!qApp->clipboard()->ownsClipboard()) m_cut.clear(); emit clipChanged(); });
}
Sys::~Sys() { ++m_measure; m_pool.clear(); m_pool.waitForDone(); }
QString Sys::home() const { return QDir::homePath(); }
bool Sys::niri() const { return qEnvironmentVariable("XDG_CURRENT_DESKTOP") == "niri"; }
QString Sys::trashPath() const { return trashDir() + "/files"; }
QVariantList Sys::places() const {
    QVariantList l{ QVariantMap{ { "name", "Home" }, { "path", home() }, { "icon", "home" } } };
    const struct { QStandardPaths::StandardLocation at; const char *icon; } p[] = { { QStandardPaths::DesktopLocation, "monitor" }, { QStandardPaths::DocumentsLocation, "doc" }, { QStandardPaths::DownloadLocation, "download" }, { QStandardPaths::PicturesLocation, "pictures" }, { QStandardPaths::MusicLocation, "music" }, { QStandardPaths::MoviesLocation, "movie" } };
    for (const auto &x : p) { const QString d = QStandardPaths::writableLocation(x.at); if (d != home() && QFileInfo(d).isDir()) l << QVariantMap{ { "name", d.section('/', -1) }, { "path", d }, { "icon", x.icon } }; }
    return l;
}

static QMimeData *pack(const QStringList &paths, bool cut) {
    auto *m = new QMimeData; QList<QUrl> u; QByteArray g = cut ? "cut" : "copy";
    for (const QString &p : paths) { u << QUrl::fromLocalFile(p); g += '\n' + u.last().toEncoded(); }
    m->setUrls(u); m->setText(paths.join('\n')); m->setData("x-special/gnome-copied-files", g); m->setData("application/x-kde-cutselection", cut ? "1" : "0");
    return m;
}
void Sys::put(const QStringList &p, bool cut) { if (p.isEmpty()) return; m_cut = cut ? p : QStringList(); qApp->clipboard()->setMimeData(pack(p, cut)); emit clipChanged(); }
void Sys::putText(const QString &t) { m_cut.clear(); qApp->clipboard()->setText(t); }
bool Sys::canPaste() const { const QMimeData *m = qApp->clipboard()->mimeData(); return m && (m->hasUrls() || m->hasImage()); }
QVariantMap Sys::clip() const {
    const QMimeData *m = qApp->clipboard()->mimeData(); if (!m || !m->hasUrls()) return {};
    return { { "paths", local(m->urls()) }, { "cut", m->data("x-special/gnome-copied-files").startsWith("cut") || m->data("application/x-kde-cutselection") == "1" } };
}
QString Sys::pastePicture(const QString &dir) {
    const QMimeData *m = qApp->clipboard()->mimeData(); if (!m || m->hasUrls() || !m->hasImage()) return {};
    const QImage i = qvariant_cast<QImage>(m->imageData()); if (i.isNull()) return {};
    const QString p = Ops().newFile(dir, "Pasted picture.png");
    if (p.isEmpty() || !i.save(p, "PNG")) { if (!p.isEmpty()) QFile::remove(p); emit say("Couldn't save the picture here", true); return {}; }
    return p;
}
void Sys::drag(QObject *from, const QStringList &paths, const QImage &pic) {
    if (paths.isEmpty() || m_dragging) return;
    auto *d = new QDrag(from); d->setMimeData(pack(paths, false));
    QPixmap px(120, 96); px.fill(Qt::transparent);
    { QPainter q(&px); q.setRenderHint(QPainter::Antialiasing); q.setRenderHint(QPainter::SmoothPixmapTransform);
      if (!pic.isNull()) q.drawImage(QPoint(12, 12), pic.scaled(76, 76, Qt::KeepAspectRatio, Qt::SmoothTransformation));
      if (paths.size() > 1) { const QString n = QString::number(paths.size()); QFont f("Google Sans Flex"); f.setPixelSize(13); f.setBold(true); q.setFont(f); const int w = qMax(24, q.fontMetrics().horizontalAdvance(n) + 14); q.setBrush(m_badge); q.setPen(Qt::NoPen); q.drawRoundedRect(76, 2, w, 24, 12, 12); q.setPen(m_badgeInk); q.drawText(QRect(76, 2, w, 24), Qt::AlignCenter, n); } }
    d->setPixmap(px); d->setHotSpot({ 14, 14 });
    m_dragging = true; emit draggingChanged();
    d->exec(Qt::CopyAction | Qt::MoveAction | Qt::LinkAction, Qt::CopyAction);       // whoever receives it does the work
    m_dragging = false; emit draggingChanged();
}
QStringList Sys::local(const QList<QUrl> &u) const { QStringList l; for (const QUrl &x : u) if (x.isLocalFile()) { QString p = QDir::cleanPath(x.toLocalFile()); if (p != "/") l << p; } return l; }
bool Sys::sameDrive(const QString &a, const QString &b) const { struct stat x, y; return !lstat(QFile::encodeName(a).constData(), &x) && !stat(QFile::encodeName(b).constData(), &y) && x.st_dev == y.st_dev; }
bool Sys::isDir(const QString &p) const { return QFileInfo(p).isDir(); }
bool Sys::exists(const QString &p) const { return QFileInfo::exists(p); }
bool Sys::canWrite(const QString &p) const { return !access(QFile::encodeName(p).constData(), W_OK); }
QString Sys::clean(const QString &t0, const QString &from) const {
    QString t = t0.trimmed(); if (t.startsWith("file://")) t = QUrl(t).toLocalFile();
    if (t == "~" || t.startsWith("~/")) t = home() + t.mid(1); else if (!t.startsWith('/')) t = (from.contains("://") ? home() : from) + '/' + t;
    return QDir::cleanPath(t);
}
QStringList Sys::complete(const QString &t) const {
    const QString full = t == "~" ? home() + "/" : t.startsWith("~/") ? home() + t.mid(1) : t; if (!full.startsWith('/')) return {};
    const QString dir = full.section('/', 0, -2) + '/', stem = full.section('/', -1); QStringList out;
    const QStringList names = QDir(dir).entryList(QDir::Dirs | QDir::NoDotAndDotDot | (stem.startsWith('.') ? QDir::Hidden : QDir::Filter(0)), QDir::Name | QDir::IgnoreCase);
    for (const QString &n : names) if (n.startsWith(stem, Qt::CaseInsensitive)) { out << dir + n; if (out.size() == 8) break; }
    return out;
}
QString Sys::freeSpace(const QString &p) const { const QStorageInfo s(p.contains("://") ? home() : p); return s.isValid() ? ::sizeText(s.bytesAvailable()) + " free" : QString(); }
QString Sys::sizeText(double b) const { return ::sizeText(qint64(b)); }

static QByteArray ask(const QString &c, const QStringList &a) { QProcess p; p.setStandardInputFile(QProcess::nullDevice()); p.setStandardErrorFile(QProcess::nullDevice()); p.start(c, a); if (!p.waitForFinished(5000)) { p.kill(); p.waitForFinished(500); return {}; } return p.readAllStandardOutput(); }
static QString clock(double s) { const int t = qRound(s); return t >= 3600 ? QString("%1:%2:%3").arg(t / 3600).arg(t / 60 % 60, 2, 10, QChar('0')).arg(t % 60, 2, 10, QChar('0')) : QString("%1:%2").arg(t / 60).arg(t % 60, 2, 10, QChar('0')); }
void Sys::peek(const QString &path) {
    const int turn = ++m_peek;
    m_pool.start([this, path, turn] {
        if (turn != m_peek) return;
        Entry e; if (!readEntry(path, e)) return;
        QVariantMap m{ { "kind", e.kind }, { "dir", e.dir }, { "bytes", double(e.size) } }; QVariantList rows;
        auto row = [&](const QString &k, const QString &v) { if (!v.isEmpty()) rows << QVariantMap{ { "k", k }, { "v", v } }; };
        const QFileInfo f(path);
        if (e.dir) { const auto l = listDir(path, nullptr); int d = 0; for (const Entry &x : l) d += x.dir; m["items"] = l.size(); row("Inside", l.isEmpty() ? "Empty" : QString("%1 folder%2, %3 file%4").arg(d).arg(d == 1 ? "" : "s").arg(l.size() - d).arg(l.size() - d == 1 ? "" : "s")); }
        else row("Size", ::sizeText(e.size));
        if (e.kind == "image") { QImageReader r(path); r.setDecideFormatFromContent(true); r.setAutoTransform(true); QSize s = r.size(); if (r.transformation() & QImageIOHandler::TransformationRotate90) s.transpose(); if (s.isValid()) row("Dimensions", QString("%1 × %2").arg(s.width()).arg(s.height())); }
        else if (e.kind == "video" || e.kind == "audio") {
            const QJsonObject o = QJsonDocument::fromJson(ask("ffprobe", { "-v", "error", "-of", "json", "-show_entries", "format=duration:format_tags=title,artist,album:stream=codec_type,codec_name,width,height", "-i", "file:" + path })).object(), fm = o["format"].toObject(), tg = fm["tags"].toObject();
            const double s = fm["duration"].toString().toDouble(); if (s > 0) row("Length", clock(s));
            for (const auto &x : o["streams"].toArray()) if (const auto st = x.toObject(); e.kind == "video" && st["codec_type"] == "video") { row("Picture", QString("%1 × %2, %3").arg(st["width"].toInt()).arg(st["height"].toInt()).arg(st["codec_name"].toString())); break; }
            auto tag = [&](const char *k) { const QString v = tg[k].toString(); return v.isEmpty() ? tg[QString(k).toUpper()].toString() : v; };
            row("Title", tag("title")); row("Artist", tag("artist")); row("Album", tag("album"));
        } else if (e.kind == "pdf") for (const QByteArray &l : ask("pdfinfo", { "--", path }).split('\n')) { if (l.startsWith("Pages:")) row("Pages", QString::fromUtf8(l.mid(6)).trimmed()); else if (l.startsWith("Title:")) row("Title", QString::fromUtf8(l.mid(6)).trimmed()); }
        row("Changed", QDateTime::fromSecsSinceEpoch(e.mtime).toString("d MMM yyyy, HH:mm"));
        if (f.birthTime().isValid()) row("Created", f.birthTime().toString("d MMM yyyy, HH:mm"));
        if (e.link) row("Links to", f.symLinkTarget());
        struct stat st; QString who = f.owner(); if (!stat(QFile::encodeName(path).constData(), &st)) { static const char *b = "rwxrwxrwx"; QString p; for (int i = 0; i < 9; ++i) p += st.st_mode & (0400 >> i) ? QChar(b[i]) : QChar('-'); m["perm"] = who + ", " + p; m["runs"] = bool(st.st_mode & S_IXUSR); }
        m["type"] = Desk::typeOf(path); m["rows"] = rows;
        if (!e.dir && e.size < 200LL * 1000 * 1000 && (e.kind == "text" || e.kind == "code" || e.kind == "file" || e.kind == "exec" || e.ext == "csv" || e.ext == "tsv") && S_ISREG(st.st_mode)) {
            QFile x(path); if (x.open(QIODevice::ReadOnly)) { const QByteArray d = x.read(65536); if (!d.contains('\0')) { QStringDecoder u(QStringDecoder::Utf8); QString t = u(d); if (u.hasError() && d.size() < 65536) t = QString::fromLatin1(d); m["text"] = t.replace('\t', "    "); m["more"] = e.size > 65536; } }
        }
        QMetaObject::invokeMethod(this, [this, path, m] { emit peeked(path, m); }, Qt::QueuedConnection);
    });
}
void Sys::measure(const QStringList &paths) {
    const int turn = ++m_measure;
    m_pool.start([this, paths, turn] {
        double bytes = 0; int files = 0, dirs = 0; qint64 last = QDateTime::currentMSecsSinceEpoch();
        auto tell = [&](bool done) { QMetaObject::invokeMethod(this, [=, this] { if (turn == m_measure) emit measured(paths, bytes, files, dirs, done); }, Qt::QueuedConnection); };
        QStringList todo = paths;
        while (!todo.isEmpty()) {
            if (turn != m_measure) return;
            const QString p = todo.takeLast(); struct stat s; if (lstat(QFile::encodeName(p).constData(), &s)) continue;
            if (S_ISDIR(s.st_mode)) { ++dirs; for (const QString &n : QDir(p).entryList(QDir::AllEntries | QDir::Hidden | QDir::System | QDir::NoDotAndDotDot, QDir::Unsorted)) todo << p + '/' + n; } else { ++files; bytes += s.st_size; }
            const qint64 now = QDateTime::currentMSecsSinceEpoch(); if (now - last > 200) { last = now; tell(false); }
        }
        tell(true);
    });
}
void Sys::terminal(const QString &dir) { const QString t = home() + "/.config/quickshell/reel/scripts/term.sh"; if (!QProcess::startDetached(niri() && QFile::exists(t) ? t : QStringLiteral("kitty"), { "--directory", dir }, dir)) emit say("Couldn't open a terminal", true); }
void Sys::execute(const QString &p) { if (!QProcess::startDetached(p, {}, p.section('/', 0, -2))) emit say("It couldn't be started", true); }
QString Sys::makeRunnable(const QString &p, bool on) { struct stat s; const QByteArray f = QFile::encodeName(p); if (stat(f.constData(), &s) || chmod(f.constData(), on ? (s.st_mode & 07777) | ((s.st_mode & 0444) >> 2) : s.st_mode & 07777 & ~0111)) return QStringLiteral("You can't change that file"); return {}; }
void Sys::wallpaper(const QString &p) { QProcess::startDetached("qs", { "-c", "reel", "ipc", "call", "ui", "wallpaper", p }); }
void Sys::findPhones() {
    m_pool.start([this] {
        QVariantList l;
        if (!ask("pidof", { "kdeconnectd" }).trimmed().isEmpty()) for (const QByteArray &x : ask("kdeconnect-cli", { "-a", "--id-name-only" }).split('\n')) { const int s = x.indexOf(' '); if (s > 0) l << QVariantMap{ { "id", QString::fromUtf8(x.left(s)) }, { "name", QString::fromUtf8(x.mid(s + 1)) } }; }
        QMetaObject::invokeMethod(this, [this, l] { if (l != m_phones) { m_phones = l; emit phonesChanged(); } }, Qt::QueuedConnection);
    });
}
void Sys::toPhone(const QString &id, const QStringList &paths) {
    int n = 0; for (const QString &p : paths) if (!isDir(p)) { ++n; QProcess::startDetached("kdeconnect-cli", { "-d", id, "--share", QUrl::fromLocalFile(p).toString(QUrl::FullyEncoded) }); }
    emit say(n ? QString("Sending %1 to your phone").arg(n == 1 ? "it" : QString("%1 files").arg(n)) : QStringLiteral("Folders can't be sent, compress it first"), !n);
}
int Sys::modifiers() const { return int(QGuiApplication::queryKeyboardModifiers()); }
void Sys::newWindow(const QString &p) { QProcess::startDetached(QCoreApplication::applicationFilePath(), p.isEmpty() ? QStringList() : QStringList{ p }); }
QString Sys::kind(const QString &p) const { return kindOf(p.section('/', -1), isDir(p)); }
// in the background, so a phone or network drive that has gone away can't freeze the window
void Sys::weigh(const QStringList &drives) {
    if (m_weighing) return;
    m_weighing = true;
    m_pool.start([this, drives] {
        QVariantMap m;
        for (const QString &d : drives) { const QStorageInfo s(d); if (s.isValid() && s.bytesTotal() > 0) m[d] = QVariantMap{ { "total", double(s.bytesTotal()) }, { "free", double(s.bytesAvailable()) }, { "used", double(s.bytesTotal() - s.bytesFree()) } }; }
        QMetaObject::invokeMethod(this, [this, m] { m_weighing = false; if (m != m_space) { m_space = m; emit spaceChanged(); } }, Qt::QueuedConnection);
    });
}
