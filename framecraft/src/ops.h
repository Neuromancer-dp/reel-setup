#pragma once
#include <QMutex>
#include <QObject>
#include <QThreadPool>
#include <QTimer>
#include <QVariant>
#include <QWaitCondition>
#include <QtQml/qqmlregistration.h>
#include <atomic>
#include <functional>
#include <memory>

using Pairs = QList<QPair<QString, QString>>;
struct Job {
    int id = 0;
    QString title;
    std::atomic<bool> cancel{ false };
    std::atomic<qint64> done{ 0 }, total{ 0 };     // total 0: no idea how long
    qint64 started = 0;
    QMutex m; QWaitCondition wake;
    QString detail, answer, forAll;                // guarded by m
    QStringList errors;
    // what happened, for undo
    Pairs moved;                                    // from, to
    QStringList created;
    Pairs trashed;                                  // original, path in trash
    void now(const QString &s) { QMutexLocker l(&m); detail = s; }
};

// Every change to files goes through here: in the background, with progress, never overwriting
// silently, and remembered so it can be undone.
class Ops : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QVariantList jobs READ jobs NOTIFY jobsChanged)
    Q_PROPERTY(QVariantList questions READ questions NOTIFY questionsChanged)      // name clashes waiting for an answer
    Q_PROPERTY(QString undoLabel READ undoLabel NOTIFY undoChanged)
public:
    explicit Ops(QObject *parent = nullptr);
    ~Ops() override;
    QVariantList jobs() const { return m_view; }
    QVariantList questions() const { return m_ask; }
    QString undoLabel() const { return m_undo.isEmpty() ? QString() : m_undo.last().label; }
    bool idle() const { return m_jobs.isEmpty(); }

    Q_INVOKABLE void copy(const QStringList &paths, const QString &dir);
    Q_INVOKABLE void move(const QStringList &paths, const QString &dir);
    Q_INVOKABLE void duplicate(const QStringList &paths);
    Q_INVOKABLE void trash(const QStringList &paths);
    Q_INVOKABLE void removeForever(const QStringList &paths);
    Q_INVOKABLE void restore(const QStringList &trashPaths, const QStringList &originals);
    Q_INVOKABLE void emptyTrash();
    Q_INVOKABLE QString rename(const QString &path, const QString &name);          // returns what went wrong, or ""
    Q_INVOKABLE QString renameMany(const QStringList &paths, const QStringList &names);
    Q_INVOKABLE QString newFolder(const QString &dir);                             // returns the path, or ""
    Q_INVOKABLE QString newFile(const QString &dir, const QString &name);
    Q_INVOKABLE void compress(const QStringList &paths, const QString &format);
    Q_INVOKABLE void extract(const QString &archive, const QString &dir);
    Q_INVOKABLE void undo();
    Q_INVOKABLE void cancel(int id);
    Q_INVOKABLE void answer(int id, const QString &choice, bool all);              // replace, keep, skip, merge or cancel
    Q_INVOKABLE static QString freeName(const QString &dir, const QString &name);
signals:
    void jobsChanged();
    void undoChanged();
    void questionsChanged();
    void conflict(int id, QVariantMap what);
    void finished(QString title, QStringList errors, QStringList results, bool undoable);
private:
    struct Undo { QString label; Pairs moved; QStringList created; Pairs trashed; };
    void run(const QString &title, const QString &undoLabel, std::function<void(Job &)> fn);
    void remember(const Undo &u);
    void place(Job &j, const QString &src, const QString &dir, bool move);
    QString ask(Job &j, const QString &src, const QString &dst);
    void tick();
    QHash<int, std::shared_ptr<Job>> m_jobs;
    void answered(int id);
    QVariantList m_view, m_ask;
    QList<Undo> m_undo;
    QThreadPool m_pool;
    QTimer m_tick;
    int m_next = 0;
};
