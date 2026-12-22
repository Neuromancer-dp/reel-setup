#pragma once
#include "engine.h"
#include <QCache>
#include <QFutureWatcher>
#include <QObject>
#include <QProcess>
#include <QQuickItem>
#include <QtQml/qqmlregistration.h>
#include <memory>

// One open PDF, as the window sees it. Pages count from 0, positions are points from the page's top left.
class PdfDoc : public QObject {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString path READ path NOTIFY opened)
    Q_PROPERTY(QString name READ name NOTIFY opened)
    Q_PROPERTY(int pages READ pages NOTIFY changed)
    Q_PROPERTY(QVariantList sizes READ sizes NOTIFY changed)
    Q_PROPERTY(int rev READ rev NOTIFY changed)
    Q_PROPERTY(bool dirty READ dirty NOTIFY changed)
    Q_PROPERTY(bool canUndo READ canUndo NOTIFY changed)
    Q_PROPERTY(bool canRedo READ canRedo NOTIFY changed)
    Q_PROPERTY(bool locked READ locked NOTIFY opened)
    Q_PROPERTY(bool ready READ ready NOTIFY opened)
    Q_PROPERTY(bool writable READ writable NOTIFY opened)
    Q_PROPERTY(int waitingBlackOuts READ waitingBlackOuts NOTIFY changed)
    Q_PROPERTY(QString error READ error NOTIFY failed)
    Q_PROPERTY(QVariantList jobs READ jobs NOTIFY jobsChanged)
    Q_PROPERTY(bool searching READ searching NOTIFY foundChanged)
    Q_PROPERTY(QVariantList found READ found NOTIFY foundChanged)
public:
    explicit PdfDoc(QObject *parent = nullptr);
    ~PdfDoc() override;
    std::shared_ptr<Engine> engine() { return m_e; }
    QString path() const { return m_path; }
    QString name() const;
    int pages() const { return m_sizes.size(); }
    QVariantList sizes() const;
    QSizeF size(int p) const { return p >= 0 && p < m_sizes.size() ? m_sizes[p] : QSizeF(); }
    int rev() const { return m_rev; }
    int pageRev(int p) const { return m_pageRev.value(p, 0) + m_allRev; }
    bool dirty() const { return m_hist.value(m_pos) != m_saved; }
    bool canUndo() const { return m_pos > 0; }
    bool canRedo() const { return m_pos + 1 < m_hist.size(); }
    bool locked() const { return m_locked; }
    bool ready() const { return m_ready; }
    bool writable() const;
    int waitingBlackOuts() const { return m_waiting; }
    QString error() const { return m_error; }
    QVariantList jobs() const { return m_jobs; }
    bool searching() const { return m_searching; }
    QVariantList found() const { return m_found; }
    QImage cached(int page, int width);
    void keep(int page, int width, const QImage &i);

    Q_INVOKABLE bool open(const QString &path);
    Q_INVOKABLE bool unlock(const QString &password);
    Q_INVOKABLE void release();           // let go of the file and everything drawn from it
    Q_INVOKABLE QVariantList lines(int p) { return m_e->lines(p); }
    Q_INVOKABLE QVariantList marks(int p) { return m_e->marks(p); }
    Q_INVOKABLE QVariantList fields(int p) { return m_e->fields(p); }
    Q_INVOKABLE QVariantList links(int p) { return m_e->links(p); }
    Q_INVOKABLE QVariantList outline() { return m_e->outline(); }
    Q_INVOKABLE QVariantMap select(int p, qreal ax, qreal ay, qreal bx, qreal by, int snap) { return m_e->select(p, { ax, ay }, { bx, by }, snap); }
    Q_INVOKABLE void find(const QString &text);
    Q_INVOKABLE void stopFinding() { ++m_findId; m_searching = false; m_found = {}; emit foundChanged(); }

    Q_INVOKABLE bool markText(int p, qreal ax, qreal ay, qreal bx, qreal by, int kind, const QColor &c);
    Q_INVOKABLE int addText(int p, qreal x, qreal y, qreal w, qreal h, const QString &t, qreal size, const QColor &c);
    Q_INVOKABLE int addImage(int p, qreal x, qreal y, qreal w, qreal h, const QString &file);
    Q_INVOKABLE int addInk(int p, const QVariantList &strokes, const QColor &c, qreal width);
    Q_INVOKABLE int addNote(int p, qreal x, qreal y, const QString &t);
    Q_INVOKABLE int addBox(int p, qreal x, qreal y, qreal w, qreal h, int kind, const QColor &c, qreal width);
    Q_INVOKABLE bool moveMark(int p, int i, qreal x, qreal y, qreal w, qreal h);
    Q_INVOKABLE bool removeMark(int p, int i);
    Q_INVOKABLE bool setMark(int p, int i, const QString &t, qreal size, const QColor &c);
    Q_INVOKABLE bool blackOut();
    Q_INVOKABLE bool editLine(int p, int line, const QString &now);
    Q_INVOKABLE bool coverLine(int p, const QVariantMap &line, const QString &now);
    Q_INVOKABLE bool setField(int p, int i, const QString &v);
    Q_INVOKABLE bool rotate(const QVariantList &pages, int by);
    Q_INVOKABLE bool removePages(const QVariantList &pages);
    Q_INVOKABLE bool movePage(int from, int to);
    Q_INVOKABLE bool addBlank(int at);
    Q_INVOKABLE int insertFile(int at, const QString &file);
    Q_INVOKABLE bool undo();
    Q_INVOKABLE bool redo();
    Q_INVOKABLE QString copyText(int p) { return m_e->text(p); }

    // Saving and exports run in a helper program, so a file that trips up the PDF library can't take the window with it
    Q_INVOKABLE void save();
    Q_INVOKABLE void saveAs(const QString &to, bool keepOpen);
    Q_INVOKABLE void exportTo(const QString &to, const QString &format, const QVariantMap &options);
    Q_INVOKABLE QString freeName(const QString &dir, const QString &base, const QString &ext) const;
    Q_INVOKABLE void cancelJobs();

signals:
    void opened();
    void changed(int page);        // -1: every page, or pages were added or moved
    void failed(const QString &why);
    void jobsChanged();
    void foundChanged();
    void foundOn(int page);
    void done(const QString &what, const QString &file, bool ok, const QString &why);

private:
    bool step(int page, bool ok, bool pagesMoved = false);
    void run(const QString &title, const QJsonObject &task, const std::function<void(bool, const QString &)> &after);
    std::shared_ptr<Engine> m_e;
    QString m_path, m_error, m_password;
    QList<QSizeF> m_sizes;
    QList<int> m_hist{ 0 }; int m_pos = 0, m_next = 0;
    int m_rev = 0, m_allRev = 0, m_saved = 0, m_waiting = 0, m_findId = 0, m_jobId = 0;
    QHash<int, int> m_pageRev;
    bool m_locked = false, m_ready = false, m_searching = false;
    QVariantList m_found, m_jobs;
    QCache<QString, QImage> m_cache;
    QHash<int, QProcess *> m_procs;
};

// One page, drawn in the background at the size it's shown. When zoomed in a lot only the part in view is drawn sharp.
class QSGSimpleTextureNode;
class PdfPage : public QQuickItem {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(PdfDoc *doc MEMBER m_doc NOTIFY docChanged)
    Q_PROPERTY(int page MEMBER m_page NOTIFY pageChanged)
    Q_PROPERTY(QRectF view MEMBER m_view NOTIFY viewChanged)     // the part that's on screen, in this item's coordinates
    Q_PROPERTY(bool marks MEMBER m_marks NOTIFY docChanged)
    Q_PROPERTY(bool drawn READ drawn NOTIFY drawnChanged)
public:
    explicit PdfPage(QQuickItem *parent = nullptr);
    ~PdfPage() override;
    bool drawn() const { return !m_img.isNull(); }
signals:
    void docChanged(); void pageChanged(); void viewChanged(); void drawnChanged();
protected:
    QSGNode *updatePaintNode(QSGNode *old, UpdatePaintNodeData *) override;
    void geometryChange(const QRectF &n, const QRectF &o) override;
    void itemChange(ItemChange c, const ItemChangeData &d) override;
private:
    void later(); void draw();
    PdfDoc *m_doc = nullptr; int m_page = -1; QRectF m_view; bool m_marks = true;
    QImage m_img, m_part; QRectF m_partRect; int m_imgRev = -1; bool m_newImg = false, m_newPart = false;
    std::shared_ptr<std::atomic<bool>> m_stop;
    QTimer *m_timer = nullptr; int m_want = 0;
    QMetaObject::Connection m_conn;
    QSGSimpleTextureNode *m_fullNode = nullptr, *m_partNode = nullptr;
};

// Signatures kept as see-through pictures in ~/.local/share/framecraft/signatures
class Signatures : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(QVariantList list READ list NOTIFY listChanged)
    Q_PROPERTY(QStringList fonts READ fonts CONSTANT)
public:
    explicit Signatures(QObject *parent = nullptr);
    QVariantList list() const;
    QStringList fonts() const;
    Q_INVOKABLE QString fromPicture(const QString &file);                     // paper background goes see-through, edges trimmed
    Q_INVOKABLE QString fromStrokes(const QVariantList &strokes, qreal w, qreal h, const QColor &c, qreal width);
    Q_INVOKABLE QString fromText(const QString &text, const QString &font, const QColor &c);
    Q_INVOKABLE void remove(const QString &file);
    Q_INVOKABLE QSizeF sizeOf(const QString &file) const;
    static QImage clean(const QImage &in, QColor *ink = nullptr);
    static QImage trim(const QImage &in, int pad);
signals:
    void listChanged();
private:
    QString store(const QImage &i, const QString &kind);
    QString dir() const;
};
