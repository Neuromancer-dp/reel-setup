#include "notes.h"
#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTextDocument>

Notes::Notes(QObject *parent) : QObject(parent) {
    m_later.setSingleShot(true); m_later.setInterval(250);
    connect(&m_later, &QTimer::timeout, this, &Notes::scan);
    connect(&m_watch, &QFileSystemWatcher::directoryChanged, &m_later, qOverload<>(&QTimer::start));
    scan();
}
QString Notes::folder() const { return QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation) + "/Notes"; }

static void split(const QString &all, QString &text, QString &pinned) {
    text = all; pinned.clear();
    static const QRegularExpression head(R"(^---\n((?:[a-z]+: .*\n)*)---\n?)");
    const auto m = head.match(all);
    if (!m.hasMatch()) return;
    for (const QString &l : m.captured(1).split('\n')) if (l.startsWith("pinned: ")) pinned = l.mid(8).trimmed();
    text = all.mid(m.capturedLength());
}
static QString titleOf(const QString &text) {
    for (QString l : text.split('\n')) { l = l.trimmed(); l.remove(QRegularExpression(R"(^(#+|[-*]\s*(\[[ x]\])?|>)\s*)")); if (!l.isEmpty()) return l.left(80); }
    return {};
}
void Notes::scan() {
    const QString dir = folder();
    if (QFileInfo::exists(dir) && !m_watch.directories().contains(dir)) m_watch.addPath(dir);
    QVariantList out;
    for (const QFileInfo &f : QDir(dir).entryInfoList({ "*.md" }, QDir::Files, QDir::Time)) {
        QFile file(f.absoluteFilePath()); if (!file.open(QIODevice::ReadOnly)) continue;
        QString text, pinned; split(QString::fromUtf8(file.read(64 * 1024)), text, pinned);
        QString rest = text.section('\n', 1).simplified();
        out << QVariantMap{ { "path", f.absoluteFilePath() }, { "title", titleOf(text).isEmpty() ? "Empty note" : titleOf(text) }, { "preview", rest.left(140) }, { "pinned", pinned }, { "mtime", f.lastModified() } };
    }
    if (out != m_all) { m_all = out; emit changed(); }
}
QString Notes::create(const QString &pinned) {
    Q_UNUSED(pinned)
    QDir().mkpath(folder());
    if (!m_watch.directories().contains(folder())) m_watch.addPath(folder());
    return folder() + "/Note " + QDateTime::currentDateTime().toString("yyyy-MM-dd hh.mm.ss") + ".md";
}
QVariantMap Notes::read(const QString &file) const {
    QFile f(file); QString text, pinned;
    if (f.open(QIODevice::ReadOnly)) split(QString::fromUtf8(f.readAll()), text, pinned);
    return { { "text", text }, { "pinned", pinned } };
}
QString Notes::write(const QString &file, const QString &text, const QString &pinned) {
    if (text.trimmed().isEmpty() && pinned.isEmpty()) { if (QFileInfo::exists(file)) QFile::moveToTrash(file); return file; }   // nothing in it: no file
    // named after its first line, so the folder reads well in Files too
    QString name = titleOf(text); name.replace(QRegularExpression(R"([/\\:*?"<>|\x00-\x1f])"), " "); name = name.simplified().left(60).trimmed();
    QString to = file;
    if (!name.isEmpty() && QFileInfo(file).completeBaseName() != name) {
        to = folder() + "/" + name + ".md";
        for (int i = 2; QFileInfo::exists(to) && QFileInfo(to) != QFileInfo(file); ++i) to = QString("%1/%2 (%3).md").arg(folder(), name).arg(i);
    }
    QDir().mkpath(folder());
    QSaveFile s(to);
    if (!s.open(QIODevice::WriteOnly)) return file;
    if (!pinned.isEmpty()) s.write(("---\npinned: " + pinned + "\n---\n").toUtf8());
    s.write(text.toUtf8());
    if (!s.commit()) return file;
    if (to != file && QFileInfo::exists(file)) QFile::remove(file);
    m_later.start();
    return to;
}
void Notes::remove(const QString &file) { QFile::moveToTrash(file); m_later.start(); }
QVariantList Notes::pinnedTo(const QString &path) const {
    QVariantList out; if (path.isEmpty()) return out;
    for (const QVariant &v : m_all) if (v.toMap()["pinned"].toString() == path) out << v;
    return out;
}
void Notes::open(const QString &file) { QProcess::startDetached(QCoreApplication::applicationFilePath(), { "--note", file }); }
void Notes::openNew(const QString &pinned) { QProcess::startDetached(QCoreApplication::applicationFilePath(), pinned.isEmpty() ? QStringList{ "--note" } : QStringList{ "--note", "--pin", pinned }); }

// ---- colours
void NoteMarks::setDoc(QQuickTextDocument *d) { m_doc = d; setDocument(d ? d->textDocument() : nullptr); emit docChanged(); }
void NoteMarks::highlightBlock(const QString &t) {
    static const QRegularExpression heading(R"(^(#{1,3})\s.*)"), bullet(R"(^\s*([-*+]|\d+\.)\s)"), box(R"(^\s*[-*]\s\[( |x|X)\])"), bold(R"(\*\*[^*]+\*\*)"), code(R"(`[^`]+`)"), link(R"(https?://\S+)");
    if (const auto m = heading.match(t); m.hasMatch()) {
        QTextCharFormat f; f.setFontWeight(QFont::Bold); f.setForeground(m_accent); f.setFontPointSize(m.captured(1).size() == 1 ? 15 : m.captured(1).size() == 2 ? 13.5 : 12.5);
        setFormat(0, t.size(), f); QTextCharFormat h = f; h.setForeground(m_dim); setFormat(0, m.captured(1).size(), h); return;
    }
    if (const auto m = box.match(t); m.hasMatch()) {
        QTextCharFormat f; f.setForeground(m_accent); f.setFontWeight(QFont::Bold); setFormat(0, m.capturedLength(), f);
        if (m.captured(1).toLower() == "x") { QTextCharFormat done; done.setForeground(m_dim); done.setFontStrikeOut(true); setFormat(m.capturedLength(), t.size() - m.capturedLength(), done); }
    } else if (const auto m = bullet.match(t); m.hasMatch()) { QTextCharFormat f; f.setForeground(m_accent); setFormat(0, m.capturedLength(), f); }
    for (auto it = bold.globalMatch(t); it.hasNext();) { const auto m = it.next(); QTextCharFormat f; f.setFontWeight(QFont::Bold); setFormat(m.capturedStart(), m.capturedLength(), f); }
    for (auto it = code.globalMatch(t); it.hasNext();) { const auto m = it.next(); QTextCharFormat f; f.setFontFamilies({ "monospace" }); f.setForeground(m_accent); setFormat(m.capturedStart(), m.capturedLength(), f); }
    for (auto it = link.globalMatch(t); it.hasNext();) { const auto m = it.next(); QTextCharFormat f; f.setForeground(m_accent); f.setFontUnderline(true); setFormat(m.capturedStart(), m.capturedLength(), f); }
}
