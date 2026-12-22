#pragma once
#include <QQuickAsyncImageProvider>
#include <QThreadPool>
#include <atomic>
// image://thumb/<encoded path>?<mtime>: small pictures of images, videos, PDFs and album art, made in
// the background and kept in the thumbnail cache that other apps share
class Thumbs : public QQuickAsyncImageProvider {
public:
    Thumbs();
    ~Thumbs() override;
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &size) override;
private:
    QThreadPool m_pool; int m_turn = 0;
};
// image://icon/<theme name or file>: icons of installed apps
class Icons : public QQuickImageProvider {
public:
    Icons() : QQuickImageProvider(QQuickImageProvider::Pixmap) {}
    QPixmap requestPixmap(const QString &id, QSize *size, const QSize &want) override;
};
