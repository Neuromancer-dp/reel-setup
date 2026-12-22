#include "music.h"
#include <QCollator>
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDBusAbstractAdaptor>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QImage>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QRandomGenerator>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QtConcurrent>
#include <clocale>
#include <taglib/fileref.h>
#include <taglib/tag.h>
#include <taglib/tpropertymap.h>

static const QStringList AudioExt{ "mp3", "flac", "m4a", "aac", "ogg", "oga", "opus", "wav", "wv", "ape", "alac", "aiff", "aif", "wma", "mka", "mpc", "dsf" };
static QString cacheDir() { return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + "/framecraft"; }
static QString confFile() { return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/framecraft/music.json"; }
static QString q(const TagLib::String &s) { return QString::fromStdString(s.to8Bit(true)).trimmed(); }
static QString albumKey(const QVariantMap &s) { const QString a = s["album"].toString(); return a.isEmpty() ? "dir:" + s["path"].toString().section('/', 0, -2) : (s["albumArtist"].toString().isEmpty() ? s["artist"].toString() : s["albumArtist"].toString()).toLower() + "\x1f" + a.toLower(); }

// what one file says about itself; the cover goes in the cache once per album
static QVariantMap readSong(const QString &path, qint64 mtime) {
    QVariantMap s{ { "path", path }, { "mtime", mtime } };
    TagLib::FileRef f(QFile::encodeName(path).constData(), true, TagLib::AudioProperties::Fast);
    if (!f.isNull() && f.tag()) {
        const TagLib::Tag *t = f.tag();
        s["title"] = q(t->title()); s["artist"] = q(t->artist()); s["album"] = q(t->album()); s["year"] = t->year(); s["track"] = t->track();
        const TagLib::PropertyMap p = f.properties();
        auto one = [&](const char *k) { return p.contains(k) && !p[k].isEmpty() ? q(p[k].front()) : QString(); };
        s["albumArtist"] = one("ALBUMARTIST"); s["disc"] = one("DISCNUMBER").section('/', 0, 0).toInt();
        if (f.audioProperties()) s["length"] = f.audioProperties()->lengthInMilliseconds() / 1000.0;
    }
    if (s["title"].toString().isEmpty()) s["title"] = QFileInfo(path).completeBaseName();
    return s;
}
static QString findCover(const QString &path, const QString &key) {
    const QString out = cacheDir() + "/covers/" + QCryptographicHash::hash(key.toUtf8(), QCryptographicHash::Md5).toHex() + ".jpg";
    if (QFileInfo::exists(out)) return out;
    QImage img;
    TagLib::FileRef f(QFile::encodeName(path).constData(), false);
    if (!f.isNull()) for (const auto &pic : f.complexProperties("PICTURE")) { const TagLib::ByteVector d = pic["data"].toByteVector(); if (img.loadFromData(reinterpret_cast<const uchar *>(d.data()), int(d.size()))) break; }
    if (img.isNull()) {   // a picture in the album's folder
        const QDir d(path.section('/', 0, -2)); QStringList best;
        for (const QFileInfo &fi : d.entryInfoList({ "*.jpg", "*.jpeg", "*.png", "*.webp" }, QDir::Files)) { const QString n = fi.completeBaseName().toLower(); if (n == "cover" || n == "folder" || n == "front" || n == "album" || n.contains("cover")) best.prepend(fi.absoluteFilePath()); else best << fi.absoluteFilePath(); }
        if (!best.isEmpty()) { QImageReader r(best.first()); r.setAutoTransform(true); img = r.read(); }
    }
    if (img.isNull()) return {};
    QDir().mkpath(cacheDir() + "/covers");
    if (qMax(img.width(), img.height()) > 600) img = img.scaled(600, 600, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    img.convertToFormat(QImage::Format_RGB32).save(out, "jpg", 88);
    return out;
}

// ---- the system's media controls (Reel's strip, keyboard media keys, phone)
class Mpris : public QObject {
    Q_OBJECT
public:
    explicit Mpris(Music *m);
    void changed(const QStringList &props);
    Music *music;
};
class MprisRoot : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2")
    Q_PROPERTY(bool CanQuit READ yes) Q_PROPERTY(bool CanRaise READ yes) Q_PROPERTY(bool HasTrackList READ no)
    Q_PROPERTY(QString Identity READ identity) Q_PROPERTY(QString DesktopEntry READ entry)
    Q_PROPERTY(QStringList SupportedUriSchemes READ schemes) Q_PROPERTY(QStringList SupportedMimeTypes READ mimes)
public:
    explicit MprisRoot(Mpris *p) : QDBusAbstractAdaptor(p), m(p) {}
    bool yes() const { return true; } bool no() const { return false; }
    QString identity() const { return "Framecraft Music"; } QString entry() const { return "framecraft-music"; }
    QStringList schemes() const { return { "file" }; }
    QStringList mimes() const { return { "audio/mpeg", "audio/flac", "audio/ogg", "audio/mp4", "audio/x-wav", "audio/opus" }; }
public slots:
    void Raise() { m->music->raise(); }
    void Quit() { m->music->clearQueue(); }
private:
    Mpris *m;
};
class MprisPlayer : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2.Player")
    Q_PROPERTY(QString PlaybackStatus READ status) Q_PROPERTY(QString LoopStatus READ loop WRITE setLoop)
    Q_PROPERTY(double Rate READ one WRITE setRate) Q_PROPERTY(double MinimumRate READ one) Q_PROPERTY(double MaximumRate READ one)
    Q_PROPERTY(bool Shuffle READ shuffle WRITE setShuffle) Q_PROPERTY(QVariantMap Metadata READ metadata)
    Q_PROPERTY(double Volume READ volume WRITE setVolume) Q_PROPERTY(qlonglong Position READ position)
    Q_PROPERTY(bool CanGoNext READ any) Q_PROPERTY(bool CanGoPrevious READ any) Q_PROPERTY(bool CanPlay READ any)
    Q_PROPERTY(bool CanPause READ any) Q_PROPERTY(bool CanSeek READ any) Q_PROPERTY(bool CanControl READ yes)
public:
    explicit MprisPlayer(Mpris *p) : QDBusAbstractAdaptor(p), m(p) {}
    Music *mu() const { return m->music; }
    QString status() const { return mu()->playing() ? "Playing" : mu()->index() >= 0 ? "Paused" : "Stopped"; }
    QString loop() const { return mu()->repeat() == "one" ? "Track" : mu()->repeat() == "all" ? "Playlist" : "None"; }
    void setLoop(const QString &l) { mu()->setRepeat(l == "Track" ? "one" : l == "Playlist" ? "all" : "off"); }
    double one() const { return 1; } void setRate(double) {}
    bool shuffle() const { return mu()->shuffle(); } void setShuffle(bool s) { mu()->setShuffle(s); }
    double volume() const { return mu()->volume() / 100.0; } void setVolume(double v) { mu()->setVolume(v * 100); }
    qlonglong position() const { return qlonglong(mu()->position() * 1e6); }
    bool any() const { return mu()->index() >= 0; } bool yes() const { return true; }
    QVariantMap metadata() const {
        const QVariantMap s = mu()->song(); if (s.isEmpty()) return { { "mpris:trackid", QVariant::fromValue(QDBusObjectPath("/org/mpris/MediaPlayer2/TrackList/NoTrack")) } };
        QVariantMap md{ { "mpris:trackid", QVariant::fromValue(QDBusObjectPath(QString("/org/framecraft/track/%1").arg(mu()->index()))) }, { "xesam:title", s["title"] }, { "xesam:album", s["album"] }, { "xesam:url", QUrl::fromLocalFile(s["path"].toString()).toString() }, { "mpris:length", qlonglong((mu()->duration() > 0 ? mu()->duration() : s["length"].toDouble()) * 1e6) } };
        if (!s["artist"].toString().isEmpty()) md["xesam:artist"] = QStringList{ s["artist"].toString() };
        if (!s["albumArtist"].toString().isEmpty()) md["xesam:albumArtist"] = QStringList{ s["albumArtist"].toString() };
        if (!s["cover"].toString().isEmpty()) md["mpris:artUrl"] = QUrl::fromLocalFile(s["cover"].toString()).toString();
        if (s["track"].toInt() > 0) md["xesam:trackNumber"] = s["track"].toInt();
        return md;
    }
public slots:
    void Next() { mu()->next(); } void Previous() { mu()->previous(); } void Pause() { mu()->pause(); } void PlayPause() { mu()->toggle(); }
    void Stop() { mu()->pause(); mu()->seek(0); } void Play() { mu()->resume(); }
    void Seek(qlonglong off) { mu()->seek(mu()->position() + off / 1e6); }
    void SetPosition(const QDBusObjectPath &, qlonglong pos) { mu()->seek(pos / 1e6); }
    void OpenUri(const QString &u) { mu()->playFile(QUrl(u).toLocalFile()); }
signals:
    void Seeked(qlonglong Position);
private:
    Mpris *m;
};
Mpris::Mpris(Music *m) : QObject(m), music(m) {
    new MprisRoot(this); auto *pl = new MprisPlayer(this);
    connect(m, &Music::seeked, pl, [pl](qint64 us) { emit pl->Seeked(us); });
    QDBusConnection::sessionBus().registerObject("/org/mpris/MediaPlayer2", this);
    QDBusConnection::sessionBus().registerService("org.mpris.MediaPlayer2.framecraft");
}
void Mpris::changed(const QStringList &props) {
    auto *pl = findChild<MprisPlayer *>(); QVariantMap c;
    for (const QString &p : props) c[p] = pl->property(p.toLatin1());
    QDBusMessage s = QDBusMessage::createSignal("/org/mpris/MediaPlayer2", "org.freedesktop.DBus.Properties", "PropertiesChanged");
    s << QString("org.mpris.MediaPlayer2.Player") << c << QStringList();
    QDBusConnection::sessionBus().send(s);
}

// ---- the player
Music::Music(QObject *parent) : QObject(parent) {
    std::setlocale(LC_NUMERIC, "C");
    m_mpv = mpv_create();
    for (auto [k, v] : { std::pair{ "vo", "null" }, { "video", "no" }, { "audio-display", "no" }, { "config", "no" }, { "terminal", "no" }, { "idle", "yes" }, { "input-default-bindings", "no" }, { "ytdl", "no" }, { "gapless-audio", "weak" }, { "audio-client-name", "Framecraft Music" } })
        mpv_set_option_string(m_mpv, k, v);
    if (qEnvironmentVariableIsSet("FRAMECRAFT_SILENT")) mpv_set_option_string(m_mpv, "ao", "null");   // for tests
    mpv_initialize(m_mpv);
    for (const char *p : { "time-pos", "duration" }) mpv_observe_property(m_mpv, 0, p, MPV_FORMAT_DOUBLE);
    mpv_observe_property(m_mpv, 0, "pause", MPV_FORMAT_FLAG);
    mpv_observe_property(m_mpv, 0, "idle-active", MPV_FORMAT_FLAG);
    mpv_set_wakeup_callback(m_mpv, [](void *me) { QMetaObject::invokeMethod(static_cast<Music *>(me), [me] { static_cast<Music *>(me)->events(); }, Qt::QueuedConnection); }, this);
    m_idle.setSingleShot(true); m_idle.setInterval(15 * 60 * 1000);
    connect(&m_idle, &QTimer::timeout, this, [this] { m_keep.reset(); });
    // settings and the queue from last time
    const QJsonObject c = QJsonDocument::fromJson([] { QFile f(confFile()); return f.open(QIODevice::ReadOnly) ? f.readAll() : QByteArray(); }()).object();
    m_folders = c.contains("folders") ? c["folders"].toVariant().toStringList() : QStringList{ QStandardPaths::writableLocation(QStandardPaths::MusicLocation) };
    m_vol = c["volume"].toDouble(80); m_shuffle = c["shuffle"].toBool(); m_repeat = c["repeat"].toString("off");
    m_queue = c["queue"].toArray().toVariantList(); m_order = c["order"].toArray().toVariantList(); m_index = m_queue.isEmpty() ? -1 : qBound(0, c["index"].toInt(), int(m_queue.size()) - 1); m_pos = c["position"].toDouble();
    if (m_order.isEmpty()) m_order = m_queue;
    mpv_set_property(m_mpv, "volume", MPV_FORMAT_DOUBLE, &m_vol);
    load();
}
Music::~Music() { saveState(); if (m_mpv) { mpv_set_wakeup_callback(m_mpv, nullptr, nullptr); mpv_terminate_destroy(m_mpv); } }

void Music::saveState() {
    QJsonObject o{ { "folders", QJsonArray::fromStringList(m_folders) }, { "volume", m_vol }, { "shuffle", m_shuffle }, { "repeat", m_repeat }, { "queue", QJsonArray::fromVariantList(m_queue.mid(0, 3000)) }, { "order", QJsonArray::fromVariantList(m_shuffle ? m_order.mid(0, 3000) : QVariantList()) }, { "index", m_index }, { "position", m_pos } };
    QDir().mkpath(QFileInfo(confFile()).absolutePath());
    QFile f(confFile() + ".new"); if (f.open(QIODevice::WriteOnly)) { f.write(QJsonDocument(o).toJson(QJsonDocument::Compact)); f.close(); QFile::remove(confFile()); f.rename(confFile()); }
}

// the library: read once, kept in the cache, and only changed files are read again
void Music::load() {
    QFile f(cacheDir() + "/music.json");
    if (f.open(QIODevice::ReadOnly)) { m_songs = QJsonDocument::fromJson(f.readAll()).array().toVariantList(); group(); }
    QTimer::singleShot(m_songs.isEmpty() ? 0 : 1500, this, &Music::rescan);
}
void Music::rescan() {
    if (m_scanning) return;
    m_scanning = true; emit scanningChanged();
    QHash<QString, QVariantMap> known; for (const QVariant &v : m_songs) { const QVariantMap s = v.toMap(); known.insert(s["path"].toString(), s); }
    const QStringList dirs = m_folders;
    auto *w = new QFutureWatcher<QVariantList>(this);
    connect(w, &QFutureWatcherBase::finished, this, [this, w] {
        w->deleteLater(); m_scanning = false; emit scanningChanged();
        const QVariantList l = w->result(); if (l == m_songs) return;
        m_songs = l; group();
        QDir().mkpath(cacheDir()); QFile f(cacheDir() + "/music.json.new");
        if (f.open(QIODevice::WriteOnly)) { f.write(QJsonDocument(QJsonArray::fromVariantList(m_songs)).toJson(QJsonDocument::Compact)); f.close(); QFile::remove(cacheDir() + "/music.json"); f.rename(cacheDir() + "/music.json"); }
    });
    w->setFuture(QtConcurrent::run([dirs, known]() {
        QVariantList out; QHash<QString, QString> covers;
        QSet<QString> seen;
        for (const QString &d : dirs) {
            QDirIterator it(d, QDir::Files | QDir::Readable | QDir::NoDotAndDotDot, QDirIterator::Subdirectories | QDirIterator::FollowSymlinks);
            while (it.hasNext()) {
                const QString p = it.next(); const QFileInfo fi = it.fileInfo();
                if (!AudioExt.contains(fi.suffix().toLower()) || seen.contains(fi.canonicalFilePath())) continue;
                seen.insert(fi.canonicalFilePath());
                const qint64 mt = fi.lastModified().toSecsSinceEpoch();
                QVariantMap s = known.value(p); if (s.isEmpty() || s["mtime"].toLongLong() != mt) s = readSong(p, mt);
                const QString k = albumKey(s);
                if (!covers.contains(k)) covers[k] = findCover(p, k);
                s["cover"] = covers[k];
                out << s;
            }
        }
        return out;
    }));
}
void Music::group() {
    QCollator c; c.setNumericMode(true); c.setCaseSensitivity(Qt::CaseInsensitive);
    std::sort(m_songs.begin(), m_songs.end(), [&](const QVariant &a, const QVariant &b) { const QVariantMap x = a.toMap(), y = b.toMap(); const int r = c.compare(x["artist"].toString(), y["artist"].toString()); if (r) return r < 0; const int al = c.compare(x["album"].toString(), y["album"].toString()); if (al) return al < 0; if (x["disc"].toInt() != y["disc"].toInt()) return x["disc"].toInt() < y["disc"].toInt(); if (x["track"].toInt() != y["track"].toInt()) return x["track"].toInt() < y["track"].toInt(); return c.compare(x["title"].toString(), y["title"].toString()) < 0; });
    QMap<QString, QVariantMap> albums; QMap<QString, QVariantMap> artists;
    for (QVariant &v : m_songs) {
        QVariantMap s = v.toMap(); const QString k = albumKey(s); s["albumKey"] = k; v = s;
        QVariantMap &a = albums[k];
        if (a.isEmpty()) a = { { "key", k }, { "title", s["album"].toString().isEmpty() ? s["path"].toString().section('/', -2, -2) : s["album"] }, { "artist", s["albumArtist"].toString().isEmpty() ? s["artist"] : s["albumArtist"] }, { "year", s["year"] }, { "cover", s["cover"] }, { "count", 0 }, { "length", 0.0 } };
        a["count"] = a["count"].toInt() + 1; a["length"] = a["length"].toDouble() + s["length"].toDouble();
        if (a["cover"].toString().isEmpty()) a["cover"] = s["cover"];
        const QString who = s["albumArtist"].toString().isEmpty() ? s["artist"].toString() : s["albumArtist"].toString();
        if (who.isEmpty()) continue;
        QVariantMap &r = artists[who.toLower()];
        if (r.isEmpty()) r = { { "key", who.toLower() }, { "name", who }, { "count", 0 }, { "cover", s["cover"] } };
        r["count"] = r["count"].toInt() + 1; if (r["cover"].toString().isEmpty()) r["cover"] = s["cover"];
    }
    m_albums.clear(); for (const QVariantMap &a : albums) m_albums << a;
    std::sort(m_albums.begin(), m_albums.end(), [&](const QVariant &a, const QVariant &b) { const int r = c.compare(a.toMap()["artist"].toString(), b.toMap()["artist"].toString()); return r ? r < 0 : a.toMap()["year"].toInt() < b.toMap()["year"].toInt(); });
    m_artists.clear(); for (const QVariantMap &a : artists) m_artists << a;
    std::sort(m_artists.begin(), m_artists.end(), [&](const QVariant &a, const QVariant &b) { return c.compare(a.toMap()["name"].toString(), b.toMap()["name"].toString()) < 0; });
    emit libraryChanged();
}
void Music::setFolders(const QStringList &l) { m_folders = l; saveState(); emit libraryChanged(); rescan(); }
void Music::addFolder(const QString &d) { if (!d.isEmpty() && !m_folders.contains(d)) setFolders(m_folders + QStringList{ d }); }
void Music::removeFolder(const QString &d) { QStringList l = m_folders; l.removeAll(d); setFolders(l); }
QVariantList Music::songsOf(const QString &key, const QString &what) const {
    QVariantList out;
    for (const QVariant &v : m_songs) { const QVariantMap s = v.toMap(); if (what == "album" ? s["albumKey"] == key : (s["albumArtist"].toString().isEmpty() ? s["artist"] : s["albumArtist"]).toString().toLower() == key) out << v; }
    return out;
}
QVariantMap Music::describe(const QString &file) const {
    for (const QVariant &v : m_songs) if (v.toMap()["path"] == file) return v.toMap();
    QVariantMap s = readSong(file, QFileInfo(file).lastModified().toSecsSinceEpoch()); s["cover"] = findCover(file, albumKey(s)); return s;
}
QVariantMap Music::toSong(const QVariant &v) const { if (v.typeId() == QMetaType::QString) return describe(v.toString()); return v.toMap(); }

// ---- the queue
void Music::play(const QVariantList &songs, int start) {
    m_queue.clear(); for (const QVariant &v : songs) m_queue << toSong(v);
    m_order = m_queue; m_index = qBound(-1, start, int(m_queue.size()) - 1);
    if (m_shuffle && m_index >= 0) { QVariant cur = m_queue.takeAt(m_index); std::shuffle(m_queue.begin(), m_queue.end(), *QRandomGenerator::global()); m_queue.prepend(cur); m_index = 0; }
    m_pos = 0; m_started = false; emit queueChanged(); resume(); saveState();
}
void Music::playFile(const QString &file) {
    const QDir d(file.section('/', 0, -2)); QStringList l;
    for (const QFileInfo &fi : d.entryInfoList(QDir::Files | QDir::Readable)) if (AudioExt.contains(fi.suffix().toLower())) l << fi.absoluteFilePath();
    QCollator c; c.setNumericMode(true); std::sort(l.begin(), l.end(), [&](const QString &a, const QString &b) { return c.compare(a, b) < 0; });
    QVariantList songs; for (const QString &s : l) songs << s;
    const bool sh = m_shuffle; m_shuffle = false; play(songs, qMax(0, int(l.indexOf(file)))); m_shuffle = sh;
}
void Music::playNext(const QVariantList &songs) { int at = m_index + 1; for (const QVariant &v : songs) { m_queue.insert(at++, toSong(v)); m_order << toSong(v); } if (m_index < 0) { m_index = 0; m_started = false; resume(); } emit queueChanged(); saveState(); }
void Music::enqueue(const QVariantList &songs) { for (const QVariant &v : songs) { m_queue << toSong(v); m_order << toSong(v); } if (m_index < 0) { m_index = 0; m_started = false; resume(); } emit queueChanged(); saveState(); }
void Music::jump(int i) { if (i < 0 || i >= m_queue.size()) return; m_index = i; m_pos = 0; m_started = false; emit queueChanged(); resume(); saveState(); }
void Music::removeAt(int i) {
    if (i < 0 || i >= m_queue.size()) return;
    m_order.removeOne(m_queue[i]); m_queue.removeAt(i);
    if (i < m_index) --m_index;
    else if (i == m_index) { if (m_queue.isEmpty()) { clearQueue(); return; } m_index = qMin(m_index, int(m_queue.size()) - 1); m_started = false; if (m_playing) resume(); }
    emit queueChanged(); saveState();
}
void Music::moveTo(int from, int to) {
    if (from < 0 || to < 0 || from >= m_queue.size() || to >= m_queue.size() || from == to) return;
    m_queue.move(from, to);
    if (m_index == from) m_index = to; else if (from < m_index && to >= m_index) --m_index; else if (from > m_index && to <= m_index) ++m_index;
    emit queueChanged(); saveState();
}
void Music::clearQueue() {
    const char *stop[] = { "stop", nullptr }; mpv_command_async(m_mpv, 0, stop);
    m_queue.clear(); m_order.clear(); m_index = -1; m_pos = m_dur = 0; m_playing = false; m_started = false; m_lyrics.clear();
    m_keep.reset(); emit queueChanged(); emit stateChanged(); emit lyricsChanged(); saveState();
    if (m_mpris) m_mpris->changed({ "PlaybackStatus", "Metadata" });
}

// ---- playing
void Music::resume() {
    if (m_index < 0) { if (!m_queue.isEmpty()) m_index = 0; else return; }
    if (!m_mpris) m_mpris = new Mpris(this);
    if (!m_started) {
        const QByteArray p = QFile::encodeName(song()["path"].toString()), opts = "start=" + QByteArray::number(m_pos, 'f', 2);
        const char *c[] = { "loadfile", p.constData(), "replace", "-1", opts.constData(), nullptr };
        mpv_command(m_mpv, c); m_started = true; loadLyrics();
        if (m_mpris) m_mpris->changed({ "Metadata", "CanGoNext", "CanGoPrevious", "CanPlay", "CanPause", "CanSeek" });
    }
    int no = 0; mpv_set_property(m_mpv, "pause", MPV_FORMAT_FLAG, &no);
}
void Music::pause() { int yes = 1; mpv_set_property(m_mpv, "pause", MPV_FORMAT_FLAG, &yes); }
void Music::toggle() { if (m_playing) pause(); else resume(); }
void Music::next() {
    if (m_queue.isEmpty()) return;
    if (m_index + 1 >= m_queue.size()) { if (m_repeat != "all") { pause(); seek(0); return; } m_index = 0; } else ++m_index;
    m_pos = 0; m_started = false; emit queueChanged(); resume(); saveState();
}
void Music::previous() {
    if (m_queue.isEmpty()) return;
    if (m_pos > 4 || m_index == 0) { seek(0); return; }
    --m_index; m_pos = 0; m_started = false; emit queueChanged(); resume(); saveState();
}
void Music::seek(double s) {
    s = qMax(0.0, s); m_pos = s;
    if (!m_started) { emit positionChanged(); return; }
    const QByteArray v = QByteArray::number(s, 'f', 3); const char *c[] = { "seek", v.constData(), "absolute", nullptr }; mpv_command_async(m_mpv, 0, c);
    emit positionChanged(); emit seeked(qint64(s * 1e6));
}
void Music::finished() {
    if (m_repeat == "one") { m_pos = 0; m_started = false; resume(); return; }
    if (m_index + 1 < m_queue.size() || m_repeat == "all") next();
    else { m_started = false; m_pos = 0; m_playing = false; m_index = 0; emit queueChanged(); emit stateChanged(); emit positionChanged(); if (m_mpris) m_mpris->changed({ "PlaybackStatus", "Metadata" }); m_idle.start(); }
}
void Music::setVolume(double v) { m_vol = qBound(0.0, v, 100.0); mpv_set_property(m_mpv, "volume", MPV_FORMAT_DOUBLE, &m_vol); emit stateChanged(); if (m_mpris) m_mpris->changed({ "Volume" }); saveState(); }
void Music::setShuffle(bool s) {
    if (s == m_shuffle) return; m_shuffle = s;
    if (m_index >= 0) {
        const QVariant cur = m_queue[m_index];
        if (s) { m_order = m_queue; QVariantList rest = m_queue; rest.removeAt(m_index); std::shuffle(rest.begin(), rest.end(), *QRandomGenerator::global()); m_queue = QVariantList{ cur } + rest; m_index = 0; }
        else if (!m_order.isEmpty()) { m_queue = m_order; m_index = qMax(0, int(m_queue.indexOf(cur))); }
        emit queueChanged();
    }
    emit stateChanged(); if (m_mpris) m_mpris->changed({ "Shuffle" }); saveState();
}
void Music::setRepeat(const QString &r) { m_repeat = r; emit stateChanged(); if (m_mpris) m_mpris->changed({ "LoopStatus" }); saveState(); }
void Music::raise() { QProcess::startDetached(QCoreApplication::applicationFilePath(), { "--music" }); }

// timed words from a .lrc next to the song, or words kept inside it
void Music::loadLyrics() {
    m_lyrics.clear();
    const QString p = song()["path"].toString(); QString text;
    QFile f(p.left(p.lastIndexOf('.')) + ".lrc");
    if (f.open(QIODevice::ReadOnly)) text = QString::fromUtf8(f.readAll());
    else { TagLib::FileRef r(QFile::encodeName(p).constData(), false); if (!r.isNull()) { const TagLib::PropertyMap pm = r.properties(); for (const char *k : { "LYRICS", "UNSYNCEDLYRICS" }) if (pm.contains(k) && !pm[k].isEmpty()) { text = q(pm[k].front()); break; } } }
    static const QRegularExpression stamp(R"(\[(\d+):(\d+(?:[.:]\d+)?)\])");
    for (const QString &line : text.split('\n')) {
        QList<double> at; auto it = stamp.globalMatch(line); int end = 0;
        while (it.hasNext()) { const auto m = it.next(); if (m.capturedStart() != end) break; at << m.captured(1).toInt() * 60 + m.captured(2).replace(':', '.').toDouble(); end = m.capturedEnd(); }
        const QString words = line.mid(end).trimmed();
        if (at.isEmpty()) { if (!line.startsWith('[') && !line.trimmed().isEmpty()) m_lyrics << QVariantMap{ { "t", -1 }, { "text", line.trimmed() } }; }
        else for (double t : at) m_lyrics << QVariantMap{ { "t", t }, { "text", words } };
    }
    std::stable_sort(m_lyrics.begin(), m_lyrics.end(), [](const QVariant &a, const QVariant &b) { return a.toMap()["t"].toDouble() < b.toMap()["t"].toDouble(); });
    emit lyricsChanged();
}

void Music::events() {
    while (m_mpv) {
        mpv_event *e = mpv_wait_event(m_mpv, 0);
        if (e->event_id == MPV_EVENT_NONE) break;
        if (e->event_id == MPV_EVENT_END_FILE) { auto *f = static_cast<mpv_event_end_file *>(e->data); if (f->reason == MPV_END_FILE_REASON_EOF) QTimer::singleShot(0, this, &Music::finished); else if (f->reason == MPV_END_FILE_REASON_ERROR) QTimer::singleShot(0, this, [this] { if (m_index + 1 < m_queue.size()) next(); }); continue; }
        if (e->event_id != MPV_EVENT_PROPERTY_CHANGE) continue;
        auto *p = static_cast<mpv_event_property *>(e->data); const QByteArray n = p->name;
        const double v = p->format == MPV_FORMAT_DOUBLE ? *static_cast<double *>(p->data) : 0;
        if (n == "time-pos") { if (p->format == MPV_FORMAT_DOUBLE && m_started) { m_pos = v; emit positionChanged(); static int tick = 0; if (++tick % 200 == 0) saveState(); } }
        else if (n == "duration") { if (p->format == MPV_FORMAT_DOUBLE) { m_dur = v; emit stateChanged(); if (m_mpris) m_mpris->changed({ "Metadata" }); } }
        else if (n == "pause" || n == "idle-active") {
            int paused = 1, idle = 1; mpv_get_property(m_mpv, "pause", MPV_FORMAT_FLAG, &paused); mpv_get_property(m_mpv, "idle-active", MPV_FORMAT_FLAG, &idle);
            const bool playing = !paused && !idle && m_started;
            if (playing != m_playing) {
                m_playing = playing; emit stateChanged(); if (m_mpris) m_mpris->changed({ "PlaybackStatus" });
                if (playing) { m_idle.stop(); if (!m_keep) m_keep = std::make_unique<QEventLoopLocker>(); } else { m_idle.start(); saveState(); }
            }
        }
    }
}

#include "music.moc"
