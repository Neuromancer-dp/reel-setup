#include "entry.h"
#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QHash>
#include <QMimeDatabase>
#include <QMutex>
#include <QStandardPaths>
#include <QUrl>
#include <QXmlStreamReader>
#include <cerrno>
#include <cstring>
#include <dirent.h>
#include <fcntl.h>
#include <sys/stat.h>

static const QHash<QString, QString> &table() {
    static const QHash<QString, QString> t = [] {
        QHash<QString, QString> h;
        auto add = [&](const char *kind, const char *exts) { for (const QString &e : QString::fromLatin1(exts).split(' ')) h.insert(e, QString::fromLatin1(kind)); };
        add("image", "png jpg jpeg jpe jfif gif webp bmp svg svgz tif tiff ico avif heic heif jxl qoi tga ppm pgm xpm");
        add("raw", "cr2 cr3 nef arw dng orf rw2 raf psd xcf kra");
        add("video", "mp4 mkv webm mov avi m4v mpg mpeg wmv flv 3gp ogv m2ts mts vob");
        add("audio", "mp3 flac ogg oga opus wav m4a aac wma aiff aif ape mka mid");
        add("pdf", "pdf");
        add("ebook", "epub mobi azw azw3 fb2 djvu cbz cbr");
        add("archive", "zip tar gz tgz bz2 tbz2 xz txz zst tzst 7z rar lz lzma cab cpio");
        add("disk", "iso img qcow2 vdi vmdk vhd vhdx");
        add("doc", "doc docx odt rtf pages dotx");
        add("sheet", "xls xlsx ods csv tsv numbers");
        add("slides", "ppt pptx odp key");
        add("font", "ttf otf woff woff2 ttc");
        add("text", "txt md markdown log rst org nfo srt vtt ass lrc tex bib");
        add("code", "c h cpp hpp cc cxx rs py js mjs ts tsx jsx go java kt cs php rb lua sh bash zsh fish html htm css scss json yaml yml toml xml ini conf cfg qml kdl sql vue swift dart nix cmake diff patch desktop service env gradle r pl asm v zig hs ex exs lock");
        add("package", "deb rpm appimage flatpak flatpakref apk exe msi jar pkg");
        add("model", "gguf safetensors onnx pt pth ckpt");
        return h;
    }();
    return t;
}

QString kindOf(const QString &name, bool dir, bool exec) {
    if (dir) return QStringLiteral("folder");
    const int dot = name.lastIndexOf('.');
    const QString ext = dot > 0 ? name.mid(dot + 1).toLower() : QString();
    if (!ext.isEmpty()) {
        const auto it = table().constFind(ext);
        if (it != table().constEnd()) return *it;
        static QMutex m;
        static QHash<QString, QString> seen;
        QMutexLocker l(&m);
        const auto s = seen.constFind(ext);
        if (s != seen.constEnd()) return exec && *s == "file" ? QStringLiteral("exec") : *s;
        static QMimeDatabase db;
        const QMimeType t = db.mimeTypeForFile(name, QMimeDatabase::MatchExtension);
        QString k = QStringLiteral("file");
        if (t.name().startsWith("image/")) k = QStringLiteral("image");
        else if (t.name().startsWith("video/")) k = QStringLiteral("video");
        else if (t.name().startsWith("audio/")) k = QStringLiteral("audio");
        else if (!t.isDefault() && t.inherits("text/plain")) k = QStringLiteral("text");
        seen.insert(ext, k);
        return exec && k == "file" ? QStringLiteral("exec") : k;
    }
    return exec ? QStringLiteral("exec") : QStringLiteral("file");
}

QString sizeText(qint64 b) {
    if (b < 1000) return QString::number(b) + " B";
    static const char *u[] = { "KB", "MB", "GB", "TB", "PB" };
    double v = b; int i = -1;
    while (v >= 999.5 && i < 4) { v /= 1000; ++i; }
    return QString::number(v, 'f', v < 10 ? 1 : 0) + ' ' + u[i];
}

QString trashDir() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/Trash"; }

static void fill(Entry &e, const struct stat &st) {
    e.dir = S_ISDIR(st.st_mode);
    e.size = e.dir ? 0 : st.st_size;
    e.mtime = st.st_mtim.tv_sec;
    e.hidden = e.name.startsWith('.');
    const int dot = e.name.lastIndexOf('.');
    e.ext = !e.dir && dot > 0 ? e.name.mid(dot + 1).toLower() : QString();
    e.kind = kindOf(e.name, e.dir, !e.dir && (st.st_mode & S_IXUSR));
}

bool readEntry(const QString &path, Entry &e) {
    struct stat st;
    const QByteArray p = QFile::encodeName(path);
    if (lstat(p.constData(), &st)) return false;
    e.path = path;
    e.name = path == "/" ? path : path.section('/', -1);
    e.link = S_ISLNK(st.st_mode);
    if (e.link) { struct stat to; if (!stat(p.constData(), &to)) st = to; }
    fill(e, st);
    return true;
}

QList<Entry> listDir(const QString &dir, QString *error) {
    QList<Entry> out;
    DIR *d = opendir(QFile::encodeName(dir).constData());
    if (!d) { if (error) *error = errno == EACCES ? QStringLiteral("You don't have permission to look in here") : errno == ENOENT ? QStringLiteral("This folder doesn't exist any more") : QString::fromLocal8Bit(strerror(errno)); return out; }
    const int fd = dirfd(d);
    const QString base = dir.endsWith('/') ? dir : dir + '/';
    while (dirent *de = readdir(d)) {
        if (!strcmp(de->d_name, ".") || !strcmp(de->d_name, "..")) continue;
        struct stat st;
        if (fstatat(fd, de->d_name, &st, AT_SYMLINK_NOFOLLOW)) continue;
        Entry e;
        e.name = QFile::decodeName(de->d_name);
        e.path = base + e.name;
        e.link = S_ISLNK(st.st_mode);
        if (e.link) { struct stat to; if (!fstatat(fd, de->d_name, &to, 0)) st = to; }
        fill(e, st);
        out.append(e);
    }
    closedir(d);
    return out;
}

QList<Entry> listTrash() {
    QList<Entry> out = listDir(trashDir() + "/files", nullptr);
    for (Entry &e : out) {
        e.hidden = false;
        QFile f(trashDir() + "/info/" + e.name + ".trashinfo");
        if (!f.open(QIODevice::ReadOnly)) continue;
        for (const QByteArray &line : f.readAll().split('\n')) {
            if (line.startsWith("Path=")) {
                e.where = QUrl::fromPercentEncoding(line.mid(5));
                if (!e.where.startsWith('/')) e.where = QDir::homePath() + '/' + e.where;
                e.name = e.where.section('/', -1);
            } else if (line.startsWith("DeletionDate=")) {
                const QDateTime t = QDateTime::fromString(QString::fromLatin1(line.mid(13)).trimmed(), Qt::ISODate);
                if (t.isValid()) e.mtime = t.toSecsSinceEpoch();
            }
        }
        e.kind = kindOf(e.name, e.dir);
    }
    return out;
}

QList<Entry> listRecent() {
    QList<Entry> out;
    QFile f(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/recently-used.xbel");
    if (!f.open(QIODevice::ReadOnly)) return out;
    QXmlStreamReader x(&f);
    while (!x.atEnd()) {
        if (x.readNext() != QXmlStreamReader::StartElement || x.name() != u"bookmark") continue;
        const QUrl u(x.attributes().value("href").toString());
        if (!u.isLocalFile()) continue;
        Entry e;
        if (!readEntry(u.toLocalFile(), e) || e.dir) continue;
        const QDateTime t = QDateTime::fromString(x.attributes().value("modified").toString(), Qt::ISODate);
        if (t.isValid()) e.mtime = t.toSecsSinceEpoch();
        e.where = e.path.section('/', 0, -2);
        out.append(e);
    }
    return out;
}
