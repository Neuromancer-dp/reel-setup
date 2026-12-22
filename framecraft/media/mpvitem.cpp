#include "mpvitem.h"
#include <QFileInfo>
#include <QOpenGLContext>
#include <QOpenGLFramebufferObject>
#include <QQuickWindow>
#include <QQuickOpenGLUtils>
#include <QDir>
#include <clocale>

static void *glAddress(void *, const char *name) { QOpenGLContext *c = QOpenGLContext::currentContext(); return c ? reinterpret_cast<void *>(c->getProcAddress(name)) : nullptr; }

// Draws on the render thread; mpv says when there's a new frame
class MpvRenderer : public QQuickFramebufferObject::Renderer {
public:
    explicit MpvRenderer(MpvItem *i) : m_item(i) {}
    ~MpvRenderer() override { if (m_ctx) mpv_render_context_free(m_ctx); }
    QOpenGLFramebufferObject *createFramebufferObject(const QSize &size) override {
        if (!m_ctx) {
            mpv_opengl_init_params gl{ glAddress, nullptr };
            int adv = 1;
            mpv_render_param p[] = { { MPV_RENDER_PARAM_API_TYPE, const_cast<char *>(MPV_RENDER_API_TYPE_OPENGL) }, { MPV_RENDER_PARAM_OPENGL_INIT_PARAMS, &gl }, { MPV_RENDER_PARAM_ADVANCED_CONTROL, &adv }, { MPV_RENDER_PARAM_INVALID, nullptr } };
            const int err = mpv_render_context_create(&m_ctx, m_item->mpv(), p);
            if (err < 0) qWarning("mpv: no drawing: %s", mpv_error_string(err));
            if (err >= 0)
{ mpv_render_context_set_update_callback(m_ctx, [](void *i) { QMetaObject::invokeMethod(static_cast<MpvItem *>(i), "update", Qt::QueuedConnection); }, m_item); QMetaObject::invokeMethod(m_item, "drawingReady", Qt::QueuedConnection); }
        }
        return QQuickFramebufferObject::Renderer::createFramebufferObject(size);
    }
    void render() override {
        if (!m_ctx) return;
        QOpenGLFramebufferObject *f = framebufferObject();
        mpv_opengl_fbo fbo{ int(f->handle()), f->width(), f->height(), 0 };
        int flip = 0;
        mpv_render_param p[] = { { MPV_RENDER_PARAM_OPENGL_FBO, &fbo }, { MPV_RENDER_PARAM_FLIP_Y, &flip }, { MPV_RENDER_PARAM_INVALID, nullptr } };
        mpv_render_context_render(m_ctx, p);
        QQuickOpenGLUtils::resetOpenGLState();
    }
private:
    MpvItem *m_item; mpv_render_context *m_ctx = nullptr;
};

MpvItem::MpvItem(QQuickItem *parent) : QQuickFramebufferObject(parent) {
    std::setlocale(LC_NUMERIC, "C");   // mpv needs it
    m_mpv = mpv_create();
    auto opt = [this](const char *k, const char *v) { mpv_set_option_string(m_mpv, k, v); };
    opt("vo", "libmpv"); opt("hwdec", "vaapi,auto-safe"); opt("keep-open", "yes"); opt("idle", "yes"); opt("input-default-bindings", "no"); opt("osc", "no");
    opt("config", "no"); opt("terminal", "no"); opt("sub-auto", "fuzzy"); opt("audio-display", "no"); opt("ytdl", "no");
    opt("screenshot-format", "png"); opt("sub-font", "Google Sans Flex"); opt("sub-border-size", "2.5"); opt("sub-font-size", "40"); opt("sub-margin-y", "70");
    if (qEnvironmentVariableIsSet("FRAMECRAFT_SILENT")) mpv_set_option_string(m_mpv, "ao", "null");   // for tests
    mpv_initialize(m_mpv);
    mpv_request_log_messages(m_mpv, "fatal");
    for (const char *p : { "time-pos", "duration", "pause", "volume", "mute", "speed", "track-list", "video-params/w", "video-params/h", "eof-reached", "paused-for-cache", "loop-file" })
        mpv_observe_property(m_mpv, 0, p, MPV_FORMAT_NODE);
    mpv_set_wakeup_callback(m_mpv, [](void *i) { QMetaObject::invokeMethod(static_cast<MpvItem *>(i), [i] { static_cast<MpvItem *>(i)->events(); }, Qt::QueuedConnection); }, this);
}
MpvItem::~MpvItem() { if (m_mpv) { mpv_set_wakeup_callback(m_mpv, nullptr, nullptr); mpv_terminate_destroy(m_mpv); } }
QQuickFramebufferObject::Renderer *MpvItem::createRenderer() const { window()->setPersistentGraphics(true); return new MpvRenderer(const_cast<MpvItem *>(this)); }

void MpvItem::command(const QVariantList &args) {
    QList<QByteArray> keep; QList<const char *> c;
    for (const QVariant &a : args) { keep << a.toString().toUtf8(); }
    for (const QByteArray &k : keep) c << k.constData();
    c << nullptr;
    mpv_command_async(m_mpv, 0, c.data());
}
void MpvItem::setSource(const QString &s) {
    if (s == m_source) return;
    m_source = s; m_error.clear(); m_ended = false; m_pos = 0; m_dur = 0;
    if (s.isEmpty()) command({ "stop" }); else if (m_canDraw) command({ "loadfile", s, "replace" });
    emit sourceChanged(); emit stateChanged(); emit positionChanged();
}
void MpvItem::setPaused(bool p) { if (m_ended && !p) { seek(0, true); m_ended = false; } int v = p; mpv_set_property_async(m_mpv, 0, "pause", MPV_FORMAT_FLAG, &v); }
void MpvItem::setVolume(double v) { v = qBound(0.0, v, 130.0); mpv_set_property_async(m_mpv, 0, "volume", MPV_FORMAT_DOUBLE, &v); }
void MpvItem::setMuted(bool m) { int v = m; mpv_set_property_async(m_mpv, 0, "mute", MPV_FORMAT_FLAG, &v); }
void MpvItem::setSpeed(double s) { s = qBound(0.25, s, 4.0); mpv_set_property_async(m_mpv, 0, "speed", MPV_FORMAT_DOUBLE, &s); }
void MpvItem::setLoop(bool l) { mpv_set_property_string(m_mpv, "loop-file", l ? "inf" : "no"); }
void MpvItem::seek(double s, bool exact) { command({ "seek", QString::number(qMax(0.0, s), 'f', 3), "absolute", exact ? "exact" : "keyframes" }); }
void MpvItem::step(int f) { command({ f > 0 ? "frame-step" : "frame-back-step" }); }
void MpvItem::setTrack(const QString &type, int id) { const QByteArray k = type == "audio" ? "aid" : "sid"; const QByteArray v = id <= 0 ? "no" : QByteArray::number(id); mpv_set_property_string(m_mpv, k, v); }
void MpvItem::addSubtitle(const QString &f) { command({ "sub-add", f, "select" }); }
void MpvItem::saveFrame(const QString &f) {
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p, f](int code) { p->deleteLater(); emit frameSaved(f, code == 0 && QFileInfo(f).size() > 0); });
    p->start("ffmpeg", { "-hide_banner", "-nostdin", "-v", "error", "-y", "-ss", QString::number(m_pos, 'f', 3), "-i", m_source, "-frames:v", "1", "-update", "1", f });
}
void MpvItem::stop() { setSource({}); }
void MpvItem::drawingReady() { if (m_canDraw) return; m_canDraw = true; if (!m_source.isEmpty()) command({ "loadfile", m_source, "replace" }); }

static QVariant fromNode(const mpv_node *n) {
    switch (n->format) {
    case MPV_FORMAT_STRING: return QString::fromUtf8(n->u.string);
    case MPV_FORMAT_FLAG: return bool(n->u.flag);
    case MPV_FORMAT_INT64: return qlonglong(n->u.int64);
    case MPV_FORMAT_DOUBLE: return n->u.double_;
    case MPV_FORMAT_NODE_ARRAY: { QVariantList l; for (int i = 0; i < n->u.list->num; ++i) l << fromNode(&n->u.list->values[i]); return l; }
    case MPV_FORMAT_NODE_MAP: { QVariantMap m; for (int i = 0; i < n->u.list->num; ++i) m[QString::fromUtf8(n->u.list->keys[i])] = fromNode(&n->u.list->values[i]); return m; }
    default: return {};
    }
}
void MpvItem::events() {
    while (m_mpv) {
        mpv_event *e = mpv_wait_event(m_mpv, 0);
        if (e->event_id == MPV_EVENT_NONE) break;
        if (e->event_id == MPV_EVENT_LOG_MESSAGE) { auto *l = static_cast<mpv_event_log_message *>(e->data); qWarning("mpv %s: %s", l->prefix, QByteArray(l->text).trimmed().constData()); continue; }
        if (e->event_id == MPV_EVENT_END_FILE) { auto *f = static_cast<mpv_event_end_file *>(e->data); if (f->reason == MPV_END_FILE_REASON_ERROR) { m_error = QString::fromUtf8(mpv_error_string(f->error)); emit stateChanged(); } }
        if (e->event_id != MPV_EVENT_PROPERTY_CHANGE) continue;
        auto *p = static_cast<mpv_event_property *>(e->data);
        const QByteArray name = p->name; const QVariant v = p->format == MPV_FORMAT_NODE ? fromNode(static_cast<mpv_node *>(p->data)) : QVariant();
        if (name == "time-pos") { m_pos = v.toDouble(); emit positionChanged(); continue; }
        if (name == "duration") m_dur = v.toDouble();
        else if (name == "pause") m_paused = v.toBool();
        else if (name == "volume") m_vol = v.toDouble();
        else if (name == "mute") m_muted = v.toBool();
        else if (name == "speed") m_speed = v.isValid() ? v.toDouble() : 1;
        else if (name == "eof-reached") m_ended = v.toBool();
        else if (name == "paused-for-cache") m_buffering = v.toBool();
        else if (name == "loop-file") m_loop = v.toString() == "inf" || v.toBool();
        else if (name == "track-list") { m_tracks = v.toList(); emit tracksChanged(); continue; }
        else if (name == "video-params/w" || name == "video-params/h") { if (name.endsWith('w')) m_size.setWidth(v.toInt()); else m_size.setHeight(v.toInt()); emit tracksChanged(); continue; }
        emit stateChanged();
    }
}

// ---- ffmpeg
QString MediaJob::freeName(const QString &dir, const QString &base, const QString &ext) const {
    QString p = dir + "/" + base + ext; for (int i = 2; QFileInfo::exists(p); ++i) p = QString("%1/%2 (%3)%4").arg(dir, base).arg(i).arg(ext);
    return p;
}
void MediaJob::cancel() { if (m_p) { m_p->disconnect(); m_p->kill(); m_p->waitForFinished(1000); m_p->deleteLater(); m_p = nullptr; emit changed(); } }
void MediaJob::run(const QString &what, const QString &in, const QString &out, const QVariantMap &o) {
    if (m_p) return;
    const double from = o.value("from", 0).toDouble(), to = o.value("to", 0).toDouble(), len = o.value("length", 0).toDouble();
    QStringList a{ "-hide_banner", "-nostdin", "-y", "-progress", "pipe:1", "-nostats" };
    if (from > 0) a << "-ss" << QString::number(from, 'f', 3);
    a << "-i" << in;
    if (to > from) a << "-t" << QString::number(to - from, 'f', 3);
    m_len = to > from ? to - from : qMax(0.0, len - from);
    if (what == "trim") { if (o.value("exact").toBool()) a << "-c:v" << "libx264" << "-crf" << "18" << "-preset" << "fast" << "-c:a" << "aac" << "-b:a" << "192k"; else a << "-c" << "copy" << "-avoid_negative_ts" << "make_zero"; a << "-map" << "0" << "-map" << "-0:d?"; }
    else if (what == "mp4") a << "-c:v" << "libx264" << "-crf" << "23" << "-preset" << "medium" << "-pix_fmt" << "yuv420p" << "-c:a" << "aac" << "-b:a" << "160k" << "-movflags" << "+faststart";
    else if (what == "webm") a << "-c:v" << "libvpx-vp9" << "-crf" << "33" << "-b:v" << "0" << "-row-mt" << "1" << "-c:a" << "libopus" << "-b:a" << "128k";
    else if (what == "gif") a << "-vf" << "fps=12,scale='min(640,iw)':-2:flags=lanczos,split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4" << "-loop" << "0";
    else if (what == "mp3") a << "-vn" << "-c:a" << "libmp3lame" << "-q:a" << "2";
    a << out;
    m_p = new QProcess(this); m_progress = 0;
    m_title = QStringList{ "trim", "Cutting", "mp4", "Making an MP4", "webm", "Making a WebM", "gif", "Making a GIF", "mp3", "Taking the sound out" }.value(QStringList{ "trim", "mp4", "webm", "gif", "mp3" }.indexOf(what) * 2 + 1, "Working");
    connect(m_p, &QProcess::readyReadStandardOutput, this, [this] {
        while (m_p && m_p->canReadLine()) { const QByteArray l = m_p->readLine().trimmed(); if (l.startsWith("out_time_us=") && m_len > 0) { m_progress = qBound(0.0, l.mid(12).toDouble() / 1e6 / m_len, 1.0); emit changed(); } }
    });
    connect(m_p, &QProcess::finished, this, [this, what, out](int code, QProcess::ExitStatus st) {
        const QString err = QString::fromUtf8(m_p->readAllStandardError()).trimmed().split('\n').last();
        m_p->deleteLater(); m_p = nullptr; emit changed();
        const bool ok = code == 0 && st == QProcess::NormalExit && QFileInfo(out).size() > 0;
        if (!ok) QFile::remove(out);
        emit done(what, out, ok, ok ? QString() : err.isEmpty() ? "ffmpeg stopped" : err);
    });
    m_p->start("ffmpeg", a);
    emit changed();
}
