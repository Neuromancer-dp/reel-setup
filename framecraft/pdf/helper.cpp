// frame-pdf: saves and exports one PDF, told what to do as one line of JSON on stdin.
// Prints "progress 0.5" now and then, and "ok" or "error <why>" at the end. Runs on its own, so a crash here leaves the window alone.
#include "engine.h"
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QTemporaryDir>
#include <QTextStream>
#include <cstdio>

static void say(const QString &s) { printf("%s\n", s.toUtf8().constData()); fflush(stdout); }
static int fail(const QString &why) { say("error " + QString(why).replace('\n', ' ')); return 1; }
static bool tool(const QString &prog, const QStringList &args, QString *err, int ms = 600000) {
    QProcess p; p.setProcessChannelMode(QProcess::MergedChannels); p.start(prog, args);
    if (!p.waitForStarted(5000)) { *err = prog + " isn't installed"; return false; }
    if (!p.waitForFinished(ms) || p.exitStatus() != QProcess::NormalExit || p.exitCode() != 0) { *err = prog + ": " + QString::fromUtf8(p.readAll()).trimmed().split('\n').last(); return false; }
    return true;
}
// several pages make several files: name-1.png, name-2.png
static QString numbered(const QString &to, int n, int count) {
    if (count == 1) return to;
    const QFileInfo f(to); const int w = QString::number(count).size();
    return f.absolutePath() + "/" + f.completeBaseName() + "-" + QString::number(n).rightJustified(w, '0') + (f.suffix().isEmpty() ? "" : "." + f.suffix());
}

int main(int argc, char **argv) {
    QCoreApplication app(argc, argv);
    QTextStream in(stdin); const QJsonObject t = QJsonDocument::fromJson(in.readLine().toUtf8()).object();
    const QString op = t["op"].toString(), from = t["from"].toString(), to = t["to"].toString(), pw = t["password"].toString();
    const bool bake = t["bake"].toBool(); QList<int> only; for (const QJsonValue &v : t["pages"].toArray()) only << v.toInt();
    if (from.isEmpty() || to.isEmpty()) return fail("Nothing to do");
    QTemporaryDir tmp(QDir::tempPath() + "/framecraft-XXXXXX"); if (!tmp.isValid()) return fail("No room for working files");
    QString err;
    // the pages that were asked for, with marks locked in if wanted, as a plain PDF to work from
    QString src = from;
    if (bake || !only.isEmpty()) { src = tmp.filePath("src.pdf"); if (!Engine::write(from, src, bake, "", &err, only)) return fail(err); }
    auto finish = [&](const QString &pdf) -> int {    // a finished PDF, given a password if asked
        if (!pw.isEmpty() || pdf != to) { if (!Engine::write(pdf, to + ".part", false, pw, &err)) return fail(err); QFile::remove(to); if (!QFile::rename(to + ".part", to)) return fail("It couldn't be written there"); }
        say("ok"); return 0;
    };

    if (op == "write" || op == "pdf") {
        if (!Engine::write(src, to + ".part", false, pw, &err)) { QFile::remove(to + ".part"); return fail(err); }
        QFile::remove(to); if (!QFile::rename(to + ".part", to)) return fail("It couldn't be written there");
        say("ok"); return 0;
    }
    if (op == "smaller" || op == "pdfa") {
        const QString out = tmp.filePath("gs.pdf");
        QStringList a{ "-q", "-dNOPAUSE", "-dBATCH", "-dSAFER", "-sDEVICE=pdfwrite", "-dCompatibilityLevel=1.7", "-sOutputFile=" + out };
        if (op == "smaller") a << "-dPDFSETTINGS=/ebook" << "-dDetectDuplicateImages=true" << "-dCompressFonts=true";
        else a << "-dPDFA=2" << "-dPDFACompatibilityPolicy=1" << "-sColorConversionStrategy=RGB";
        say("progress 0.1");
        if (!tool("gs", a << src, &err)) return fail(err);
        // smaller only if it really is
        if (op == "smaller" && QFileInfo(out).size() >= QFileInfo(src).size()) return finish(src);
        return finish(out);
    }
    if (op == "ocr") {
        Engine e; if (e.open(src, "") != Engine::Ok) return fail(e.error);
        const int n = e.pages(); QStringList made, onto; const QString lang = t["language"].toString("eng");
        for (int i = 0; i < n; ++i) {
            say(QString("progress %1").arg(double(i) / n * 0.95));
            if (e.text(i).simplified().size() > 40) continue;     // has words already
            const QString base = tmp.filePath(QString("p%1").arg(i, 5, 10, QChar('0')));
            if (!tool("pdftocairo", { "-r", "300", "-png", "-singlefile", "-f", QString::number(i + 1), "-l", QString::number(i + 1), src, base }, &err)) return fail(err);
            if (!tool("tesseract", { base + ".png", base, "-l", lang, "--dpi", "300", "-c", "textonly_pdf=1", "pdf" }, &err)) return fail(err);
            QFile::remove(base + ".png"); made << base + ".pdf"; onto << QString::number(i + 1);
        }
        if (made.isEmpty()) return finish(src);
        const QString words = tmp.filePath("words.pdf"), out = tmp.filePath("ocr.pdf");
        if (!tool("qpdf", QStringList{ "--empty", "--pages" } + made + QStringList{ "--", words }, &err)) return fail(err);
        if (!tool("qpdf", { src, "--overlay", words, "--to=" + onto.join(','), "--", out }, &err)) return fail(err);
        return finish(out);
    }
    if (op == "png" || op == "jpg") {
        Engine e; if (e.open(src, "") != Engine::Ok) return fail(e.error);
        const double scale = qBound(36, t["dpi"].toInt(150), 600) / 72.0; const int n = e.pages();
        for (int i = 0; i < n; ++i) {
            say(QString("progress %1").arg(double(i) / n));
            const QImage img = e.render(i, scale, {});
            if (img.isNull() || !img.save(numbered(to, i + 1, n), op == "png" ? "PNG" : "JPG", op == "png" ? -1 : 90)) return fail("Page " + QString::number(i + 1) + " couldn't be saved");
        }
        say("ok"); return 0;
    }
    if (op == "markdown") {
        Engine e; if (e.open(src, "") != Engine::Ok) return fail(e.error);
        QFile f(to); if (!f.open(QIODevice::WriteOnly)) return fail("It couldn't be written there");
        f.write(e.markdown().toUtf8()); say("ok"); return 0;
    }
    if (op == "svg" || op == "text" || op == "html" || op == "docx") {
        QString target = to;
        if (op == "svg") { Engine e; if (e.open(src, "") != Engine::Ok) return fail(e.error); if (e.pages() > 1) { const QFileInfo f(to); target = f.absolutePath() + "/" + f.completeBaseName() + "-%d.svg"; } }
        say("progress 0.2");
        if (!Engine::convert(src, target, op.toUtf8().constData(), op == "svg" ? "text=text" : nullptr, &err)) return fail(err);
        say("ok"); return 0;
    }
    return fail("Unknown kind of export: " + op);
}
