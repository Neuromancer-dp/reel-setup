#pragma once
#include <QColor>
#include <QImage>
#include <QObject>
#include <QThreadPool>
#include <QUrl>
#include <QVariant>
#include <QtQml/qqmlregistration.h>
#include <atomic>
// Odds and ends: clipboard, dragging, details about a file, handing things to the desktop
class Sys : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QString home READ home CONSTANT)
    Q_PROPERTY(bool niri READ niri CONSTANT)
    Q_PROPERTY(bool canPaste READ canPaste NOTIFY clipChanged)
    Q_PROPERTY(QStringList cut MEMBER m_cut NOTIFY clipChanged)
    Q_PROPERTY(QVariantList phones MEMBER m_phones NOTIFY phonesChanged)
    Q_PROPERTY(QColor badge MEMBER m_badge)
    Q_PROPERTY(QColor badgeInk MEMBER m_badgeInk)
    Q_PROPERTY(QVariantMap space MEMBER m_space NOTIFY spaceChanged)     // how full each drive is
    Q_PROPERTY(bool dragging MEMBER m_dragging NOTIFY draggingChanged)
public:
    explicit Sys(QObject *parent = nullptr);
    ~Sys() override;
    QString home() const;
    bool niri() const;
    bool canPaste() const;
    Q_INVOKABLE QVariantList places() const;
    Q_INVOKABLE QString trashPath() const;
    Q_INVOKABLE void put(const QStringList &paths, bool cut);
    Q_INVOKABLE void putText(const QString &t);
    Q_INVOKABLE QVariantMap clip() const;                              // {paths, cut}
    Q_INVOKABLE QString pastePicture(const QString &dir);              // a copied picture becomes a file
    Q_INVOKABLE void drag(QObject *from, const QStringList &paths, const QImage &picture);
    Q_INVOKABLE QStringList local(const QList<QUrl> &urls) const;
    Q_INVOKABLE bool sameDrive(const QString &a, const QString &b) const;
    Q_INVOKABLE bool isDir(const QString &p) const;
    Q_INVOKABLE QString kind(const QString &p) const;
    Q_INVOKABLE bool exists(const QString &p) const;
    Q_INVOKABLE bool canWrite(const QString &p) const;
    Q_INVOKABLE QString clean(const QString &typed, const QString &from) const;    // ~, .. and relative paths
    Q_INVOKABLE QStringList complete(const QString &typed) const;
    Q_INVOKABLE void weigh(const QStringList &drives);
    Q_INVOKABLE QString freeSpace(const QString &p) const;
    Q_INVOKABLE QString sizeText(double bytes) const;
    Q_INVOKABLE void peek(const QString &path);                        // details, answered by peeked()
    Q_INVOKABLE void measure(const QStringList &paths);                // folder sizes, answered by measured()
    Q_INVOKABLE void stopMeasuring() { ++m_measure; }
    Q_INVOKABLE void terminal(const QString &dir);
    Q_INVOKABLE void newWindow(const QString &path);
    Q_INVOKABLE void execute(const QString &path);
    Q_INVOKABLE QString makeRunnable(const QString &path, bool on);
    Q_INVOKABLE void wallpaper(const QString &path);
    Q_INVOKABLE void findPhones();
    Q_INVOKABLE void toPhone(const QString &id, const QStringList &paths);
    Q_INVOKABLE int modifiers() const;
signals:
    void clipChanged(); void phonesChanged(); void draggingChanged(); void spaceChanged();
    void peeked(QString path, QVariantMap info);
    void measured(QStringList paths, double bytes, int files, int folders, bool done);
    void say(QString text, bool bad);
private:
    QVariantMap m_space; bool m_weighing = false; QStringList m_cut; QVariantList m_phones; bool m_dragging = false; QColor m_badge, m_badgeInk;
    QThreadPool m_pool; std::atomic<int> m_measure{ 0 }, m_peek{ 0 };
};
