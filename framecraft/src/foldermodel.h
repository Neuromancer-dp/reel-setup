#pragma once
#include "entry.h"
#include <QAbstractListModel>
#include <QFileSystemWatcher>
#include <QProcess>
#include <QSet>
#include <QTimer>
#include <QtQml/qqmlregistration.h>

// What a pane shows: a folder, a search, the trash or recent files. Reads in the background and
// updates in place, so the view keeps its scroll position. Also owns the selection.
class FolderModel : public QAbstractListModel {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString path READ path WRITE setPath NOTIFY pathChanged)
    Q_PROPERTY(QString sortKey MEMBER m_sort WRITE setSort NOTIFY sortChanged)
    Q_PROPERTY(bool descending MEMBER m_desc WRITE setDesc NOTIFY sortChanged)
    Q_PROPERTY(bool showHidden MEMBER m_showHidden WRITE setShowHidden NOTIFY viewChanged)
    Q_PROPERTY(QString filter MEMBER m_filter WRITE setFilter NOTIFY viewChanged)
    Q_PROPERTY(QString searching READ searching NOTIFY searchChanged)
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    Q_PROPERTY(bool loading MEMBER m_loading NOTIFY loadingChanged)
    Q_PROPERTY(QString error MEMBER m_error NOTIFY loadingChanged)
    Q_PROPERTY(int selectedCount READ selectedCount NOTIFY selectionChanged)
    Q_PROPERTY(QString selectedSize READ selectedSize NOTIFY selectionChanged)
public:
    enum Roles { Name = Qt::UserRole + 1, Path, IsDir, IsLink, Size, SizeText, MTime, When, Kind, Where, Selected, Hidden };
    explicit FolderModel(QObject *parent = nullptr);
    ~FolderModel() override;
    int rowCount(const QModelIndex &p = {}) const override { return p.isValid() ? 0 : m_rows.size(); }
    QVariant data(const QModelIndex &i, int role) const override;
    QHash<int, QByteArray> roleNames() const override;

    QString path() const { return m_path; }
    void setPath(const QString &p);
    void setSort(const QString &s);
    void setDesc(bool d);
    void setShowHidden(bool h);
    void setFilter(const QString &f);
    QString searching() const { return m_query; }
    int count() const { return m_rows.size(); }
    int selectedCount() const { return m_sel.size(); }
    QString selectedSize() const;

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void search(const QString &text, bool contents);
    Q_INVOKABLE void stopSearch();
    Q_INVOKABLE QVariantMap at(int i) const;
    Q_INVOKABLE int indexOf(const QString &path) const;
    Q_INVOKABLE int nextStartingWith(const QString &text, int from) const;
    // selection
    Q_INVOKABLE void selectOnly(int i);
    Q_INVOKABLE void toggle(int i);
    Q_INVOKABLE void selectRange(int a, int b, bool add);
    Q_INVOKABLE void selectRows(const QList<int> &rows, const QStringList &keep);
    Q_INVOKABLE void selectPaths(const QStringList &paths);
    Q_INVOKABLE void selectAll();
    Q_INVOKABLE void invert();
    Q_INVOKABLE void clear();
    Q_INVOKABLE QStringList selected() const;       // in the order shown
signals:
    void pathChanged(); void sortChanged(); void viewChanged(); void searchChanged(); void countChanged(); void loadingChanged(); void selectionChanged();
    void loaded();
private:
    void load();
    void accept(QList<Entry> all, const QString &error);
    void sortAll();
    void rebuild();
    void apply(const QList<Entry> &next);
    void selTouched();
    void readSearch();
    QString m_path, m_sort = QStringLiteral("name"), m_filter, m_query, m_error;
    bool m_desc = false, m_showHidden = false, m_loading = false, m_contents = false;
    int m_gen = 0;
    QList<Entry> m_all, m_rows;
    QSet<QString> m_sel;
    QFileSystemWatcher m_watch;
    QTimer m_soon;
    QProcess *m_proc = nullptr;
    QByteArray m_buf;
};
