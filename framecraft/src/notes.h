#pragma once
#include <QFileSystemWatcher>
#include <QObject>
#include <QQuickTextDocument>
#include <QSyntaxHighlighter>
#include <QTimer>
#include <QVariant>
#include <QtQml/qqmlregistration.h>

// Quick notes: plain markdown files in ~/Documents/Notes. A note can be pinned to a file or folder;
// that's a line at the top of the file (pinned: /some/path) so it survives being copied or synced.
class Notes : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QVariantList all READ all NOTIFY changed)
    Q_PROPERTY(QString folder READ folder CONSTANT)
public:
    explicit Notes(QObject *parent = nullptr);
    QVariantList all() const { return m_all; }
    QString folder() const;
    Q_INVOKABLE QString create(const QString &pinned = {});     // an empty note, not on disk until something is typed
    Q_INVOKABLE QVariantMap read(const QString &file) const;    // {text, pinned}
    Q_INVOKABLE QString write(const QString &file, const QString &text, const QString &pinned);   // returns where it is now (renamed after its first line)
    Q_INVOKABLE void remove(const QString &file);               // to the trash
    Q_INVOKABLE QVariantList pinnedTo(const QString &path) const;
    Q_INVOKABLE void open(const QString &file);                 // in its own small window
    Q_INVOKABLE void openNew(const QString &pinned = {});
signals:
    void changed();
private:
    void scan();
    QVariantList m_all; QFileSystemWatcher m_watch; QTimer m_later;
};

// Light colours for markdown in a note: headings, lists, ticks, bold, links
class NoteMarks : public QSyntaxHighlighter {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QQuickTextDocument *document READ doc WRITE setDoc NOTIFY docChanged)
    Q_PROPERTY(QColor accent MEMBER m_accent NOTIFY docChanged)
    Q_PROPERTY(QColor dim MEMBER m_dim NOTIFY docChanged)
public:
    explicit NoteMarks(QObject *parent = nullptr) : QSyntaxHighlighter(parent) {}
    QQuickTextDocument *doc() const { return m_doc; }
    void setDoc(QQuickTextDocument *d);
signals:
    void docChanged();
protected:
    void highlightBlock(const QString &text) override;
private:
    QQuickTextDocument *m_doc = nullptr; QColor m_accent{ "#adc6ff" }, m_dim{ "#8e9099" };
};
