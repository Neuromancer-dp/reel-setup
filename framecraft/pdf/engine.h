#pragma once
#include <QColor>
#include <QHash>
#include <QImage>
#include <QMutex>
#include <QRectF>
#include <QString>
#include <QVariant>
#include <atomic>
#include <functional>
extern "C" {
#include <mupdf/fitz.h>
#include <mupdf/pdf.h>
}
// One open PDF. Every call is safe from any thread. Positions are points from the page's top left.
class Engine {
public:
    Engine(); ~Engine();
    enum Opened { Ok, NeedsPassword, Failed };
    Opened open(const QString &file, const QString &password);
    QString error; QString password;
    int pages() const { return m_sizes.size(); }
    QList<QSizeF> sizes() const { return m_sizes; }
    QImage render(int page, double scale, QRectF part, const std::atomic<bool> *stop = nullptr, bool marks = true);
    QImage renderMark(int page, int i, double scale);
    QVariantList outline(); QVariantList links(int page); QVariantList lines(int page); QVariantList marks(int page); QVariantList fields(int page);
    QVariantMap select(int page, QPointF a, QPointF b, int snap);          // {text, quads}
    QVariantList find(const QString &text, const std::function<bool(int, QVariantList)> &each = {});
    QString text(int page); QString html(); QString markdown();
    // changes: false on failure, see error
    bool markText(int page, QPointF a, QPointF b, int kind, QColor c);     // 0 highlight 1 underline 2 strike 3 black out
    int addText(int page, QRectF r, const QString &t, double size, QColor c);
    int addImage(int page, QRectF r, const QString &file);
    int addInk(int page, const QVariantList &strokes, QColor c, double width);
    int addNote(int page, QPointF p, const QString &t);
    int addBox(int page, QRectF r, int kind, QColor c, double width);       // 0 cover 1 frame 2 oval 3 black out 4 line 5 arrow
    bool moveMark(int page, int i, QRectF r); bool removeMark(int page, int i); bool setMark(int page, int i, const QString &t, double size, QColor c);
    bool blackOut(int *done);                                                // removes what's under the marks for good
    int waitingBlackOuts();
    bool editLine(int page, int line, const QString &now);
    bool setField(int page, int i, const QString &v);
    bool rotate(const QList<int> &pages, int by); bool removePages(const QList<int> &pages); bool movePage(int from, int to); bool addBlank(int at); bool insertFile(int at, const QString &file, int *n);
    bool canUndo(); bool canRedo(); bool undo(); bool redo(); int state();
    bool snapshot(const QString &to);
    static bool write(const QString &from, const QString &to, bool bake, const QString &password, QString *err, const QList<int> &only = {}, const QString &open = {});
    static bool convert(const QString &from, const QString &to, const char *format, const char *options, QString *err);
    friend class PdfDoc;
private:
    bool guard(const std::function<void()> &f);
    bool onPage(int page, const std::function<void(pdf_page *)> &f);
    bool change(const char *name, const std::function<void()> &f);
    bool changePage(int page, const char *name, const std::function<void(pdf_page *)> &f);
    void measure();
    pdf_annot *mark(pdf_page *p, int i); int indexOf(pdf_page *p, pdf_annot *a);
    QRectF fitText(QRectF r, const QString &t, double size);
    bool tryEdit(int page, int line, const QString &now, bool ownFont);
    fz_context *m_ctx = nullptr; pdf_document *m_doc = nullptr;
    QRecursiveMutex m_lock; std::atomic<int> m_wait{ 0 }; fz_cookie *m_cookie = nullptr; QMutex m_cookieLock;
    QList<QSizeF> m_sizes; QString m_file;
    struct Hold; 
};
