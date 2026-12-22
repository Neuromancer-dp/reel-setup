#include "look.h"
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>
#include <QStandardPaths>
static QVariantMap readMap(const QString &f) { QFile x(f); return x.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(x.readAll()).object().toVariantMap() : QVariantMap(); }
Look::Look(QObject *parent) : QObject(parent) {
    m_dir = QStandardPaths::writableLocation(QStandardPaths::GenericStateLocation) + "/reel";
    m_soon.setSingleShot(true); m_soon.setInterval(60);
    connect(&m_soon, &QTimer::timeout, this, &Look::read);
    connect(&m_watch, &QFileSystemWatcher::directoryChanged, &m_soon, qOverload<>(&QTimer::start));
    connect(&m_watch, &QFileSystemWatcher::fileChanged, &m_soon, qOverload<>(&QTimer::start));
    read();
}
void Look::read() {
    const QStringList files{ m_dir, m_dir + "/theme.json", m_dir + "/settings.json" };
    for (const QString &f : files) if (QFile::exists(f) && !m_watch.files().contains(f) && !m_watch.directories().contains(f)) m_watch.addPath(f);
    const QVariantMap c = readMap(files[1]).value("colors").toMap(), s = readMap(files[2]);
    if (!s.isEmpty() && s != m_settings) { m_settings = s; emit settingsChanged(); }
    if (!c.isEmpty() && c != m_colors) { m_colors = c; emit colorsChanged(); }
}
Conf::Conf(QObject *parent) : QObject(parent) {
    m_file = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/framecraft/config.json";
    m_all = readMap(m_file);
    m_soon.setSingleShot(true); m_soon.setInterval(400);
    connect(&m_soon, &QTimer::timeout, this, &Conf::save);
}
Conf::~Conf() { save(); }
void Conf::set(const QString &k, const QVariant &v0) {
    const QVariant v = v0.metaType().id() == qMetaTypeId<QJSValue>() ? v0.value<QJSValue>().toVariant() : v0;
    if (m_all.value(k) == v) return;
    m_all.insert(k, v); m_dirty = true; m_soon.start(); emit changed();
}
void Conf::save() {
    if (!m_dirty) return;
    QDir().mkpath(m_file.section('/', 0, -2));
    QSaveFile f(m_file);
    if (f.open(QIODevice::WriteOnly)) { f.write(QJsonDocument(QJsonObject::fromVariantMap(m_all)).toJson()); m_dirty = !f.commit(); }
}
