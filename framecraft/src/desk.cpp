// gio uses "signals" as a name, so Qt's own words are switched off here
#define QT_NO_KEYWORDS
#undef signals
#include <gio/gdesktopappinfo.h>
#include <gio/gio.h>
#include "desk.h"
#include <QDir>
#include <QFile>
#include <QProcess>
#include <QTimer>
static QString str(char *s) { const QString q = QString::fromUtf8(s); g_free(s); return q; }
static GVolumeMonitor *monitor() { static GVolumeMonitor *m = g_volume_monitor_get(); return m; }

Desk::Desk(QObject *parent) : QObject(parent) {
    auto *soon = new QTimer(this); soon->setSingleShot(true); soon->setInterval(80);
    connect(soon, &QTimer::timeout, this, &Desk::refresh);
    for (const char *s : { "mount-added", "mount-removed", "mount-changed", "volume-added", "volume-removed", "volume-changed" })
        g_signal_connect_swapped(monitor(), s, G_CALLBACK(+[](QTimer *t) { t->start(); }), soon);
    soon->start();
}
static QString mountPath(GMount *m) { GFile *f = g_mount_get_root(m); const QString p = str(g_file_get_path(f)); g_object_unref(f); return p; }
static QString volId(GVolume *v) { QString i = str(g_volume_get_identifier(v, "unix-device")); if (i.isEmpty()) i = str(g_volume_get_identifier(v, "uuid")); return i.isEmpty() ? str(g_volume_get_name(v)) : i; }
void Desk::refresh() {
    QVariantList l;
    auto kind = [](GIcon *i) { QString s = i ? str(g_icon_to_string(i)) : QString(); if (i) g_object_unref(i); return s.contains("phone") ? "phone" : s.contains("usb") || s.contains("removable") ? "usb" : s.contains("flash") || s.contains("sd") ? "sd" : s.contains("optical") ? "disc" : s.contains("remote") || s.contains("network") ? "cloud" : "disk"; };
    GList *vs = g_volume_monitor_get_volumes(monitor());
    for (GList *i = vs; i; i = i->next) {
        GVolume *v = G_VOLUME(i->data); GMount *m = g_volume_get_mount(v);
        l << QVariantMap{ { "id", volId(v) }, { "name", str(g_volume_get_name(v)) }, { "kind", kind(g_volume_get_icon(v)) }, { "path", m ? mountPath(m) : QString() }, { "eject", m && (g_mount_can_unmount(m) || g_mount_can_eject(m)) } };
        if (m) g_object_unref(m);
    }
    g_list_free_full(vs, g_object_unref);
    GList *ms = g_volume_monitor_get_mounts(monitor());
    for (GList *i = ms; i; i = i->next) {
        GMount *m = G_MOUNT(i->data); GVolume *v = g_mount_get_volume(m);
        if (v) { g_object_unref(v); continue; }
        const QString p = mountPath(m);
        if (p.isEmpty() || g_mount_is_shadowed(m)) continue;
        l << QVariantMap{ { "id", p }, { "name", str(g_mount_get_name(m)) }, { "kind", kind(g_mount_get_icon(m)) }, { "path", p }, { "eject", bool(g_mount_can_unmount(m)) } };
    }
    g_list_free_full(ms, g_object_unref);
    if (l != m_drives) { m_drives = l; Q_EMIT drivesChanged(); }
}
static GVolume *findVolume(const QString &id) {
    GVolume *r = nullptr; GList *vs = g_volume_monitor_get_volumes(monitor());
    for (GList *i = vs; i; i = i->next) if (!r && volId(G_VOLUME(i->data)) == id) r = G_VOLUME(g_object_ref(i->data));
    g_list_free_full(vs, g_object_unref); return r;
}
void Desk::mount(const QString &id) {
    GVolume *v = findVolume(id); if (!v) return;
    GMountOperation *op = g_mount_operation_new();
    g_volume_mount(v, G_MOUNT_MOUNT_NONE, op, nullptr, +[](GObject *o, GAsyncResult *r, gpointer d) {
        auto *self = static_cast<Desk *>(d); GError *e = nullptr;
        if (g_volume_mount_finish(G_VOLUME(o), r, &e)) { if (GMount *m = g_volume_get_mount(G_VOLUME(o))) { Q_EMIT self->mounted(mountPath(m)); g_object_unref(m); } }
        else { if (e->code != G_IO_ERROR_FAILED_HANDLED) Q_EMIT self->message("Couldn't open the drive: " + QString::fromUtf8(e->message), true); g_error_free(e); }
        g_object_unref(o);
    }, this);
    g_object_unref(op);
}
void Desk::eject(const QString &id) {
    GMount *m = nullptr;
    if (GVolume *v = findVolume(id)) { m = g_volume_get_mount(v); g_object_unref(v); }
    else { GList *ms = g_volume_monitor_get_mounts(monitor()); for (GList *i = ms; i; i = i->next) if (!m && mountPath(G_MOUNT(i->data)) == id) m = G_MOUNT(g_object_ref(i->data)); g_list_free_full(ms, g_object_unref); }
    if (!m) return;
    struct D { Desk *self; QString name; bool ej; };
    auto *d = new D{ this, str(g_mount_get_name(m)), bool(g_mount_can_eject(m)) };
    auto done = +[](GObject *o, GAsyncResult *r, gpointer p) {
        auto *d = static_cast<D *>(p); GError *e = nullptr;
        const bool ok = d->ej ? g_mount_eject_with_operation_finish(G_MOUNT(o), r, &e) : g_mount_unmount_with_operation_finish(G_MOUNT(o), r, &e);
        if (ok) Q_EMIT d->self->message(d->name + " is safe to remove", false);
        else { Q_EMIT d->self->message(e->code == G_IO_ERROR_BUSY ? d->name + " is still being used by something" : "Couldn't eject " + d->name + ": " + QString::fromUtf8(e->message), true); g_error_free(e); }
        delete d; g_object_unref(o);
    };
    GMountOperation *op = g_mount_operation_new();
    if (d->ej) g_mount_eject_with_operation(m, G_MOUNT_UNMOUNT_NONE, op, nullptr, done, d); else g_mount_unmount_with_operation(m, G_MOUNT_UNMOUNT_NONE, op, nullptr, done, d);
    g_object_unref(op);
}

QString Desk::typeOf(const QString &path) {
    GFile *f = g_file_new_for_path(QFile::encodeName(path).constData()); QString t;
    if (GFileInfo *i = g_file_query_info(f, G_FILE_ATTRIBUTE_STANDARD_CONTENT_TYPE, G_FILE_QUERY_INFO_NONE, nullptr, nullptr)) { t = QString::fromUtf8(g_file_info_get_content_type(i)); g_object_unref(i); }
    g_object_unref(f); return t;
}
static QVariantMap app(GAppInfo *a) {
    QString icon; if (GIcon *i = g_app_info_get_icon(a)) icon = str(g_icon_to_string(i));
    return { { "id", QString::fromUtf8(g_app_info_get_id(a)) }, { "name", QString::fromUtf8(g_app_info_get_display_name(a)) }, { "icon", icon } };
}
static bool mine(GAppInfo *a) { return QString::fromUtf8(g_app_info_get_id(a)) == "framecraft.desktop"; }
QVariantList Desk::appsFor(const QString &path) const {
    QVariantList l; const QByteArray t = typeOf(path).toUtf8(); if (t.isEmpty()) return l;
    QString first;
    if (GAppInfo *d = g_app_info_get_default_for_type(t.constData(), FALSE)) { if (!mine(d)) { l << app(d); first = QString::fromUtf8(g_app_info_get_id(d)); } g_object_unref(d); }
    GList *as = g_app_info_get_all_for_type(t.constData());
    for (GList *i = as; i; i = i->next) { GAppInfo *a = G_APP_INFO(i->data); if (!mine(a) && g_app_info_should_show(a) && QString::fromUtf8(g_app_info_get_id(a)) != first) l << app(a); }
    g_list_free_full(as, g_object_unref);
    return l;
}
QVariantList Desk::allApps() const {
    QVariantList l; GList *as = g_app_info_get_all();
    for (GList *i = as; i; i = i->next) { GAppInfo *a = G_APP_INFO(i->data); if (!mine(a) && g_app_info_should_show(a)) l << app(a); }
    g_list_free_full(as, g_object_unref);
    std::sort(l.begin(), l.end(), [](const QVariant &a, const QVariant &b) { return a.toMap()["name"].toString().compare(b.toMap()["name"].toString(), Qt::CaseInsensitive) < 0; });
    return l;
}
static void launch(GAppInfo *a, const QStringList &paths) {
    if (G_IS_DESKTOP_APP_INFO(a) && g_desktop_app_info_get_boolean(G_DESKTOP_APP_INFO(a), "Terminal")) {     // gio doesn't know kitty
        QStringList c = QProcess::splitCommand(QString::fromUtf8(g_app_info_get_commandline(a))), out; bool put = false;
        for (const QString &w : std::as_const(c)) { if (w == "%f" || w == "%F" || w == "%u" || w == "%U") { out += paths; put = true; } else if (w.size() != 2 || w[0] != '%') out << w; }
        if (!put) out += paths;
        const QString t = QDir::homePath() + "/.config/quickshell/reel/scripts/term.sh";
        QProcess::startDetached(QFile::exists(t) ? t : QStringLiteral("kitty"), QStringList{ "-e" } + out, QDir::homePath());
        return;
    }
    GList *u = nullptr;
    for (const QString &p : paths) { GFile *f = g_file_new_for_path(QFile::encodeName(p).constData()); u = g_list_append(u, g_file_get_uri(f)); g_object_unref(f); }
    GAppLaunchContext *x = g_app_launch_context_new();
    g_app_launch_context_unsetenv(x, "QT_WAYLAND_DISABLE_WINDOWDECORATION");
    GError *e = nullptr;
    if (!g_app_info_launch_uris(a, u, x, &e) && e) { qWarning("%s", e->message); g_error_free(e); }
    g_object_unref(x); g_list_free_full(u, g_free);
}
bool Desk::open(const QStringList &paths) {
    QHash<QString, QStringList> by;
    for (const QString &p : paths) {
        GAppInfo *d = g_app_info_get_default_for_type(typeOf(p).toUtf8().constData(), FALSE);
        if (d && mine(d)) { g_object_unref(d); d = nullptr; }
        if (!d) { const QVariantList l = appsFor(p); if (l.isEmpty()) { if (paths.size() == 1) return false; continue; } by[l.first().toMap()["id"].toString()] << p; continue; }
        by[QString::fromUtf8(g_app_info_get_id(d))] << p; g_object_unref(d);
    }
    for (auto i = by.begin(); i != by.end(); ++i) openWith(i.key(), i.value());
    return !by.isEmpty();
}
void Desk::openWith(const QString &id, const QStringList &paths) {
    if (GDesktopAppInfo *a = g_desktop_app_info_new(id.toUtf8().constData())) { launch(G_APP_INFO(a), paths); g_object_unref(a); }
    else Q_EMIT message("That app isn't installed any more", true);
}
void Desk::makeDefault(const QString &id, const QString &path) {
    if (GDesktopAppInfo *a = g_desktop_app_info_new(id.toUtf8().constData())) { g_app_info_set_as_default_for_type(G_APP_INFO(a), typeOf(path).toUtf8().constData(), nullptr); g_object_unref(a); }
}
