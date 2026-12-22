// Runs against throwaway folders and a throwaway trash, never the real ones
#include "../src/entry.h"
#include "../src/foldermodel.h"
#include "../src/ops.h"
#include <QElapsedTimer>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
class T : public QObject {
    Q_OBJECT
    QTemporaryDir home{ QDir::tempPath() + "/frametest-XXXXXX" };
    QTemporaryDir other{ "/dev/shm/frametest-XXXXXX" };
    std::unique_ptr<QTemporaryDir> t;
    std::unique_ptr<Ops> o;
    QString p(const QString &n) { return t->path() + '/' + n; }
    void put(const QString &f, const QByteArray &d) { QDir().mkpath(f.section('/', 0, -2)); QFile x(f); QVERIFY(x.open(QIODevice::WriteOnly)); x.write(d); }
    QByteArray get(const QString &f) { QFile x(f); return x.open(QIODevice::ReadOnly) ? x.readAll() : QByteArray("<none>"); }
    QStringList errs; QStringList res;
    void done() { QSignalSpy s(o.get(), &Ops::finished); QVERIFY(s.wait(20000)); errs = s.last().at(1).toStringList(); res = s.last().at(2).toStringList(); }
    void reply(const QString &c, bool all = false) { connect(o.get(), &Ops::conflict, o.get(), [this, c, all](int id, QVariantMap) { o->answer(id, c, all); }); }
    int junk(const QString &d) { int n = 0; for (const Entry &e : listDir(d, nullptr)) n += e.name.startsWith(".frame-"); return n; }
private slots:
    void initTestCase() { qputenv("HOME", home.path().toUtf8()); qputenv("XDG_DATA_HOME", (home.path() + "/data").toUtf8()); QVERIFY(QDir().mkpath(home.path() + "/data")); QVERIFY(trashDir().startsWith(home.path())); struct stat a, b; stat(home.path().toUtf8(), &a); stat(other.path().toUtf8(), &b); QVERIFY2(a.st_dev != b.st_dev, "need two drives"); }
    void init() { t = std::make_unique<QTemporaryDir>(home.path() + "/work-XXXXXX"); o = std::make_unique<Ops>(); }
    void cleanup() { QCOMPARE(junk(t->path()), 0); o.reset(); }

    void copyKeepsEverything() {
        put(p("a/x é #%?.txt"), "hello"); put(p("a/sub/big"), QByteArray(9000000, 'z')); put(p("a/empty"), ""); symlink("nowhere", p("a/link").toUtf8()); chmod(p("a/sub/big").toUtf8(), 0750);
        const timespec ts[2] = { { 1000, 0 }, { 1500000000, 0 } }; utimensat(AT_FDCWD, p("a/empty").toUtf8(), ts, 0);
        QDir().mkpath(p("d")); o->copy({ p("a") }, p("d")); done(); QCOMPARE(errs, QStringList());
        QCOMPARE(get(p("d/a/x é #%?.txt")), "hello"); QCOMPARE(QFileInfo(p("d/a/sub/big")).size(), 9000000);
        struct stat s; QVERIFY(!lstat(p("d/a/link").toUtf8(), &s) && S_ISLNK(s.st_mode)); QVERIFY(!stat(p("d/a/sub/big").toUtf8(), &s)); QCOMPARE(int(s.st_mode & 0777), 0750); QVERIFY(!stat(p("d/a/empty").toUtf8(), &s)); QCOMPARE(s.st_mtim.tv_sec, 1500000000);
        o->undo(); done(); QVERIFY(!QFile::exists(p("d/a"))); QVERIFY(QFile::exists(p("a/empty")));
    }
    void conflictsNeverLoseAnything_data() { QTest::addColumn<QString>("c"); QTest::addColumn<bool>("mv"); for (const char *c : { "replace", "keep", "skip", "cancel" }) for (bool m : { false, true }) QTest::addRow("%s %s", c, m ? "move" : "copy") << QString(c) << m; }
    void conflictsNeverLoseAnything() {
        QFETCH(QString, c); QFETCH(bool, mv);
        put(p("a/f.txt"), "new"); put(p("d/f.txt"), "old"); reply(c);
        if (mv) o->move({ p("a/f.txt") }, p("d")); else o->copy({ p("a/f.txt") }, p("d"));
        done(); QCOMPARE(errs, QStringList());
        if (c == "replace") { QCOMPARE(get(p("d/f.txt")), "new"); o->undo(); done(); }
        if (c == "keep") { QCOMPARE(get(p("d/f (2).txt")), "new"); o->undo(); done(); }
        QCOMPARE(get(p("a/f.txt")), "new"); QCOMPARE(get(p("d/f.txt")), "old");
    }
    void mergeFolders() {
        put(p("a/s/one"), "1"); put(p("a/s/both"), "new"); put(p("d/s/both"), "old"); put(p("d/s/two"), "2");
        connect(o.get(), &Ops::conflict, o.get(), [this](int id, QVariantMap w) { o->answer(id, w["folders"].toBool() ? "merge" : "keep", false); });
        o->move({ p("a/s") }, p("d")); done(); QCOMPARE(errs, QStringList());
        QCOMPARE(get(p("d/s/one")), "1"); QCOMPARE(get(p("d/s/two")), "2"); QCOMPARE(get(p("d/s/both")), "old"); QCOMPARE(get(p("d/s/both (2)")), "new"); QVERIFY(!QFile::exists(p("a/s")));
        o->undo(); done(); QCOMPARE(get(p("a/s/both")), "new"); QCOMPARE(get(p("d/s/both")), "old"); QVERIFY(!QFile::exists(p("d/s/one")));
    }
    void otherDrive() {
        put(p("a/x"), "1"); put(p("a/y/z"), QByteArray(3000000, 'q')); const QString d = other.path();
        o->move({ p("a") }, d); done(); QCOMPARE(errs, QStringList()); QCOMPARE(QFileInfo(d + "/a/y/z").size(), 3000000); QVERIFY(!QFile::exists(p("a")));
        o->undo(); done(); QCOMPARE(errs, QStringList()); QCOMPARE(get(p("a/x")), "1"); QVERIFY(!QFile::exists(d + "/a"));
    }
    void failedMoveKeepsOriginal() {
        put(p("a/ok"), "1"); put(p("a/secret"), "2"); chmod(p("a/secret").toUtf8(), 0); const QString d = other.path();
        o->move({ p("a") }, d); done(); QCOMPARE(errs.size(), 1); QCOMPARE(get(p("a/ok")), "1"); QVERIFY(QFile::exists(p("a/secret"))); QVERIFY(!QFile::exists(d + "/a"));
        chmod(p("a/secret").toUtf8(), 0600);
    }
    void undoNeverOverwrites() {
        put(p("a/f"), "mine"); QDir().mkpath(p("d")); o->move({ p("a/f") }, p("d")); done(); put(p("a/f"), "someone else's");
        o->undo(); done(); QCOMPARE(errs.size(), 1); QCOMPARE(get(p("a/f")), "someone else's"); QCOMPARE(get(p("d/f")), "mine");
        put(p("b/f"), "mine"); o->move({ p("b/f") }, other.path()); done(); put(p("b/f"), "someone else's");
        o->undo(); done(); QCOMPARE(get(p("b/f")), "someone else's"); QCOMPARE(get(other.path() + "/f"), "mine");
    }
    void intoItself() { put(p("a/b/f"), "1"); o->move({ p("a") }, p("a/b")); done(); QCOMPARE(errs.size(), 1); o->copy({ p("a") }, p("a")); done(); QCOMPARE(errs.size(), 1); QCOMPARE(get(p("a/b/f")), "1"); symlink(p("a").toUtf8(), p("ln").toUtf8()); o->move({ p("a") }, p("ln/b")); done(); QCOMPARE(errs.size(), 1); QCOMPARE(get(p("a/b/f")), "1"); }
    void trashAndBack() {
        put(p("f 1.txt"), "x"); o->trash({ p("f 1.txt") }); done(); QVERIFY(!QFile::exists(p("f 1.txt")));
        auto l = listTrash(); int at = -1; for (int i = 0; i < l.size(); ++i) if (l[i].where == p("f 1.txt")) at = i; QVERIFY(at >= 0); QCOMPARE(l[at].name, "f 1.txt");
        put(p("f 1.txt"), "newer"); o->restore({ l[at].path }, { l[at].where }); done(); QCOMPARE(get(p("f 1.txt")), "newer"); QCOMPARE(get(p("f 1 (2).txt")), "x");
        o->emptyTrash(); done(); QCOMPARE(listTrash().size(), 0); QCOMPARE(listDir(trashDir() + "/info", nullptr).size(), 0);
    }
    void deleteDoesNotFollowLinks() { put(p("keep/f"), "1"); QDir().mkpath(p("del")); symlink(p("keep").toUtf8(), p("del/ln").toUtf8()); o->removeForever({ p("del") }); done(); QVERIFY(!QFile::exists(p("del"))); QCOMPARE(get(p("keep/f")), "1"); }
    void renames() {
        put(p("a"), "A"); put(p("b"), "B"); QVERIFY(!o->rename(p("a"), "b").isEmpty()); QCOMPARE(get(p("b")), "B"); QVERIFY(!o->rename(p("a"), "x/y").isEmpty()); QVERIFY(!o->rename(p("a"), " ").isEmpty()); QVERIFY(!o->rename(p("a"), "..").isEmpty());
        QCOMPARE(o->rename(p("a"), "c"), QString()); QCOMPARE(get(p("c")), "A"); o->undo(); done(); QCOMPARE(get(p("a")), "A");
        QCOMPARE(o->renameMany({ p("a"), p("b") }, { "b", "a" }), QString()); QCOMPARE(get(p("a")), "B"); QCOMPARE(get(p("b")), "A");
        QVERIFY(!o->renameMany({ p("a"), p("b") }, { "z", "z" }).isEmpty()); put(p("q"), "Q"); QVERIFY(!o->renameMany({ p("a") }, { "q" }).isEmpty()); QCOMPARE(get(p("q")), "Q");
    }
    void archives_data() { QTest::addColumn<QString>("f"); for (const char *f : { "zip", "7z", "tar.gz", "tar.zst" }) QTest::newRow(f) << QString(f); }
    void archives() {
        QFETCH(QString, f); put(p("a/-odd name"), "1"); put(p("a/s/é"), "2"); put(p("b.txt"), "3"); QDir().mkpath(p("out"));
        o->compress({ p("a"), p("b.txt") }, f); done(); QCOMPARE(errs, QStringList()); QCOMPARE(res.size(), 1);
        o->extract(res.first(), p("out")); done(); QCOMPARE(errs, QStringList()); QCOMPARE(res.size(), 1); QCOMPARE(get(res.first() + "/a/-odd name"), "1"); QCOMPARE(get(res.first() + "/a/s/é"), "2"); QCOMPARE(junk(p("out")), 0);
        put(p("bad." + f), "not an archive"); o->extract(p("bad." + f), p("out")); done(); QCOMPARE(errs.size(), 1); QCOMPARE(junk(p("out")), 0);
    }
    void cancelCleansUp() {
        QDir().mkpath(p("a")); for (int i = 0; i < 6; ++i) put(p(QString("a/%1").arg(i)), QByteArray(60000000, char('a' + i)));
        o->copy({ p("a") }, other.path()); QTest::qWait(15); o->cancel(1); done(); QVERIFY(!QFile::exists(other.path() + "/a") ); QCOMPARE(junk(other.path()), 0); QCOMPARE(QFileInfo(p("a/5")).size(), 60000000);
    }
    void model() {
        for (const char *n : { "file10", "file2", "File1", ".hid", "b.png" }) put(p(n), n); QDir().mkpath(p("zdir"));
        FolderModel m; QSignalSpy l(&m, &FolderModel::loaded); m.setPath(t->path()); QVERIFY(l.wait());
        auto names = [&] { QStringList r; for (int i = 0; i < m.count(); ++i) r << m.at(i)["name"].toString(); return r.join(' '); };
        QCOMPARE(names(), "zdir b.png File1 file2 file10"); m.setShowHidden(true); QCOMPARE(m.count(), 6); m.setShowHidden(false); m.setDesc(true); QCOMPARE(names(), "zdir file10 file2 File1 b.png"); m.setDesc(false);
        m.setFilter("FILE"); QCOMPARE(m.count(), 3); m.setFilter("");
        m.selectRange(1, 2, false); QCOMPARE(m.selectedCount(), 2); QSignalSpy resets(&m, &QAbstractItemModel::modelReset); put(p("c new"), "1"); QVERIFY(l.wait()); QCOMPARE(names(), "zdir b.png c new File1 file2 file10"); QCOMPARE(resets.size(), 0); QCOMPARE(m.selectedCount(), 2);
        QFile::remove(p("b.png")); QVERIFY(l.wait()); QCOMPARE(m.selectedCount(), 1);
        put(p("zdir/deep/needle.txt"), "haystack\nSpecial Words"); m.search("NEEDLE", false); QVERIFY(l.wait()); QCOMPARE(names(), "needle.txt"); m.search("special words", true); QVERIFY(l.wait()); QCOMPARE(names(), "needle.txt"); m.search("--help", false); QVERIFY(l.wait()); QCOMPARE(m.count(), 0);
    }
    void speed() { QDir().mkpath(p("n")); for (int i = 0; i < 20000; ++i) { int f = ::open(p(QString("n/f%1.jpg").arg(i)).toUtf8(), O_CREAT | O_WRONLY, 0600); ::close(f); } FolderModel m; QSignalSpy l(&m, &FolderModel::loaded); QElapsedTimer e; e.start(); m.setPath(p("n")); QVERIFY(l.wait()); qInfo() << "20,000 files listed and sorted in" << e.elapsed() << "ms"; QVERIFY(e.elapsed() < 1500); }
};
QTEST_GUILESS_MAIN(T)
#include "ops_test.moc"
