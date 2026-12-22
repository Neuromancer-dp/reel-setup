#include "foldermodel.h"
#include <QCollator>
#include <QDateTime>
#include <QDir>
#include <QLocale>
#include <QPointer>
#include <QtConcurrent>
#include <algorithm>
#include <numeric>

FolderModel::FolderModel(QObject *parent) : QAbstractListModel(parent) {
    m_soon.setSingleShot(true);
    m_soon.setInterval(120);
    connect(&m_soon, &QTimer::timeout, this, &FolderModel::load);
    connect(&m_watch, &QFileSystemWatcher::directoryChanged, this, [this] { if (m_query.isEmpty()) m_soon.start(); });
}
FolderModel::~FolderModel() { stopSearch(); }

QHash<int, QByteArray> FolderModel::roleNames() const {
    return { { Name, "name" }, { Path, "path" }, { IsDir, "isDir" }, { IsLink, "isLink" }, { Size, "size" }, { SizeText, "sizeText" }, { MTime, "mtime" }, { When, "when" }, { Kind, "kind" }, { Where, "where" }, { Selected, "selected" }, { Hidden, "hiddenFile" } };
}

static QString whenText(qint64 t) {
    if (!t) return {};
    const QDateTime d = QDateTime::fromSecsSinceEpoch(t);
    const qint64 days = d.date().daysTo(QDate::currentDate());
    if (days == 0) return QStringLiteral("Today ") + d.toString("HH:mm");
    if (days == 1) return QStringLiteral("Yesterday ") + d.toString("HH:mm");
    if (d.date().year() == QDate::currentDate().year()) return d.toString("d MMM HH:mm");
    return d.toString("d MMM yyyy");
}

QVariant FolderModel::data(const QModelIndex &i, int role) const {
    if (i.row() < 0 || i.row() >= m_rows.size()) return {};
    const Entry &e = m_rows.at(i.row());
    switch (role) {
    case Qt::DisplayRole: case Name: return e.name;
    case Path: return e.path;
    case IsDir: return e.dir;
    case IsLink: return e.link;
    case Size: return e.size;
    case SizeText: return e.dir ? QString() : sizeText(e.size);
    case MTime: return e.mtime;
    case When: return whenText(e.mtime);
    case Kind: return e.kind;
    case Where: return e.where;
    case Selected: return m_sel.contains(e.path);
    case Hidden: return e.hidden;
    }
    return {};
}

QVariantMap FolderModel::at(int i) const {
    QVariantMap m;
    if (i < 0 || i >= m_rows.size()) return m;
    const auto names = roleNames();
    for (auto it = names.begin(); it != names.end(); ++it) m.insert(QString::fromLatin1(it.value()), data(index(i), it.key()));
    return m;
}
int FolderModel::indexOf(const QString &path) const {
    for (int i = 0; i < m_rows.size(); ++i) if (m_rows.at(i).path == path) return i;
    return -1;
}
int FolderModel::nextStartingWith(const QString &t, int from) const {
    for (int k = 0; k < m_rows.size(); ++k) { const int i = (qMax(0, from) + k) % m_rows.size(); if (m_rows.at(i).name.startsWith(t, Qt::CaseInsensitive)) return i; }
    return -1;
}

void FolderModel::setPath(const QString &p0) {
    QString p = p0.contains("://") ? p0 : QDir::cleanPath(p0);
    if (p == m_path) { refresh(); return; }
    stopSearch();
    if (!m_watch.directories().isEmpty()) m_watch.removePaths(m_watch.directories());
    m_path = p;
    m_filter.clear();
    m_sel.clear();
    beginResetModel(); m_all.clear(); m_rows.clear(); endResetModel();
    if (p == "trash://") m_watch.addPath(trashDir() + "/files");
    else if (!p.contains("://")) m_watch.addPath(p);
    emit pathChanged(); emit viewChanged(); emit countChanged(); emit selectionChanged();
    load();
}
void FolderModel::refresh() { if (m_query.isEmpty()) load(); }

void FolderModel::load() {
    const int gen = ++m_gen;
    const QString p = m_path;
    if (p.isEmpty()) return;
    m_loading = true; emit loadingChanged();
    QPointer<FolderModel> self(this);
    (void)QtConcurrent::run([self, gen, p] {
        QString err;
        QList<Entry> l = p == "trash://" ? listTrash() : p == "recent://" ? listRecent() : p.contains("://") ? QList<Entry>() : listDir(p, &err);
        QMetaObject::invokeMethod(qApp, [self, gen, l = std::move(l), err]() mutable { if (self && self->m_gen == gen) self->accept(std::move(l), err); }, Qt::QueuedConnection);
    });
}
void FolderModel::accept(QList<Entry> all, const QString &error) {
    m_all = std::move(all);
    m_error = error;
    m_loading = false;
    sortAll();
    rebuild();
    // forget selected things that are gone
    QSet<QString> have;
    for (const Entry &e : std::as_const(m_all)) if (m_sel.contains(e.path)) have.insert(e.path);
    if (have.size() != m_sel.size()) { m_sel = have; emit selectionChanged(); }
    emit loadingChanged();
    emit loaded();
}

void FolderModel::sortAll() {
    QCollator c; c.setNumericMode(true); c.setCaseSensitivity(Qt::CaseInsensitive);
    std::vector<QCollatorSortKey> keys; keys.reserve(m_all.size());
    for (const Entry &e : std::as_const(m_all)) keys.push_back(c.sortKey(e.name));
    std::vector<int> ord(m_all.size()); std::iota(ord.begin(), ord.end(), 0);
    const QString s = m_sort; const bool desc = m_desc;
    std::stable_sort(ord.begin(), ord.end(), [&](int a, int b) {
        const Entry &x = m_all.at(a), &y = m_all.at(b);
        if (x.dir != y.dir) return x.dir;
        int r = 0;
        if (s == "size") r = x.size < y.size ? -1 : x.size > y.size;
        else if (s == "date") r = x.mtime < y.mtime ? -1 : x.mtime > y.mtime;
        else if (s == "kind") { r = QString::compare(x.kind, y.kind); if (!r) r = QString::compare(x.ext, y.ext); }
        if (r) return desc ? r > 0 : r < 0;
        r = keys[a].compare(keys[b]);
        return s == "name" && desc ? r > 0 : r < 0;
    });
    QList<Entry> out; out.reserve(m_all.size());
    for (int i : ord) out.append(m_all.at(i));
    m_all = out;
}
void FolderModel::rebuild() {
    QList<Entry> next;
    const QStringList words = m_filter.simplified().split(' ', Qt::SkipEmptyParts);
    for (const Entry &e : std::as_const(m_all)) {
        if (e.hidden && !m_showHidden && m_query.isEmpty()) continue;
        if (!std::all_of(words.begin(), words.end(), [&](const QString &w) { return e.name.contains(w, Qt::CaseInsensitive); })) continue;
        next.append(e);
    }
    apply(next);
    // what you can't see isn't selected
    QSet<QString> still;
    for (const Entry &e : std::as_const(next)) if (m_sel.contains(e.path)) still.insert(e.path);
    if (still.size() != m_sel.size()) { m_sel = still; emit selectionChanged(); }
}
void FolderModel::apply(const QList<Entry> &next) {
    const int before = m_rows.size();
    QHash<QString, int> want; want.reserve(next.size());
    for (int i = 0; i < next.size(); ++i) want.insert(next.at(i).path, i);
    int common = 0; bool ordered = true; int last = -1;
    for (const Entry &e : std::as_const(m_rows)) { const auto it = want.constFind(e.path); if (it == want.constEnd()) continue; ++common; if (*it < last) ordered = false; last = *it; }
    if (!ordered || !common || (m_rows.size() - common) + (next.size() - common) > 400) {
        beginResetModel(); m_rows = next; endResetModel();
    } else {
        for (int i = m_rows.size() - 1; i >= 0; --i) if (!want.contains(m_rows.at(i).path)) { beginRemoveRows({}, i, i); m_rows.removeAt(i); endRemoveRows(); }
        for (int i = 0; i < next.size(); ++i) {
            if (i < m_rows.size() && m_rows.at(i).path == next.at(i).path) {
                if (!(m_rows.at(i) == next.at(i))) { m_rows[i] = next.at(i); emit dataChanged(index(i), index(i)); }
            } else { beginInsertRows({}, i, i); m_rows.insert(i, next.at(i)); endInsertRows(); }
        }
    }
    if (before != m_rows.size()) emit countChanged();
}
void FolderModel::setSort(const QString &s) { if (s == m_sort) return; m_sort = s; emit sortChanged(); sortAll(); rebuild(); }
void FolderModel::setDesc(bool d) { if (d == m_desc) return; m_desc = d; emit sortChanged(); sortAll(); rebuild(); }
void FolderModel::setShowHidden(bool h) { if (h == m_showHidden) return; m_showHidden = h; emit viewChanged(); rebuild(); }
void FolderModel::setFilter(const QString &f) { if (f == m_filter) return; m_filter = f; emit viewChanged(); rebuild(); }

// --- search below this folder: fd for names, ripgrep for what's inside
void FolderModel::search(const QString &text, bool contents) {
    const QString q = text.trimmed();
    if (q.isEmpty()) { stopSearch(); refresh(); return; }
    stopSearch();
    ++m_gen;
    m_query = q; m_contents = contents; m_filter.clear(); m_error.clear();
    m_all.clear(); m_sel.clear(); m_buf.clear();
    beginResetModel(); m_rows.clear(); endResetModel();
    m_loading = true;
    emit searchChanged(); emit viewChanged(); emit countChanged(); emit selectionChanged(); emit loadingChanged();
    const QString root = m_path.contains("://") ? QDir::homePath() : m_path;
    m_proc = new QProcess(this);
    m_proc->setStandardInputFile(QProcess::nullDevice());
    QStringList a;
    if (contents) { a << "-l" << "-0" << "-i" << "-F" << "--no-ignore" << "--no-messages" << "--max-filesize" << "8M"; if (m_showHidden) a << "--hidden"; a << "-e" << q << "--" << root; }
    else { a << "-i" << "-F" << "-0" << "-I" << "--color" << "never" << "--max-results" << "5000"; if (m_showHidden) a << "-H"; a << "--" << q << root; }
    connect(m_proc, &QProcess::readyReadStandardOutput, this, &FolderModel::readSearch);
    connect(m_proc, &QProcess::finished, this, [this] { readSearch(); if (m_proc) { m_proc->deleteLater(); m_proc = nullptr; } m_loading = false; sortAll(); rebuild(); emit loadingChanged(); emit loaded(); });
    connect(m_proc, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) { m_error = QStringLiteral("The search tool isn't installed"); m_loading = false; emit loadingChanged(); } });
    m_proc->start(contents ? "rg" : "fd", a);
}
void FolderModel::readSearch() {
    if (!m_proc) return;
    m_buf += m_proc->readAllStandardOutput();
    QList<Entry> add;
    int from = 0;
    for (int z; (z = m_buf.indexOf('\0', from)) >= 0; from = z + 1) {
        QString p = QFile::decodeName(m_buf.mid(from, z - from));
        while (p.size() > 1 && p.endsWith('/')) p.chop(1);
        Entry e;
        if (readEntry(p, e)) { e.where = p.section('/', 0, -2); if (e.where.isEmpty()) e.where = "/"; add.append(e); }
    }
    m_buf.remove(0, from);
    if (add.isEmpty()) return;
    m_all += add;
    beginInsertRows({}, m_rows.size(), m_rows.size() + add.size() - 1); m_rows += add; endInsertRows();
    emit countChanged();
    if (m_all.size() >= 5000) m_proc->kill();
}
void FolderModel::stopSearch() {
    if (m_proc) { m_proc->disconnect(this); m_proc->kill(); m_proc->waitForFinished(500); m_proc->deleteLater(); m_proc = nullptr; }
    if (!m_query.isEmpty()) { m_query.clear(); m_loading = false; emit searchChanged(); emit loadingChanged(); }
}

// --- selection
void FolderModel::selTouched() { if (!m_rows.isEmpty()) emit dataChanged(index(0), index(m_rows.size() - 1), { Selected }); emit selectionChanged(); }
void FolderModel::selectOnly(int i) { m_sel.clear(); if (i >= 0 && i < m_rows.size()) m_sel.insert(m_rows.at(i).path); selTouched(); }
void FolderModel::toggle(int i) { if (i < 0 || i >= m_rows.size()) return; const QString p = m_rows.at(i).path; if (!m_sel.remove(p)) m_sel.insert(p); selTouched(); }
void FolderModel::selectRange(int a, int b, bool add) { if (!add) m_sel.clear(); if (a > b) std::swap(a, b); for (int i = qMax(0, a); i <= b && i < m_rows.size(); ++i) m_sel.insert(m_rows.at(i).path); selTouched(); }
void FolderModel::selectRows(const QList<int> &rows, const QStringList &keep) { QSet<QString> s(keep.begin(), keep.end()); for (int i : rows) if (i >= 0 && i < m_rows.size()) s.insert(m_rows.at(i).path); if (s != m_sel) { m_sel = s; selTouched(); } }
void FolderModel::selectPaths(const QStringList &p) { m_sel = QSet<QString>(p.begin(), p.end()); selTouched(); }
void FolderModel::selectAll() { for (const Entry &e : std::as_const(m_rows)) m_sel.insert(e.path); selTouched(); }
void FolderModel::invert() { QSet<QString> s; for (const Entry &e : std::as_const(m_rows)) if (!m_sel.contains(e.path)) s.insert(e.path); m_sel = s; selTouched(); }
void FolderModel::clear() { if (m_sel.isEmpty()) return; m_sel.clear(); selTouched(); }
QStringList FolderModel::selected() const { QStringList l; for (const Entry &e : m_rows) if (m_sel.contains(e.path)) l << e.path; return l; }
QString FolderModel::selectedSize() const { qint64 n = 0; bool dirs = false; for (const Entry &e : m_rows) if (m_sel.contains(e.path)) { n += e.size; dirs |= e.dir; } return dirs && !n ? QString() : sizeText(n); }
