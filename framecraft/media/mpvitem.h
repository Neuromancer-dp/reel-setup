#pragma once
#include <QQuickFramebufferObject>
#include <QProcess>
#include <QtQml/qqmlregistration.h>
#include <mpv/client.h>
#include <mpv/render_gl.h>

// A video (or song) played by mpv, drawn straight into the window
class MpvItem : public QQuickFramebufferObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString source READ source WRITE setSource NOTIFY sourceChanged)
    Q_PROPERTY(bool paused READ paused WRITE setPaused NOTIFY stateChanged)
    Q_PROPERTY(double position READ position NOTIFY positionChanged)
    Q_PROPERTY(double duration READ duration NOTIFY stateChanged)
    Q_PROPERTY(double volume READ volume WRITE setVolume NOTIFY stateChanged)
    Q_PROPERTY(bool muted READ muted WRITE setMuted NOTIFY stateChanged)
    Q_PROPERTY(double speed READ speed WRITE setSpeed NOTIFY stateChanged)
    Q_PROPERTY(bool loop READ loop WRITE setLoop NOTIFY stateChanged)
    Q_PROPERTY(QVariantList tracks READ tracks NOTIFY tracksChanged)
    Q_PROPERTY(QSize videoSize READ videoSize NOTIFY tracksChanged)
    Q_PROPERTY(bool ended READ ended NOTIFY stateChanged)
    Q_PROPERTY(bool buffering READ buffering NOTIFY stateChanged)
    Q_PROPERTY(QString error READ error NOTIFY stateChanged)
public:
    explicit MpvItem(QQuickItem *parent = nullptr);
    ~MpvItem() override;
    Renderer *createRenderer() const override;
    mpv_handle *mpv() const { return m_mpv; }
    QString source() const { return m_source; }
    void setSource(const QString &s);
    bool paused() const { return m_paused; }
    void setPaused(bool p);
    double position() const { return m_pos; }
    double duration() const { return m_dur; }
    double volume() const { return m_vol; }
    void setVolume(double v);
    bool muted() const { return m_muted; }
    void setMuted(bool m);
    double speed() const { return m_speed; }
    void setSpeed(double s);
    bool loop() const { return m_loop; }
    void setLoop(bool l);
    QVariantList tracks() const { return m_tracks; }
    QSize videoSize() const { return m_size; }
    bool ended() const { return m_ended; }
    bool buffering() const { return m_buffering; }
    QString error() const { return m_error; }

    Q_INVOKABLE void seek(double seconds, bool exact = false);
    Q_INVOKABLE void step(int frames);                     // one frame forward or back
    Q_INVOKABLE void setTrack(const QString &type, int id); // type: audio, sub; id 0 turns it off
    Q_INVOKABLE void addSubtitle(const QString &file);
    Q_INVOKABLE void saveFrame(const QString &file);     // the picture showing now, full size; frameSaved says how it went
    Q_INVOKABLE void stop();
    Q_INVOKABLE void drawingReady();     // the renderer is set up; a file can start now
signals:
    void sourceChanged(); void stateChanged(); void positionChanged(); void tracksChanged();
    void requestRender();
    void frameSaved(const QString &file, bool ok);
private:
    void events();
    void command(const QVariantList &args);
    mpv_handle *m_mpv = nullptr;
    QString m_source, m_error;
    bool m_paused = false, m_muted = false, m_loop = false, m_ended = false, m_buffering = false;
    double m_pos = 0, m_dur = 0, m_vol = 100, m_speed = 1;
    QVariantList m_tracks; QSize m_size; bool m_canDraw = false;
};

// ffmpeg jobs: cut, convert, take the sound out. One at a time per window is plenty.
class MediaJob : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool running READ running NOTIFY changed)
    Q_PROPERTY(double progress READ progress NOTIFY changed)
    Q_PROPERTY(QString title READ title NOTIFY changed)
public:
    explicit MediaJob(QObject *parent = nullptr) : QObject(parent) {}
    ~MediaJob() override { cancel(); }
    bool running() const { return m_p != nullptr; }
    double progress() const { return m_progress; }
    QString title() const { return m_title; }
    // what: trim (from, to, exact), mp4, webm, gif, mp3, frame
    Q_INVOKABLE void run(const QString &what, const QString &in, const QString &out, const QVariantMap &o);
    Q_INVOKABLE void cancel();
    Q_INVOKABLE QString freeName(const QString &dir, const QString &base, const QString &ext) const;
signals:
    void changed();
    void done(const QString &what, const QString &file, bool ok, const QString &why);
private:
    QProcess *m_p = nullptr; double m_progress = 0, m_len = 0; QString m_title;
};
