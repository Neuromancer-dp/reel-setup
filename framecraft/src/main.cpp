#include "ops.h"
#include "thumbs.h"
#include <QDir>
#include <QElapsedTimer>
#include <QFileInfo>
#include <QGuiApplication>
#include <QIcon>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalServer>
#include <QLocalSocket>
#include <QQmlApplicationEngine>
#include <QQmlComponent>
#include <QQuickWindow>
#include <unistd.h>
// One process for every window: a second launch just asks the first for another window
int main(int argc, char **argv) {
    qputenv("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1");
    qputenv("QT_QUICK_CONTROLS_STYLE", "Basic");
    QQuickWindow::setGraphicsApi(QSGRendererInterface::OpenGL);   // the video player draws with OpenGL
    QGuiApplication app(argc, argv);
    app.setApplicationName("framecraft"); app.setApplicationDisplayName("Files"); app.setDesktopFileName("framecraft"); app.setWindowIcon(QIcon::fromTheme("framecraft"));
    QJsonArray paths; QString select, mode, pin;
    const QStringList args = app.arguments().mid(1);
    for (int i = 0; i < args.size(); ++i) {
        QString a = args[i];
        if (a == "--pin" && i + 1 < args.size()) { pin = QFileInfo(args[++i]).absoluteFilePath(); continue; }
        if (a == "--help" || a == "-h") { printf("frame [folder or file ...]\nframe --music      the music player\nframe --note       a new quick note\n"); return 0; }
        if (a == "--music") { mode = "music"; continue; }
        if (a == "--note") { mode = "note"; continue; }
        if (a.startsWith("--")) continue;
        if (a.startsWith("file://")) a = QUrl(a).toLocalFile();
        if (!a.contains("://")) a = QFileInfo(a).absoluteFilePath();
        paths << a;
    }
    const QJsonObject ask{ { "paths", paths }, { "mode", mode }, { "pin", pin }, { "token", qEnvironmentVariable("XDG_ACTIVATION_TOKEN") } };
    const QString name = qEnvironmentVariable("XDG_RUNTIME_DIR", QDir::tempPath()) + "/framecraft-" + qEnvironmentVariable("WAYLAND_DISPLAY", "0").replace('/', '_');
    { QLocalSocket s; s.connectToServer(name); if (s.waitForConnected(300)) { s.write(QJsonDocument(ask).toJson(QJsonDocument::Compact) + '\n'); s.waitForBytesWritten(1000); s.waitForReadyRead(1500); return 0; } }

    QQmlApplicationEngine engine;
    // the PDF, picture, video and music parts live next to the program and load the first time one is opened
    { const QString here = QCoreApplication::applicationDirPath(); for (const QString &d : { here + "/../lib/framecraft/qml", here + "/qml" }) if (QFileInfo::exists(d)) engine.addImportPath(QFileInfo(d).canonicalFilePath()); }
    engine.addImageProvider("thumb", new Thumbs);
    engine.addImageProvider("icon", new Icons);
    QQmlComponent comp(&engine, "Framecraft", "Main");
    if (comp.isError()) { qCritical().noquote() << comp.errorString(); return 1; }
    QQmlComponent noteComp(&engine, "Framecraft", "Note");
    int open = 0;
    auto window = [&](const QJsonObject &o) {
        const QString tok = o["token"].toString(); if (!tok.isEmpty()) qputenv("XDG_ACTIVATION_TOKEN", tok.toUtf8());
        const bool note = o["mode"].toString() == "note";
        if (note && noteComp.isError()) { qCritical().noquote() << noteComp.errorString(); return; }
        QObject *w = note ? noteComp.createWithInitialProperties({ { "file", o["paths"].toArray().at(0).toString() }, { "pin", o["pin"].toString() } })
                          : comp.createWithInitialProperties({ { "start", o["paths"].toArray().toVariantList() }, { "mode", o["mode"].toString() } });
        if (!w) { qCritical().noquote() << comp.errorString(); return; }
        ++open;
        QObject::connect(w, &QObject::destroyed, &app, [&open] { --open; });
        QObject::connect(qobject_cast<QQuickWindow *>(w), &QWindow::visibleChanged, w, [w](bool v) { if (!v) w->deleteLater(); });
    };
    QLocalServer server; server.setSocketOptions(QLocalServer::UserAccessOption);
    QLocalServer::removeServer(name); server.listen(name);
    QObject::connect(&server, &QLocalServer::newConnection, &app, [&] {
        QLocalSocket *s = server.nextPendingConnection();
        QObject::connect(s, &QLocalSocket::disconnected, s, &QObject::deleteLater);
        QObject::connect(s, &QLocalSocket::readyRead, s, [s, &window] { if (!s->canReadLine()) return; const QJsonObject o = QJsonDocument::fromJson(s->readLine()).object(); s->write("ok\n"); s->flush(); window(o); });
    });
    // a copy that carries on after its window closed may still have a question
    auto *ops = engine.singletonInstance<Ops *>("Framecraft", "Ops");
    QObject::connect(ops, &Ops::questionsChanged, &app, [&] { if (!open && !ops->questions().isEmpty()) window({}); });
    window(ask);
    return open ? app.exec() : 1;
}
