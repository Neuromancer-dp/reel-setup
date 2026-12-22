#include "picdoc.h"
#include <QClipboard>
#include <QCollator>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QImageReader>
#include <QImageWriter>
#include <QMimeDatabase>
#include <QPainter>
#include <QPainterPath>
#include <QQuickWindow>
#include <QSGSimpleTextureNode>
#include <QtConcurrent>
#include <QStandardPaths>
#include <cmath>

static const int PreviewSide = 3200;   // the picture kept for showing and editing is at most this big

PicDoc::PicDoc(QObject *parent) : QObject(parent) {}
PicDoc::~PicDoc() { ++*m_latest; }
QString PicDoc::name() const { return m_path.section('/', -1); }
bool PicDoc::writable() const {
    const QByteArray f = QImageReader::imageFormat(m_path);
    return !m_path.isEmpty() && QFileInfo(m_path).isWritable() && QFileInfo(m_path.section('/', 0, -2)).isWritable() && QImageWriter::supportedImageFormats().contains(f) && f != "gif" && f != "svg";
}
QString PicDoc::freeName(const QString &dir, const QString &base, const QString &ext) const {
    QString p = dir + "/" + base + ext; for (int i = 2; QFileInfo::exists(p); ++i) p = QString("%1/%2 (%3)%4").arg(dir, base).arg(i).arg(ext);
    return p;
}
QVariantList PicDoc::siblings(const QString &path) const {
    static const QStringList kinds{ "jpg", "jpeg", "png", "webp", "gif", "bmp", "tif", "tiff", "avif", "heic", "heif", "jxl", "svg", "ico", "tga", "qoi", "mp4", "mkv", "webm", "mov", "avi", "m4v", "wmv", "flv", "mpg", "mpeg", "ts", "3gp", "ogv" };
    QDir d(path.section('/', 0, -2)); QStringList l;
    for (const QFileInfo &f : d.entryInfoList(QDir::Files | QDir::Readable)) if (kinds.contains(f.suffix().toLower()) && !f.fileName().startsWith('.')) l << f.absoluteFilePath();
    QCollator c; c.setNumericMode(true); c.setCaseSensitivity(Qt::CaseInsensitive);
    std::sort(l.begin(), l.end(), [&](const QString &a, const QString &b) { return c.compare(a.section('/', -1), b.section('/', -1)) < 0; });
    QVariantList out; for (const QString &s : l) out << s;
    return out;
}

void PicDoc::open(const QString &path) {
    const int gen = ++m_gen; ++*m_latest;
    m_path = path; m_error.clear(); m_ops.clear(); m_pos = m_saved = 0; m_live.clear(); m_hasLive = false;
    ++m_busy; emit busyChanged();
    auto *w = new QFutureWatcher<std::tuple<QImage, QSize, QString>>(this);
    connect(w, &QFutureWatcherBase::finished, this, [this, w, gen] {
        w->deleteLater(); --m_busy; emit busyChanged();
        if (gen != m_gen) return;
        auto [img, orig, err] = w->result();
        m_base = img; m_orig = orig; m_error = err; m_shown = img; ++m_rev;
        emit opened(); emit changed(); emit rendered();
    });
    w->setFuture(QtConcurrent::run([path]() -> std::tuple<QImage, QSize, QString> {
        QImageReader r(path); r.setDecideFormatFromContent(true); r.setAutoTransform(true);
        QSize s = r.size();
        if (r.transformation() & QImageIOHandler::TransformationRotate90) s.transpose();
        if (s.isValid() && qMax(s.width(), s.height()) > PreviewSide) { QSize want = s.scaled(PreviewSide, PreviewSide, Qt::KeepAspectRatio); if (r.transformation() & QImageIOHandler::TransformationRotate90) want.transpose(); r.setScaledSize(want); }
        else if (!s.isValid() && r.format() == "svg") { s = QSize(2000, 2000); r.setScaledSize(r.size().scaled(2000, 2000, Qt::KeepAspectRatio)); }
        QImage img = r.read();
        if (img.isNull()) return { {}, {}, r.errorString() };
        if (!s.isValid()) s = img.size();
        return { img.convertToFormat(img.hasAlphaChannel() ? QImage::Format_ARGB32_Premultiplied : QImage::Format_RGB32), s, {} };
    }));
    emit opened();
}
void PicDoc::release() { ++m_gen; ++*m_latest; m_base = m_shown = {}; m_ops.clear(); m_pos = m_saved = 0; m_path.clear(); ++m_rev; emit opened(); emit changed(); emit rendered(); }

void PicDoc::push(const QVariantMap &op) {
    while (m_ops.size() > m_pos) m_ops.removeLast();
    m_ops << op; m_pos = m_ops.size(); m_hasLive = false;
    emit changed(); render();
}
QVariantMap PicDoc::look() const {
    if (m_hasLive) return m_live;
    for (int i = m_pos - 1; i >= 0; --i) { const QVariantMap o = m_ops[i].toMap(); if (o["t"] == "look") return o; }
    return {};
}
void PicDoc::setLook(const QVariantMap &l, bool keep) {
    if (keep) { QVariantMap o = l; o["t"] = "look"; if (o != look() || m_hasLive) { m_hasLive = false; const QVariantMap before = look(); if (before != o) push(o); else render(); } return; }
    m_live = l; m_live["t"] = "look"; m_hasLive = true; emit changed(); render();
}
void PicDoc::undo() { if (!m_pos) return; --m_pos; m_hasLive = false; emit changed(); render(); }
void PicDoc::redo() { if (m_pos >= m_ops.size()) return; ++m_pos; m_hasLive = false; emit changed(); render(); }
void PicDoc::revert() { if (!m_pos) return; m_pos = 0; m_hasLive = false; emit changed(); render(); }
QSize PicDoc::size() const {
    QSizeF s = m_orig;
    for (int i = 0; i < m_pos; ++i) {
        const QVariantMap o = m_ops[i].toMap();
        if (o["t"] == "rotate" && (o["a"].toInt() / 90) % 2) s.transpose();
        else if (o["t"] == "crop") s = QSizeF(s.width() * o["w"].toDouble(), s.height() * o["h"].toDouble());
    }
    return s.toSize();
}

// ---- drawing the changes
static void applyLook(QImage &img, const QVariantMap &l) {
    const double b = l.value("brightness").toDouble(), c = l.value("contrast").toDouble(), s = l.value("saturation").toDouble(), w = l.value("warmth").toDouble(), v = l.value("vignette").toDouble(), bw = l.value("mono").toDouble();
    if (!b && !c && !s && !w && !v && !bw) return;
    uchar lut[3][256];
    const double cf = c >= 0 ? 1 + c * 1.5 : 1 + c * 0.8;
    for (int i = 0; i < 256; ++i) {
        double x = i / 255.0;
        x = b >= 0 ? 1 - std::pow(1 - x, 1 + b * 1.2) : std::pow(x, 1 - b * 1.2);   // lifts or lowers the middle, keeps black and white
        x = (x - 0.5) * cf + 0.5;
        const double r = x + w * 0.08, bl = x - w * 0.08;
        lut[0][i] = uchar(qBound(0.0, r, 1.0) * 255 + 0.5); lut[1][i] = uchar(qBound(0.0, x, 1.0) * 255 + 0.5); lut[2][i] = uchar(qBound(0.0, bl, 1.0) * 255 + 0.5);
    }
    const double sat = (1 + s) * (1 - bw);
    const int W = img.width(), H = img.height(); const double cx = W / 2.0, cy = H / 2.0, rr = cx * cx + cy * cy;
    for (int y = 0; y < H; ++y) {
        QRgb *p = reinterpret_cast<QRgb *>(img.scanLine(y));
        for (int x = 0; x < W; ++x) {
            const QRgb px = p[x]; const int a = qAlpha(px);
            double r = lut[0][qRed(px)], g = lut[1][qGreen(px)], bb = lut[2][qBlue(px)];
            if (sat != 1) { const double lum = 0.299 * r + 0.587 * g + 0.114 * bb; r = lum + (r - lum) * sat; g = lum + (g - lum) * sat; bb = lum + (bb - lum) * sat; }
            if (v) { const double d = ((x - cx) * (x - cx) + (y - cy) * (y - cy)) / rr, f = 1 - v * d * d * 0.9; r *= f; g *= f; bb *= f; }
            if (a < 255) { r = qMin(r, double(a)); g = qMin(g, double(a)); bb = qMin(bb, double(a)); }   // stays premultiplied
            p[x] = qRgba(qBound(0, int(r), 255), qBound(0, int(g), 255), qBound(0, int(bb), 255), a);
        }
    }
}
static QImage soften(const QImage &src, double k) {
    const QSize s = src.size(); QImage small = src.scaled(qMax(1, int(s.width() / k)), qMax(1, int(s.height() / k)), Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    return small.scaled(s, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
}
static void drawMark(QImage &img, const QVariantMap &o) {
    const QString kind = o["kind"].toString(); const double W = img.width(), H = img.height(), unit = std::hypot(W, H) / 1000.0;
    auto pt = [&](const QVariant &v) { const QVariantList l = v.toList(); return QPointF(l.value(0).toDouble() * W, l.value(1).toDouble() * H); };
    const QRectF r = QRectF(QPointF(o["x"].toDouble() * W, o["y"].toDouble() * H), QSizeF(o["w"].toDouble() * W, o["h"].toDouble() * H)).normalized();
    QColor col(o["color"].toString()); const double width = o.value("width", 4).toDouble() * unit;
    if (kind == "blur" || kind == "pixelate") {
        const QRect ri = r.toAlignedRect().intersected(img.rect()); if (ri.isEmpty()) return;
        QImage part = img.copy(ri);
        if (kind == "pixelate") { const int blocks = qMax(4, int(qMax(ri.width(), ri.height()) / qMax(6.0, unit * 14))); const QSize sm = part.size().scaled(blocks, blocks, Qt::KeepAspectRatio); part = part.scaled(sm.expandedTo(QSize(1, 1)), Qt::IgnoreAspectRatio, Qt::SmoothTransformation).scaled(ri.size(), Qt::IgnoreAspectRatio, Qt::FastTransformation); }
        else { const double k = qMax(8.0, unit * 18); part = soften(soften(soften(part, k), k * 0.7), k * 0.5); }
        QPainter p(&img); p.drawImage(ri.topLeft(), part); return;
    }
    QPainter p(&img); p.setRenderHint(QPainter::Antialiasing);
    if (kind == "pen" || kind == "highlight") {
        const QVariantList pts = o["pts"].toList(); if (pts.isEmpty()) return;
        QPainterPath path(pt(pts[0]));
        for (int i = 1; i + 1 < pts.size(); ++i) { const QPointF a = pt(pts[i]), b = pt(pts[i + 1]); path.quadTo(a, (a + b) / 2); }
        if (pts.size() > 1) path.lineTo(pt(pts.last())); else path.lineTo(pt(pts[0]) + QPointF(0.01, 0));
        if (kind == "highlight") { col.setAlphaF(0.42); p.setCompositionMode(QPainter::CompositionMode_Multiply); }
        p.setPen(QPen(col, kind == "highlight" ? width * 4 : width, Qt::SolidLine, kind == "highlight" ? Qt::FlatCap : Qt::RoundCap, Qt::RoundJoin)); p.drawPath(path);
    } else if (kind == "box" || kind == "oval") {
        p.setPen(QPen(col, width, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
        if (o["fill"].toBool()) p.setBrush(col);
        if (kind == "box") p.drawRoundedRect(r, width * 0.8, width * 0.8); else p.drawEllipse(r);
    } else if (kind == "arrow" || kind == "line") {
        const QPointF a = pt(o["a"]), b = pt(o["b"]);
        p.setPen(QPen(col, width, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
        if (kind == "line") { p.drawLine(a, b); return; }
        const double ang = std::atan2(b.y() - a.y(), b.x() - a.x()), len = qMin(width * 4.5, std::hypot(b.x() - a.x(), b.y() - a.y()) * 0.6);
        const QPointF l = b - QPointF(std::cos(ang - 0.45) * len, std::sin(ang - 0.45) * len), rt = b - QPointF(std::cos(ang + 0.45) * len, std::sin(ang + 0.45) * len);
        p.drawLine(a, b - QPointF(std::cos(ang) * width, std::sin(ang) * width));
        QPainterPath head(b); head.lineTo(l); head.lineTo(rt); head.closeSubpath(); p.setBrush(col); p.drawPath(head);
    } else if (kind == "text") {
        QFont f("Google Sans Flex"); f.setPixelSize(qMax(4, int(o.value("size", 0.05).toDouble() * H))); f.setWeight(QFont::Bold);
        p.setFont(f);
        const QPointF at = pt(o["at"]); const QString t = o["text"].toString(); QPainterPath path;
        const QStringList lines = t.split('\n'); const QFontMetricsF fm(f);
        for (int i = 0; i < lines.size(); ++i) path.addText(at + QPointF(0, fm.ascent() + i * fm.lineSpacing()), f, lines[i]);
        const bool light = col.lightnessF() > 0.6;
        p.setPen(QPen(light ? QColor(0, 0, 0, 150) : QColor(255, 255, 255, 170), f.pixelSize() * 0.12, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin)); p.drawPath(path);
        p.setPen(Qt::NoPen); p.setBrush(col); p.drawPath(path);
    }
}
QImage PicDoc::apply(QImage img, const QVariantList &ops, const QVariantMap &look) {
    if (img.format() != QImage::Format_ARGB32_Premultiplied && img.format() != QImage::Format_RGB32) img = img.convertToFormat(img.hasAlphaChannel() ? QImage::Format_ARGB32_Premultiplied : QImage::Format_RGB32);
    applyLook(img, look);   // colours change the photo only, not what's drawn on it
    for (const QVariant &v : ops) {
        const QVariantMap o = v.toMap(); const QString t = o["t"].toString();
        if (t == "rotate") img = img.transformed(QTransform().rotate(o["a"].toInt()));
        else if (t == "flip") img = img.flipped(o["h"].toBool() ? Qt::Horizontal : Qt::Vertical);
        else if (t == "crop") { const QRect r = QRectF(o["x"].toDouble() * img.width(), o["y"].toDouble() * img.height(), o["w"].toDouble() * img.width(), o["h"].toDouble() * img.height()).toRect().intersected(img.rect()); if (!r.isEmpty()) img = img.copy(r); }
        else if (t == "mark") drawMark(img, o);
    }
    return img;
}
void PicDoc::render() {
    if (m_base.isNull()) return;
    const QVariantList ops = m_ops.mid(0, m_pos); const QVariantMap l = look(); const QImage base = m_base;
    const int id = ++*m_latest; auto latest = m_latest;
    auto *w = new QFutureWatcher<QImage>(this);
    connect(w, &QFutureWatcherBase::finished, this, [this, w, id] { w->deleteLater(); if (id != *m_latest) return; m_shown = w->result(); ++m_rev; emit rendered(); });
    w->setFuture(QtConcurrent::run([base, ops, l, id, latest] { if (id != *latest) return QImage(); return apply(base, ops, l); }));
}

// ---- saving
void PicDoc::save() { write(m_path, 92, 0, true); }
void PicDoc::saveAs(const QString &file, int quality, int longest) { write(file, quality, longest, false); }
void PicDoc::write(const QString &to, int quality, int longest, bool replace) {
    const QVariantList ops = m_ops.mid(0, m_pos); const QVariantMap l = look(); const QString from = m_path; const int pos = m_pos;
    ++m_busy; emit busyChanged();
    auto *w = new QFutureWatcher<QString>(this);
    connect(w, &QFutureWatcherBase::finished, this, [this, w, to, replace, pos] {
        w->deleteLater(); --m_busy; emit busyChanged();
        const QString err = w->result();
        if (err.isEmpty() && replace && to == m_path) { m_saved = pos; emit changed(); }
        emit done(replace ? "save" : "export", to, err.isEmpty(), err);
    });
    w->setFuture(QtConcurrent::run([from, to, ops, l, quality, longest, replace]() -> QString {
        QImageReader r(from); r.setDecideFormatFromContent(true); r.setAutoTransform(true);
        QImage img = r.read(); if (img.isNull()) return "The picture couldn't be read again: " + r.errorString();
        img = apply(img, ops, l);
        if (longest > 0 && qMax(img.width(), img.height()) > longest) img = img.scaled(longest, longest, Qt::KeepAspectRatio, Qt::SmoothTransformation);
        QByteArray fmt = QFileInfo(to).suffix().toLower().toLatin1(); if (fmt == "jpeg") fmt = "jpg"; if (fmt == "tif") fmt = "tiff";
        if (replace) fmt = QImageReader::imageFormat(from);
        if (fmt == "jpg" || fmt == "jpeg") img = img.convertToFormat(QImage::Format_RGB32);   // no see-through in a JPG: white behind
        if ((fmt == "jpg" || fmt == "jpeg") && img.hasAlphaChannel()) { QImage white(img.size(), QImage::Format_RGB32); white.fill(Qt::white); QPainter(&white).drawImage(0, 0, img); img = white; }
        const QString tmp = QFileInfo(to).absolutePath() + "/." + QFileInfo(to).fileName() + ".part";
        QImageWriter wr(tmp, fmt); wr.setQuality(quality); wr.setOptimizedWrite(true); wr.setProgressiveScanWrite(true);
        if (!wr.write(img)) { QFile::remove(tmp); return "It couldn't be written: " + wr.errorString(); }
        if (QFileInfo::exists(to)) {
            if (replace) { if (!QFile::moveToTrash(to)) { QFile::remove(tmp); return "The old file couldn't be moved to the trash"; } }
            else QFile::remove(to);
        }
        if (!QFile::rename(tmp, to)) { QFile::remove(tmp); return "It couldn't be put in place"; }
        return {};
    }));
}
void PicDoc::copy() { QGuiApplication::clipboard()->setImage(apply(m_base, m_ops.mid(0, m_pos), look())); }

// ---- on screen
PicView::PicView(QQuickItem *parent) : QQuickItem(parent) { setFlag(ItemHasContents); }
void PicView::setDoc(PicDoc *d) {
    if (d == m_doc) return;
    if (m_doc) disconnect(m_doc, nullptr, this, nullptr);
    m_doc = d; m_drawn = -1;
    if (d) connect(d, &PicDoc::rendered, this, &QQuickItem::update);
    emit docChanged(); update();
}
QSGNode *PicView::updatePaintNode(QSGNode *old, UpdatePaintNodeData *) {
    auto *n = static_cast<QSGSimpleTextureNode *>(old);
    const QImage img = m_doc ? m_doc->image() : QImage();
    if (img.isNull() || width() <= 0) { delete n; m_drawn = -1; return nullptr; }
    if (!n) { n = new QSGSimpleTextureNode; n->setOwnsTexture(true); n->setFiltering(QSGTexture::Linear); }
    if (m_drawn != m_doc->rev()) {
        QSGTexture *t = window()->createTextureFromImage(img, QQuickWindow::TextureHasMipmaps);
        t->setMipmapFiltering(QSGTexture::Linear);
        n->setTexture(t); m_drawn = m_doc->rev();
    }
    n->setRect(boundingRect());
    return n;
}
