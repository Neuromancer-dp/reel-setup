#pragma once
#include <QString>
#include <QList>
// One file or folder as shown in a list
struct Entry {
    QString name, path, ext, kind;
    QString where;            // search: folder it was found in; trash: where it came from
    bool dir = false, link = false, hidden = false;
    qint64 size = 0, mtime = 0;
    bool operator==(const Entry &o) const { return path == o.path && size == o.size && mtime == o.mtime && dir == o.dir && link == o.link; }
};
bool readEntry(const QString &path, Entry &e);                     // false if it doesn't exist
QList<Entry> listDir(const QString &dir, QString *error);
QList<Entry> listTrash();
QList<Entry> listRecent();
QString kindOf(const QString &name, bool dir, bool exec = false);
QString sizeText(qint64 bytes);
QString trashDir();
