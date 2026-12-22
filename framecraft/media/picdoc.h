#pragma once
#include <QImage>
#include <QImageWriter>
#include <QObject>
#include <QQuickItem>
#include <QVariant>
#include <QtQml/qqmlregistration.h>
#include <atomic>
#include <memory>

// One picture and the changes made to it. Changes are a list, replayed on a smaller copy to show
// and on the full picture when saving, so undo is just stepping back in the list.
// Every position is a fraction of the picture as it was at that step, so both sizes share one list.
class PicDoc : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString path READ path NOTIFY opened)
    Q_PROPERTY(QString name READ name NOTIFY opened)
    Q_PROPERTY(bool ready READ ready NOTIFY opened)
    Q_PROPERTY(QString error READ error NOTIFY opened)
    Q_PROPERTY(QSize original READ original NOTIFY opened)       // as the file is
    Q_PROPERTY(QSize size READ size NOTIFY changed)              // as it would be saved
    Q_PROPERTY(QSizeF shown READ shown NOTIFY rendered)          // the picture on screen, in its own pixels
    Q_PROPERTY(int rev READ rev NOTIFY rendered)
    Q_PROPERTY(bool dirty READ dirty NOTIFY changed)
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY changed)
    Q_PROPERTY(bool canRedo READ canRedo NOTIFY changed)
    Q_PROPERTY(QVariantMap look READ look NOTIFY changed)        // brightness, contrast, saturation, warmth, vignette in -1..1
    Q_PROPERTY(bool writable READ writable NOTIFY opened)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
public:
    explicit PicDoc(QObject *parent = nullptr);
    ~PicDoc() override;
    QString path() const { return m_path; }
    QString name() const;
    bool ready() const { return !m_base.isNull(); }
    QString error() const { return m_error; }
    QSize original() const { return m_orig; }
    QSize size() const;
    QSizeF shown() const { return m_shown.size(); }
    int rev() const { return m_rev; }
    bool dirty() const { return m_pos != m_saved; }
    bool canUndo() const { return m_pos > 0; }
    bool canRedo() const { return m_pos < m_ops.size(); }
    QVariantMap look() const;
    bool writable() const;
    bool busy() const { return m_busy > 0; }
    QImage image() const { return m_shown; }

    Q_INVOKABLE void open(const QString &path);
    Q_INVOKABLE void release();
    Q_INVOKABLE void push(const QVariantMap &op);        // rotate {a}, flip {h}, crop {x y w h}, mark {...}
    Q_INVOKABLE void setLook(const QVariantMap &look, bool keep);   // keep=false only shows it, keep=true makes it a step
    Q_INVOKABLE void undo();
    Q_INVOKABLE void redo();
    Q_INVOKABLE void revert();                           // back to how the file is
    Q_INVOKABLE void save();                             // over the file; the old one goes to the trash
    Q_INVOKABLE void saveAs(const QString &file, int quality, int longest);   // format from the name; longest 0 keeps the size
    Q_INVOKABLE void copy();                             // to the clipboard
    Q_INVOKABLE QString freeName(const QString &dir, const QString &base, const QString &ext) const;
    Q_INVOKABLE bool canWrite(const QString &format) const { return QImageWriter::supportedImageFormats().contains(format.toLatin1()); }
    Q_INVOKABLE QVariantList siblings(const QString &path) const;         // pictures and videos in the same folder, by name

    static QImage apply(QImage img, const QVariantList &ops, const QVariantMap &look);
signals:
    void opened(); void changed(); void rendered(); void busyChanged();
    void done(const QString &what, const QString &file, bool ok, const QString &why);
private:
    void render();
    void write(const QString &to, int quality, int longest, bool replace);
    QString m_path, m_error; QSize m_orig; QImage m_base, m_shown;
    QVariantList m_ops; int m_pos = 0, m_saved = 0, m_rev = 0, m_busy = 0, m_gen = 0;
    QVariantMap m_live; bool m_hasLive = false;
    std::shared_ptr<std::atomic_int> m_latest = std::make_shared<std::atomic_int>(0);
};

// Draws the picture a PicDoc shows
class PicView : public QQuickItem {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(PicDoc *doc READ doc WRITE setDoc NOTIFY docChanged)
public:
    explicit PicView(QQuickItem *parent = nullptr);
    PicDoc *doc() const { return m_doc; }
    void setDoc(PicDoc *d);
signals:
    void docChanged();
protected:
    QSGNode *updatePaintNode(QSGNode *, UpdatePaintNodeData *) override;
private:
    PicDoc *m_doc = nullptr; int m_drawn = -1;
};
