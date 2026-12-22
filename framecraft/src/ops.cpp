#include "ops.h"
#include "entry.h"
#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QEventLoopLocker>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <cerrno>
#include <cstring>
#include <fcntl.h>
#include <filesystem>
#include <sys/ioctl.h>
#include <linux/fs.h>
#include <sys/stat.h>
#include <unistd.h>

static QByteArray enc(const QString &p) { return QFile::encodeName(p); }
static QString why(int e = errno) {
    switch (e) {
    case EACCES: case EPERM: return QStringLiteral("no permission");
    case ENOSPC: case EDQUOT: return QStringLiteral("the disk is full");
    case EROFS: return QStringLiteral("this drive is read-only");
    case EEXIST: case ENOTEMPTY: return QStringLiteral("something with that name is already there");
    case ENOENT: return QStringLiteral("it isn't there any more");
    case ENAMETOOLONG: return QStringLiteral("the name is too long");
    case EFBIG: return QStringLiteral("too big for this drive's format");
    case EINVAL: return QStringLiteral("this drive doesn't allow that name");
    }
    return QString::fromLocal8Bit(strerror(e));
}
static bool there(const QString &p) { struct stat s; return !lstat(enc(p).constData(), &s); }
static bool isRealDir(const QString &p) { struct stat s; return !lstat(enc(p).constData(), &s) && S_ISDIR(s.st_mode); }
static QString base(const QString &p) { return p.section('/', -1); }
static QString upOf(const QString &p) { const QString d = p.section('/', 0, -2); return d.isEmpty() ? QStringLiteral("/") : d; }
static QString in(const QString &d, const QString &n) { return d.endsWith('/') ? d + n : d + '/' + n; }

// rename that refuses to overwrite. Returns 0 or an errno
static int shift(const QString &from, const QString &to) {
    if (!renameat2(AT_FDCWD, enc(from).constData(), AT_FDCWD, enc(to).constData(), RENAME_NOREPLACE)) return 0;
    if (errno != EINVAL && errno != ENOSYS) return errno;
    if (there(to)) return EEXIST;                         // some drives can't check for us
    return ::rename(enc(from).constData(), enc(to).constData()) ? errno : 0;
}
static bool wipe(const QString &p, QString *err = nullptr) {
    std::error_code ec;
    std::filesystem::remove_all(std::filesystem::path(enc(p).toStdString()), ec);    // never follows links
    if (ec && err) *err = why(ec.value());
    return !ec;
}

QString Ops::freeName(const QString &dir, const QString &name) {
    if (!there(in(dir, name))) return name;
    static const QStringList two = { ".tar.gz", ".tar.zst", ".tar.xz", ".tar.bz2" };
    QString stem = name, ext;
    if (!isRealDir(in(dir, name))) {
        for (const QString &t : two) if (name.endsWith(t, Qt::CaseInsensitive)) ext = name.right(t.size());
        if (ext.isEmpty()) { const int dot = name.lastIndexOf('.'); if (dot > 0) ext = name.mid(dot); }
        stem.chop(ext.size());
    }
    for (int i = 2;; ++i) { const QString n = QString("%1 (%2)%3").arg(stem).arg(i).arg(ext); if (!there(in(dir, n))) return n; }
}

static void measure(Job &j, const QString &p) {
    struct stat s;
    if (j.cancel || lstat(enc(p).constData(), &s)) return;
    if (S_ISREG(s.st_mode)) j.total += s.st_size + 1;
    else if (S_ISDIR(s.st_mode)) for (const Entry &e : listDir(p, nullptr)) measure(j, e.path);
}

static bool copyFile(Job &j, const QString &from, const QString &to, const struct stat &st) {
    const int a = open(enc(from).constData(), O_RDONLY | O_CLOEXEC);
    if (a < 0) { j.errors << base(from) + ": " + why(); return false; }
    const QString part = in(upOf(to), QString(".frame-%1-%2.part").arg(getpid()).arg(quintptr(&j), 0, 16));
    const int b = open(enc(part).constData(), O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0600);
    if (b < 0) { j.errors << base(from) + ": " + why(); close(a); return false; }
    int err = 0;
    if (ioctl(b, FICLONE, a) == 0) j.done += st.st_size;               // instant copy where the disk supports it
    else {
        std::vector<char> buf;
        bool plain = false;
        for (;;) {
            if (j.cancel) { err = ECANCELED; break; }
            ssize_t n;
            if (!plain) {
                n = copy_file_range(a, nullptr, b, nullptr, 8 << 20, 0);
                if (n < 0 && (errno == EXDEV || errno == EINVAL || errno == ENOSYS || errno == EOPNOTSUPP || errno == EBADF)) { plain = true; buf.resize(1 << 20); continue; }
                if (n == 0 && lseek(a, 0, SEEK_CUR) == 0 && st.st_size == 0) { plain = true; buf.resize(1 << 20); continue; }   // /proc and friends
            } else {
                n = read(a, buf.data(), buf.size());
                for (ssize_t w = 0; n > 0 && w < n;) { const ssize_t k = write(b, buf.data() + w, n - w); if (k < 0) { if (errno == EINTR) continue; n = -1; break; } w += k; }
            }
            if (n < 0) { if (errno == EINTR) continue; err = errno; break; }
            if (n == 0) break;
            j.done += n;
        }
    }
    if (!err) {
        fchmod(b, st.st_mode & 07777 & ~(S_ISUID | S_ISGID));
        const timespec t[2] = { st.st_atim, st.st_mtim };
        futimens(b, t);
    }
    close(a);
    if (close(b) && !err) err = errno;
    if (!err) err = shift(part, to);
    if (err) { unlink(enc(part).constData()); if (err != ECANCELED) j.errors << base(from) + ": " + why(err); return false; }
    j.done += 1;
    return true;
}
// a whole tree to a place that doesn't exist yet
// made: set once the top of it is ours, so a clean-up never removes something that was already there
static bool copyTree(Job &j, const QString &from, const QString &to, bool *made = nullptr) {
    struct stat st;
    if (j.cancel) return false;
    if (lstat(enc(from).constData(), &st)) { j.errors << base(from) + ": " + why(); return false; }
    j.now(base(from));
    if (S_ISLNK(st.st_mode)) {
        QByteArray buf(4096, 0);
        const ssize_t n = readlink(enc(from).constData(), buf.data(), buf.size() - 1);
        if (n < 0 || symlink(buf.constData(), enc(to).constData())) { j.errors << base(from) + ": " + why(); return false; }
        if (made) *made = true;
        return true;
    }
    if (S_ISREG(st.st_mode)) { const bool ok = copyFile(j, from, to, st); if (ok && made) *made = true; return ok; }
    if (!S_ISDIR(st.st_mode)) { j.errors << base(from) + ": not a normal file, skipped"; return false; }
    if (mkdir(enc(to).constData(), 0700)) { j.errors << base(from) + ": " + why(); return false; }
    if (made) *made = true;
    QString e;
    const QList<Entry> kids = listDir(from, &e);
    bool ok = e.isEmpty();
    if (!ok) j.errors << base(from) + ": " + e;
    for (const Entry &k : kids) if (!copyTree(j, k.path, in(to, k.name))) ok = false;
    chmod(enc(to).constData(), st.st_mode & 07777);
    const timespec t[2] = { st.st_atim, st.st_mtim };
    utimensat(AT_FDCWD, enc(to).constData(), t, 0);
    return ok;
}
// wait until everything is really on the drive
static bool settle(Job &j, const QString &at) {
    j.now("Finishing up");
    const int f = open(enc(at).constData(), O_RDONLY | O_CLOEXEC);
    if (f < 0) return false;
    const bool ok = !syncfs(f);
    close(f);
    return ok;
}
static bool toTrash(Job &j, const QString &p) {
    QString at;
    if (!QFile::moveToTrash(p, &at)) { j.errors << base(p) + ": couldn't be moved to the trash"; return false; }
    j.trashed.append({ p, at });
    return true;
}
static bool fromTrash(Job &j, const QString &at, const QString &orig) {
    const QString dir = upOf(orig);
    QDir().mkpath(dir);
    const QString to = in(dir, Ops::freeName(dir, base(orig)));
    int e = shift(at, to);
    if (e == EXDEV) { bool made = false; if (!copyTree(j, at, to, &made) || !settle(j, dir)) { if (made) wipe(to); return false; } wipe(at); e = 0; }
    if (e) { j.errors << base(orig) + ": " + why(e); return false; }
    QFile::remove(upOf(upOf(at)) + "/info/" + base(at) + ".trashinfo");
    j.created << to;
    return true;
}

Ops::Ops(QObject *parent) : QObject(parent) {
    m_pool.setMaxThreadCount(3);
    m_tick.setInterval(100);
    connect(&m_tick, &QTimer::timeout, this, &Ops::tick);
}
Ops::~Ops() {
    for (auto &j : std::as_const(m_jobs)) { j->cancel = true; QMutexLocker l(&j->m); j->answer = "cancel"; j->wake.wakeAll(); }
    m_pool.waitForDone();
}

void Ops::run(const QString &title, const QString &label, std::function<void(Job &)> fn) {
    auto j = std::make_shared<Job>();
    j->id = ++m_next; j->title = title; j->started = QDateTime::currentMSecsSinceEpoch();
    m_jobs.insert(j->id, j);
    m_tick.start();
    auto stay = std::make_shared<QEventLoopLocker>();                    // closing the window doesn't stop a copy
    m_pool.start([this, j, label, fn, stay]() mutable {
        fn(*j);
        QMetaObject::invokeMethod(this, [this, j, label, stay] {
            m_jobs.remove(j->id);
            const bool changed = !j->moved.isEmpty() || !j->created.isEmpty() || !j->trashed.isEmpty();
            if (changed && !label.isEmpty()) remember({ label, j->moved, j->created, j->trashed });
            QStringList res = j->created; for (const auto &p : std::as_const(j->moved)) res << p.second;
            tick();
            emit finished(j->cancel ? j->title + ", stopped" : j->title, j->errors, res, changed && !label.isEmpty());
        }, Qt::QueuedConnection);
        stay.reset();
    });
}
void Ops::remember(const Undo &u) { m_undo.append(u); if (m_undo.size() > 50) m_undo.removeFirst(); emit undoChanged(); }
void Ops::tick() {
    QVariantList v;
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    for (auto &j : std::as_const(m_jobs)) {
        if (now - j->started < 350) continue;                            // don't flash for quick ones
        const qint64 t = j->total, d = j->done;
        QMutexLocker l(&j->m);
        QString left;
        if (t > 0 && d > 0 && now - j->started > 2500) { const qint64 s = (t - d) * (now - j->started) / d / 1000; left = s > 90 ? QString("%1 min left").arg((s + 30) / 60) : QString("%1 s left").arg(qMax<qint64>(1, s)); }
        v << QVariantMap{ { "id", j->id }, { "title", j->title }, { "detail", j->detail }, { "progress", t > 0 ? qMin(1.0, double(d) / t) : -1.0 }, { "left", left } };
    }
    if (m_jobs.isEmpty()) m_tick.stop();
    if (v != m_view) { m_view = v; emit jobsChanged(); }
}
void Ops::answered(int id) { for (int i = m_ask.size() - 1; i >= 0; --i) if (m_ask.at(i).toMap()["id"].toInt() == id) { m_ask.removeAt(i); emit questionsChanged(); } }
void Ops::cancel(int id) { answered(id); if (auto j = m_jobs.value(id)) { j->cancel = true; QMutexLocker l(&j->m); j->answer = "cancel"; j->wake.wakeAll(); } }
void Ops::answer(int id, const QString &c, bool all) { answered(id); if (auto j = m_jobs.value(id)) { QMutexLocker l(&j->m); if (c == "cancel") j->cancel = true; else if (all) j->forAll = c; j->answer = c; j->wake.wakeAll(); } }

QString Ops::ask(Job &j, const QString &src, const QString &dst) {
    const bool dirs = isRealDir(src) && isRealDir(dst);
    QMutexLocker l(&j.m);
    if (!j.forAll.isEmpty()) return j.forAll == "merge" && !dirs ? QStringLiteral("replace") : j.forAll == "replace" && dirs ? QStringLiteral("merge") : j.forAll;
    j.answer.clear();
    const QFileInfo a(src), b(dst);
    const QVariantMap w{ { "name", base(dst) }, { "dir", upOf(dst) }, { "folders", dirs }, { "source", src }, { "target", dst },
        { "sourceInfo", (dirs ? QString() : sizeText(a.size()) + ", ") + a.lastModified().toString("d MMM yyyy HH:mm") }, { "targetInfo", (dirs ? QString() : sizeText(b.size()) + ", ") + b.lastModified().toString("d MMM yyyy HH:mm") } };
    const int id = j.id;
    QMetaObject::invokeMethod(this, [this, id, w] { if (!m_jobs.contains(id)) return; QVariantMap q = w; q["id"] = id; m_ask << q; emit questionsChanged(); emit conflict(id, w); }, Qt::QueuedConnection);
    while (j.answer.isEmpty() && !j.cancel) j.wake.wait(&j.m);
    return j.cancel ? QStringLiteral("cancel") : j.answer;
}

void Ops::place(Job &j, const QString &src, const QString &dir, bool mv) {
    if (j.cancel) return;
    if (!there(src)) { j.errors << base(src) + ": " + why(ENOENT); return; }
    j.now(base(src));
    const QString realSrc = QFileInfo(upOf(src)).canonicalFilePath(), realDir = QFileInfo(dir).canonicalFilePath();
    const QString full = in(realSrc, base(src));
    if (isRealDir(src) && (realDir == full || realDir.startsWith(full + '/'))) { j.errors << base(src) + ": a folder can't go inside itself"; return; }
    QString name = base(src);
    if (realSrc == realDir) { if (mv) return; name = freeName(dir, name); }
    QString to = in(dir, name);
    if (there(to)) {
        const QString c = ask(j, src, to);
        if (c == "cancel" || c == "skip") return;
        if (c == "keep") to = in(dir, freeName(dir, name));
        else if (c == "merge" && isRealDir(src) && isRealDir(to)) {
            for (const Entry &k : listDir(src, nullptr)) place(j, k.path, to, mv);
            if (mv && !j.cancel) rmdir(enc(src).constData());          // only goes if it's empty now
            return;
        } else if (!toTrash(j, to)) return;                              // replaced files stay recoverable
    }
    if (mv) {
        const int e = shift(src, to);
        if (!e) { j.moved.append({ src, to }); return; }
        if (e != EXDEV) { j.errors << base(src) + ": " + why(e); return; }
        if (!j.total) measure(j, src);
    }
    bool made = false;
    bool ok = copyTree(j, src, to, &made);
    if (ok && mv && !settle(j, dir)) { j.errors << base(src) + ": couldn't finish writing, so the original stays"; ok = false; }
    if (!ok) { if (made && (j.cancel || mv)) wipe(to); else if (made) j.created << to; return; }
    if (mv) { QString e; if (!wipe(src, &e)) { j.errors << base(src) + ": copied, but the original couldn't be removed (" + e + ")"; j.created << to; } else j.moved.append({ src, to }); }
    else j.created << to;
}

static QString what(const QStringList &p) { return p.size() == 1 ? base(p.first()) : QString("%1 items").arg(p.size()); }
void Ops::copy(const QStringList &p, const QString &dir) {
    if (p.isEmpty()) return;
    run("Copying " + what(p), "Copy", [this, p, dir](Job &j) { for (const QString &s : p) measure(j, s); for (const QString &s : p) place(j, s, dir, false);
        struct stat a, b;                                                    // a USB stick can be pulled out once this says done
        if (!j.cancel && !stat(enc(dir).constData(), &a) && !stat(enc(QDir::homePath()).constData(), &b) && a.st_dev != b.st_dev) settle(j, dir); });
}
void Ops::move(const QStringList &p, const QString &dir) {
    if (p.isEmpty()) return;
    run("Moving " + what(p), "Move", [this, p, dir](Job &j) { for (const QString &s : p) place(j, s, dir, true); });
}
void Ops::duplicate(const QStringList &p) {
    if (p.isEmpty()) return;
    run("Duplicating " + what(p), "Duplicate", [this, p](Job &j) { for (const QString &s : p) measure(j, s); for (const QString &s : p) place(j, s, upOf(s), false); });
}
void Ops::trash(const QStringList &p) {
    if (p.isEmpty()) return;
    run("Moved " + what(p) + " to trash", "Delete", [p](Job &j) { for (const QString &s : p) { if (j.cancel) break; toTrash(j, s); } });
}
void Ops::removeForever(const QStringList &p) {
    if (p.isEmpty()) return;
    run("Deleted " + what(p), {}, [p](Job &j) {
        const QString files = trashDir() + "/files";
        for (const QString &s : p) { if (j.cancel) break; j.now(base(s)); QString e; if (!wipe(s, &e)) j.errors << base(s) + ": " + e; else if (upOf(s) == files) QFile::remove(trashDir() + "/info/" + base(s) + ".trashinfo"); }
    });
}
void Ops::emptyTrash() {
    QStringList p; for (const Entry &e : listDir(trashDir() + "/files", nullptr)) p << e.path;
    removeForever(p);
}
void Ops::restore(const QStringList &at, const QStringList &orig) {
    run("Restored " + what(orig), "Restore", [at, orig](Job &j) { for (int i = 0; i < at.size() && i < orig.size(); ++i) fromTrash(j, at.at(i), orig.at(i)); });
}

static QString badName(const QString &n) {
    if (n.trimmed().isEmpty()) return QStringLiteral("Give it a name");
    if (n.contains('/')) return QStringLiteral("Names can't contain a /");
    if (n == "." || n == "..") return QStringLiteral("That name is reserved");
    if (enc(n).size() > 255) return QStringLiteral("That name is too long");
    return {};
}
QString Ops::rename(const QString &path, const QString &name) {
    if (name == base(path)) return {};
    if (const QString b = badName(name); !b.isEmpty()) return b;
    const QString to = in(upOf(path), name);
    int e = shift(path, to);
    if (e == EEXIST && name.compare(base(path), Qt::CaseInsensitive) == 0) {          // only the case changes, on drives that ignore case
        struct stat a, b; if (!lstat(enc(path).constData(), &a) && !lstat(enc(to).constData(), &b) && a.st_ino == b.st_ino && a.st_dev == b.st_dev && a.st_nlink == 1) e = ::rename(enc(path).constData(), enc(to).constData()) ? errno : 0;
    }
    if (e) return "Couldn't rename: " + why(e);
    remember({ "Rename", { { path, to } }, {}, {} });
    return {};
}
QString Ops::renameMany(const QStringList &paths, const QStringList &names) {
    if (paths.size() != names.size()) return QStringLiteral("Something went wrong");
    QSet<QString> going, target;
    for (const QString &p : paths) going.insert(p);
    for (int i = 0; i < names.size(); ++i) {
        if (const QString b = badName(names.at(i)); !b.isEmpty()) return b;
        const QString to = in(upOf(paths.at(i)), names.at(i));
        if (target.contains(to)) return "Two files would be called " + names.at(i);
        if (!going.contains(to) && there(to)) return names.at(i) + " already exists";
        target.insert(to);
    }
    // by way of temporary names, so files can swap names; put everything back if one fails
    Pairs tmp, fin;
    int e = 0; QString at;
    for (int i = 0; i < paths.size() && !e; ++i) { const QString t = in(upOf(paths.at(i)), QString(".frame-rename-%1-%2").arg(getpid()).arg(i)); e = shift(paths.at(i), t); if (!e) tmp.append({ paths.at(i), t }); else at = base(paths.at(i)); }
    for (int i = 0; i < tmp.size() && !e; ++i) { const QString to = in(upOf(paths.at(i)), names.at(i)); e = shift(tmp.at(i).second, to); if (!e) fin.append({ paths.at(i), to }); else at = base(paths.at(i)); }
    if (e) {
        for (int i = 0; i < fin.size(); ++i) shift(fin.at(i).second, tmp.at(i).second);
        for (const auto &t : std::as_const(tmp)) shift(t.second, t.first);
        return at + ": " + why(e);
    }
    Pairs real; for (const auto &f : std::as_const(fin)) if (f.first != f.second) real.append(f);
    if (!real.isEmpty()) remember({ QString("Rename %1 items").arg(real.size()), real, {}, {} });
    return {};
}
QString Ops::newFolder(const QString &dir) {
    const QString p = in(dir, freeName(dir, "New folder"));
    if (mkdir(enc(p).constData(), 0777)) { emit finished("New folder", { why() }, {}, false); return {}; }
    remember({ "New folder", {}, { p }, {} });
    return p;
}
QString Ops::newFile(const QString &dir, const QString &name) {
    const QString p = in(dir, freeName(dir, name));
    const int f = open(enc(p).constData(), O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0666);
    if (f < 0) { emit finished("New file", { why() }, {}, false); return {}; }
    close(f);
    remember({ "New file", {}, { p }, {} });
    return p;
}

static bool tool(Job &j, const QString &cmd, const QStringList &args, const QString &cwd, QString *err) {
    QProcess p; p.setWorkingDirectory(cwd); p.setStandardInputFile(QProcess::nullDevice()); p.setStandardOutputFile(QProcess::nullDevice());
    p.start(cmd, args);
    if (!p.waitForStarted()) { *err = cmd + " isn't installed"; return false; }
    QByteArray said;
    while (!p.waitForFinished(150)) { said += p.readAllStandardError(); if (said.size() > 20000) said = said.right(10000); if (j.cancel) { p.kill(); p.waitForFinished(); return false; } }
    said += p.readAllStandardError();
    if (p.exitStatus() == QProcess::NormalExit && p.exitCode() == 0) return true;
    const QString s = QString::fromLocal8Bit(said);
    *err = s.contains("passphrase", Qt::CaseInsensitive) || s.contains("password", Qt::CaseInsensitive) || s.contains("encrypt", Qt::CaseInsensitive) ? QStringLiteral("it needs a password") : s.trimmed().section('\n', -1).left(160);
    if (err->isEmpty()) *err = QStringLiteral("it couldn't be read");
    return false;
}
void Ops::compress(const QStringList &paths, const QString &format) {
    if (paths.isEmpty()) return;
    const QString dir = upOf(paths.first());
    QString stem = paths.size() == 1 ? (isRealDir(paths.first()) ? base(paths.first()) : QFileInfo(paths.first()).completeBaseName()) : base(dir);
    if (stem.isEmpty()) stem = "Archive";
    run("Compressing " + what(paths), "Compress", [paths, format, dir, stem](Job &j) {
        const QString out = in(dir, freeName(dir, stem + '.' + format)), part = in(dir, QString(".frame-%1-%2.%3").arg(getpid()).arg(j.id).arg(format));
        QStringList names; for (const QString &p : paths) names << "./" + p.mid(dir.size() + (dir.endsWith('/') ? 0 : 1));
        j.now(base(out));
        QString err;
        const bool ok = format == "zip" || format == "7z" ? tool(j, "7z", QStringList{ "a", "-bd", "-y", format == "zip" ? "-tzip" : "-t7z", "--", part } + names, dir, &err) : tool(j, "bsdtar", QStringList{ "-a", "-cf", part, "--" } + names, dir, &err);
        const int e = ok ? shift(part, out) : 0;
        if (!ok || e) { unlink(enc(part).constData()); if (!j.cancel) j.errors << (e ? why(e) : err); } else j.created << out;
    });
}
void Ops::extract(const QString &archive, const QString &dir) {
    run("Extracting " + base(archive), "Extract", [archive, dir](Job &j) {
        const QString tmp = in(dir, QString(".frame-extract-%1-%2").arg(getpid()).arg(j.id));
        if (mkdir(enc(tmp).constData(), 0700)) { j.errors << why(); return; }
        j.now(base(archive));
        QString err;
        // bsdtar reads zip, 7z, rar, iso and every tar, and refuses paths that point outside
        if (!tool(j, "bsdtar", { "-xf", archive, "-C", tmp, "--no-same-owner", "--no-same-permissions" }, dir, &err)) { wipe(tmp); if (!j.cancel) j.errors << base(archive) + ": " + err; return; }
        QString stem = base(archive);
        for (const char *x : { ".tar.gz", ".tar.zst", ".tar.xz", ".tar.bz2" }) if (stem.endsWith(x, Qt::CaseInsensitive)) stem.chop(4);
        if (stem.lastIndexOf('.') > 0) stem = stem.left(stem.lastIndexOf('.'));
        const QList<Entry> got = listDir(tmp, nullptr);
        const bool one = got.size() == 1;                                    // a single thing inside comes out by itself
        const QString to = in(dir, freeName(dir, one ? got.first().name : stem));
        const int e = shift(one ? got.first().path : tmp, to);
        if (one) rmdir(enc(tmp).constData()); else if (!e) chmod(enc(to).constData(), 0755);
        if (e) { j.errors << why(e); wipe(tmp); } else j.created << to;
    });
}

void Ops::undo() {
    if (m_undo.isEmpty()) return;
    const Undo u = m_undo.takeLast();
    emit undoChanged();
    run("Undid: " + u.label.toLower(), {}, [u](Job &j) {
        for (const QString &c : u.created) if (there(c)) toTrash(j, c);
        for (int i = u.moved.size() - 1; i >= 0; --i) {
            const auto &m = u.moved.at(i);
            QDir().mkpath(upOf(m.first));
            int e = shift(m.second, m.first);
            if (e == EXDEV && there(m.first)) e = EEXIST;
            if (e == EXDEV) { bool made = false; if (copyTree(j, m.second, m.first, &made) && settle(j, upOf(m.first))) { wipe(m.second); e = 0; } else { if (made) wipe(m.first); continue; } }
            if (e) j.errors << base(m.second) + ": " + why(e);
        }
        for (const auto &t : u.trashed) fromTrash(j, t.second, t.first);
    });
}
