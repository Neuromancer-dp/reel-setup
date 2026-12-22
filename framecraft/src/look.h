#pragma once
#include <QFileSystemWatcher>
#include <QObject>
#include <QTimer>
#include <QVariantMap>
#include <QJSValue>
#include <QtQml/qqmlregistration.h>
// Reel's colours and shape, live: change the theme in Reel and the app follows
class Look : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QVariantMap colors MEMBER m_colors NOTIFY colorsChanged)
    Q_PROPERTY(QVariantMap settings MEMBER m_settings NOTIFY settingsChanged)
public:
    explicit Look(QObject *parent = nullptr);
signals:
    void colorsChanged(); void settingsChanged();
private:
    void read();
    QString m_dir; QVariantMap m_colors, m_settings; QFileSystemWatcher m_watch; QTimer m_soon;
};
// The app's own settings, ~/.config/framecraft/config.json
class Conf : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QVariantMap all MEMBER m_all NOTIFY changed)
public:
    explicit Conf(QObject *parent = nullptr);
    ~Conf() override;
    Q_INVOKABLE void set(const QString &key, const QVariant &v);
signals:
    void changed();
private:
    void save();
    QString m_file; QVariantMap m_all; QTimer m_soon; bool m_dirty = false;
};
