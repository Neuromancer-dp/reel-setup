#include "thumbs.h"
#include "entry.h"
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QIcon>
#include <QImageReader>
#include <QMutex>
#include <QProcess>
#include <QRunnable>
#include <QSaveFile>
#include <QSet>
#include <QStandardPaths>
#include <QTemporaryFile>
#include <QUrl>
#include <memory>
namespace {
QMutex failLock; QSet<QString> failed;
class Reply : public QQuickImageResponse {
public:
    QImage img; std::shared_ptr<std::atomic<bool>> stop = std::make_shared<std::atomic<bool>>(false);
    QQuickTextureFactory *textureFactory() const override { return QQuickTextureFactory::textureFactoryForImage(img); }
    void cancel() override { *stop = true; }
    QString errorString() const override { return img.isNull() ? QStringLiteral("no preview") : QString(); }
};
QByteArray grab(const QString &cmd, const QStringList &args, const std::atomic<bool> &stop) {
    QProcess p; p.setStandardInputFile(QProcess::nullDevice()); p.setStandardErrorFile(QProcess::nullDevice());
    p.start(cmd, args);
    if (!p.waitForStarted(3000)) return {};
    QByteArray out;
    for (int i = 0; i < 150; ++i) { if (p.waitForFinished(100)) break; out += p.readAllStandardOutput(); if (stop) break; }
    if (p.state() != QProcess::NotRunning) { p.kill(); p.waitForFinished(1000); return {}; }
    return out + p.readAllStandardOutput();
}
QImage fit(const QImage &i, int s) { return i.width() > s || i.height() > s ? i.scaled(s, s, Qt::KeepAspectRatio, Qt::SmoothTransformation) : i; }
QImage readPicture(const QString &path, int want) {
    QImageReader r(path); r.setAutoTransform(true); r.setDecideFormatFromContent(true);
    const QSize s = r.size();
    if (s.isValid()) {
        if (qint64(s.width()) * s.height() > 400LL * 1000 * 1000) return {};
        const bool vector = r.format().startsWith("svg");
        if (vector || s.width() > want || s.height() > want) r.setScaledSize(s.scaled(want, want, Qt::KeepAspectRatio));
    }
    return fit(r.read(), want);
}
QImage make(const QString &path, const QString &kind, int px, const std::atomic<bool> &stop) {
    if (kind == "image") return readPicture(path, px);
    const QString file = "file:" + path, sc = QString("scale=%1:%1:force_original_aspect_ratio=decrease").arg(px);
    const QStringList quiet{ "-v", "error", "-nostdin", "-threads", "1" };
    if (kind == "video") {
        for (const char *at : { "5", "0" }) {
            const QImage i = QImage::fromData(grab("ffmpeg", quiet + QStringList{ "-ss", at, "-i", file, "-an", "-sn", "-frames:v", "1", "-vf", sc, "-c:v", "png", "-f", "image2pipe", "-" }, stop));
            if (!i.isNull() || stop) return i;
        }
        return {};
    }
    if (kind == "audio") return QImage::fromData(grab("ffmpeg", quiet + QStringList{ "-i", file, "-an", "-frames:v", "1", "-vf", sc, "-c:v", "png", "-f", "image2pipe", "-" }, stop));
    if (kind == "pdf") return QImage::fromData(grab("pdftocairo", { "-png", "-singlefile", "-f", "1", "-l", "1", "-scale-to", QString::number(px), "--", path, "-" }, stop));
    return {};
}
class Work : public QRunnable {
public:
    Work(Reply *r, const QString &p, qint64 m, int px) : r(r), stop(r->stop), path(p), mtime(m), px(px) {}
    void run() override {
        QImage i;
        if (!*stop) i = get();
        r->img = i;
        emit r->finished();
    }
private:
    Reply *r; std::shared_ptr<std::atomic<bool>> stop; QString path; qint64 mtime; int px;
    QImage get() {
        const QString key = path + '?' + QString::number(mtime);
        { QMutexLocker l(&failLock); if (failed.contains(key)) return {}; }
        const QString kind = kindOf(path.section('/', -1), false);
        const QString cache = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + "/thumbnails";
        const QByteArray uri = QUrl::fromLocalFile(path).toEncoded();
        const int size = px <= 256 ? 256 : px <= 512 ? 512 : px;
        const bool big = size > 512, quick = kind == "image" && QFileInfo(path).size() < 150000;
        const QString file = cache + (size == 256 ? "/large/" : "/x-large/") + QString::fromLatin1(QCryptographicHash::hash(uri, QCryptographicHash::Md5).toHex()) + ".png";
        if (!big && !quick && !path.startsWith(cache)) {
            QImage c(file);
            if (!c.isNull() && c.text("Thumb::MTime") == QString::number(mtime)) return fit(c, px);
        }
        QImage i = make(path, kind, size, *stop);
        if (i.isNull()) { if (!*stop) { QMutexLocker l(&failLock); failed.insert(key); } return i; }
        if (!big && !quick && !path.startsWith(cache)) {
            const QString dir = file.section('/', 0, -2);
            if (!QFile::exists(dir)) { QDir().mkpath(dir); QFile::setPermissions(dir, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner); }
            i.setText("Thumb::URI", QString::fromLatin1(uri)); i.setText("Thumb::MTime", QString::number(mtime)); i.setText("Software", "Framecraft");
            QSaveFile f(file);
            if (f.open(QIODevice::WriteOnly)) { f.setPermissions(QFile::ReadOwner | QFile::WriteOwner); if (i.save(&f, "PNG", 80)) f.commit(); }
        }
        return fit(i, px);
    }
};
}
Thumbs::Thumbs() { m_pool.setMaxThreadCount(4); m_pool.setThreadPriority(QThread::LowPriority); m_pool.setExpiryTimeout(8000); QImageReader::setAllocationLimit(512); }
Thumbs::~Thumbs() { m_pool.clear(); m_pool.waitForDone(); }
QQuickImageResponse *Thumbs::requestImageResponse(const QString &id, const QSize &size) {
    auto *r = new Reply;
    const int q = id.lastIndexOf('?');
    m_pool.start(new Work(r, QUrl::fromPercentEncoding(id.left(q).toUtf8()), id.mid(q + 1).toLongLong(), qBound(32, qMax(size.width(), size.height()), 4096)), ++m_turn);   // newest first: what's on screen now
    return r;
}
QPixmap Icons::requestPixmap(const QString &id0, QSize *size, const QSize &want) {
    const QString id = QUrl::fromPercentEncoding(id0.toUtf8());
    const QIcon i = id.startsWith('/') ? QIcon(id) : QIcon::fromTheme(id, QIcon::fromTheme("application-x-executable"));
    QPixmap p = i.pixmap(want.isValid() ? want : QSize(48, 48));
    if (p.isNull()) { p = QPixmap(1, 1); p.fill(Qt::transparent); }
    if (size) *size = p.size();
    return p;
}
