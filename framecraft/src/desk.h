#pragma once
#include <QObject>
#include <QVariant>
#include <QtQml/qqmlregistration.h>
// Installed apps and connected drives
class Desk : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QVariantList drives READ drives NOTIFY drivesChanged)
public:
    explicit Desk(QObject *parent = nullptr);
    QVariantList drives() const { return m_drives; }
    Q_INVOKABLE QVariantList appsFor(const QString &path) const;                 // the usual one first
    Q_INVOKABLE QVariantList allApps() const;
    Q_INVOKABLE bool open(const QStringList &paths);                             // false: nothing opens one of these
    Q_INVOKABLE void openWith(const QString &app, const QStringList &paths);
    Q_INVOKABLE void makeDefault(const QString &app, const QString &path);
    Q_INVOKABLE void mount(const QString &id);
    Q_INVOKABLE void eject(const QString &id);
    static QString typeOf(const QString &path);
Q_SIGNALS:
    void drivesChanged();
    void mounted(QString path);
    void message(QString text, bool bad);
private:
    void refresh();
    QVariantList m_drives;
};
