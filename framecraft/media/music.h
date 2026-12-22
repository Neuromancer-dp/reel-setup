#pragma once
#include <QEventLoopLocker>
#include <QObject>
#include <QTimer>
#include <QVariant>
#include <QtQml/qqmlregistration.h>
#include <memory>
#include <mpv/client.h>

// The songs in the music folders, and the one player every window shares.
// It belongs to the program, not a window, so music carries on when windows close.
class Music : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QVariantList songs READ songs NOTIFY libraryChanged)
    Q_PROPERTY(QVariantList albums READ albums NOTIFY libraryChanged)
    Q_PROPERTY(QVariantList artists READ artists NOTIFY libraryChanged)
    Q_PROPERTY(QStringList folders READ folders NOTIFY libraryChanged)
    Q_PROPERTY(bool scanning READ scanning NOTIFY scanningChanged)
    Q_PROPERTY(QVariantList queue READ queue NOTIFY queueChanged)
    Q_PROPERTY(int index READ index NOTIFY queueChanged)
    Q_PROPERTY(QVariantMap song READ song NOTIFY queueChanged)
    Q_PROPERTY(bool playing READ playing NOTIFY stateChanged)
    Q_PROPERTY(double position READ position NOTIFY positionChanged)
    Q_PROPERTY(double duration READ duration NOTIFY stateChanged)
    Q_PROPERTY(double volume READ volume WRITE setVolume NOTIFY stateChanged)
    Q_PROPERTY(bool shuffle READ shuffle WRITE setShuffle NOTIFY stateChanged)
    Q_PROPERTY(QString repeat READ repeat WRITE setRepeat NOTIFY stateChanged)    // off, all, one
    Q_PROPERTY(QVariantList lyrics READ lyrics NOTIFY lyricsChanged)              // [{t, text}], t is -1 when not timed
public:
    explicit Music(QObject *parent = nullptr);
    ~Music() override;
    QVariantList songs() const { return m_songs; }
    QVariantList albums() const { return m_albums; }
    QVariantList artists() const { return m_artists; }
    QStringList folders() const { return m_folders; }
    bool scanning() const { return m_scanning; }
    QVariantList queue() const { return m_queue; }
    int index() const { return m_index; }
    QVariantMap song() const { return m_index >= 0 && m_index < m_queue.size() ? m_queue[m_index].toMap() : QVariantMap(); }
    bool playing() const { return m_playing; }
    double position() const { return m_pos; }
    double duration() const { return m_dur; }
    double volume() const { return m_vol; }
    void setVolume(double v);
    bool shuffle() const { return m_shuffle; }
    void setShuffle(bool s);
    QString repeat() const { return m_repeat; }
    void setRepeat(const QString &r);
    QVariantList lyrics() const { return m_lyrics; }

    Q_INVOKABLE void rescan();
    Q_INVOKABLE void addFolder(const QString &dir);
    Q_INVOKABLE void removeFolder(const QString &dir);
    Q_INVOKABLE void play(const QVariantList &songs, int start);   // songs from the library, or file paths
    Q_INVOKABLE void playFile(const QString &file);                // that file, then the rest of its folder
    Q_INVOKABLE void playNext(const QVariantList &songs);
    Q_INVOKABLE void enqueue(const QVariantList &songs);
    Q_INVOKABLE void jump(int i);
    Q_INVOKABLE void removeAt(int i);
    Q_INVOKABLE void moveTo(int from, int to);
    Q_INVOKABLE void clearQueue();
    Q_INVOKABLE void toggle();
    Q_INVOKABLE void pause();
    Q_INVOKABLE void resume();
    Q_INVOKABLE void next();
    Q_INVOKABLE void previous();
    Q_INVOKABLE void seek(double seconds);
    Q_INVOKABLE QVariantList songsOf(const QString &key, const QString &what) const;   // what: album, artist
    Q_INVOKABLE QVariantMap describe(const QString &file) const;                       // tags of any file
    void raise();                                                                     // a window showing the music
signals:
    void libraryChanged(); void scanningChanged(); void queueChanged(); void stateChanged(); void positionChanged(); void lyricsChanged();
    void seeked(qint64 us);
private:
    void events();
    void load();
    void loadLyrics();
    void group();
    void saveState();
    void setFolders(const QStringList &l);
    void finished();
    QVariantMap toSong(const QVariant &v) const;
    mpv_handle *m_mpv = nullptr;
    QVariantList m_songs, m_albums, m_artists, m_queue, m_order, m_lyrics;
    QStringList m_folders;
    bool m_scanning = false, m_playing = false, m_shuffle = false, m_started = false;
    int m_index = -1; double m_pos = 0, m_dur = 0, m_vol = 80; QString m_repeat = "off";
    std::unique_ptr<QEventLoopLocker> m_keep;   // holds the program open while music plays
    QTimer m_idle;
    class Mpris *m_mpris = nullptr;
};
