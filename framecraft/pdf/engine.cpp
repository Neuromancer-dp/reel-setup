#include "engine.h"
#include <QDir>
#include <QFile>
#include <QProcess>
#include <QRegularExpression>
#include <QThread>
#include <cmath>

// Asking for the document stops a page that's being drawn, so the window never waits for a slow page
struct Engine::Hold {
    Engine *e;
    explicit Hold(Engine *e, bool polite = false) : e(e) { if (!polite) { ++e->m_wait; QMutexLocker l(&e->m_cookieLock); if (e->m_cookie) e->m_cookie->abort = 1; } e->m_lock.lock(); if (!polite) --e->m_wait; }
    ~Hold() { e->m_lock.unlock(); }
};
static fz_rect R(const QRectF &r) { return { float(r.left()), float(r.top()), float(r.right()), float(r.bottom()) }; }
static QRectF Q(const fz_rect &r) { return QRectF(QPointF(r.x0, r.y0), QPointF(r.x1, r.y1)); }
static QVariantMap V(const fz_rect &r) { return { { "x", r.x0 }, { "y", r.y0 }, { "w", r.x1 - r.x0 }, { "h", r.y1 - r.y0 } }; }
static QString S(fz_context *c, char *s) { const QString q = QString::fromUtf8(s ? s : ""); fz_free(c, s); return q; }
static void rgb(const QColor &c, float *o) { o[0] = c.redF(); o[1] = c.greenF(); o[2] = c.blueF(); }

static void quiet(void *, const char *) {}
static fz_context *newContext() { fz_context *c = fz_new_context(nullptr, nullptr, 64 << 20); fz_set_warning_callback(c, quiet, nullptr); fz_set_error_callback(c, quiet, nullptr); fz_try(c) fz_register_document_handlers(c); fz_catch(c) {} return c; }
Engine::Engine() { m_ctx = newContext(); }
Engine::~Engine() { Hold h(this); if (m_doc) pdf_drop_document(m_ctx, m_doc); fz_drop_context(m_ctx); }

bool Engine::guard(const std::function<void()> &f) {
    bool ok = false; fz_var(ok);
    fz_try(m_ctx) { f(); ok = true; }
    fz_catch(m_ctx) { error = QString::fromUtf8(fz_caught_message(m_ctx)); }
    return ok;
}
bool Engine::onPage(int n, const std::function<void(pdf_page *)> &f) {
    if (!m_doc || n < 0 || n >= m_sizes.size()) return false;
    return guard([&] { pdf_page *p = pdf_load_page(m_ctx, m_doc, n); fz_try(m_ctx) f(p); fz_always(m_ctx) fz_drop_page(m_ctx, &p->super); fz_catch(m_ctx) fz_rethrow(m_ctx); });
}
bool Engine::change(const char *name, const std::function<void()> &f) {
    if (!m_doc) return false;
    return guard([&] { pdf_begin_operation(m_ctx, m_doc, name); fz_try(m_ctx) { f(); pdf_end_operation(m_ctx, m_doc); } fz_catch(m_ctx) { pdf_abandon_operation(m_ctx, m_doc); fz_rethrow(m_ctx); } });
}
bool Engine::changePage(int n, const char *name, const std::function<void(pdf_page *)> &f) {
    if (n < 0 || n >= m_sizes.size()) return false;
    return change(name, [&] { if (!onPage(n, [&](pdf_page *p) { f(p); pdf_update_page(m_ctx, p); })) fz_throw(m_ctx, FZ_ERROR_GENERIC, "%s", error.toUtf8().constData()); });
}
void Engine::measure() {
    QList<QSizeF> l;
    guard([&] { const int n = pdf_count_pages(m_ctx, m_doc); for (int i = 0; i < n; ++i) { fz_rect b; fz_matrix m; pdf_page_obj_transform(m_ctx, pdf_lookup_page_obj(m_ctx, m_doc, i), &b, &m); b = fz_transform_rect(b, m); l << QSizeF(qMax(1.f, b.x1 - b.x0), qMax(1.f, b.y1 - b.y0)); } });
    m_sizes = l;
}
Engine::Opened Engine::open(const QString &file, const QString &pw) {
    Hold h(this); bool locked = false;
    if (m_doc) { pdf_drop_document(m_ctx, m_doc); m_doc = nullptr; }
    const bool ok = guard([&] {
        m_doc = pdf_open_document(m_ctx, QFile::encodeName(file).constData()); m_file = file;
        if (pdf_needs_password(m_ctx, m_doc)) { if (!pdf_authenticate_password(m_ctx, m_doc, pw.toUtf8().constData())) { locked = true; return; } password = pw; }
        measure();
        if (m_sizes.isEmpty()) fz_throw(m_ctx, FZ_ERROR_GENERIC, "it has no pages");
        pdf_enable_journal(m_ctx, m_doc);
        // a first step that's never undone: undoing past a save goes wrong in the engine otherwise
        pdf_begin_operation(m_ctx, m_doc, "Open"); pdf_obj *info = pdf_dict_get(m_ctx, pdf_trailer(m_ctx, m_doc), PDF_NAME(Info));
        if (!pdf_is_dict(m_ctx, info)) { info = pdf_add_new_dict(m_ctx, m_doc, 4); pdf_dict_put_drop(m_ctx, pdf_trailer(m_ctx, m_doc), PDF_NAME(Info), info); }
        pdf_dict_put_date(m_ctx, info, PDF_NAME(ModDate), time(nullptr)); pdf_end_operation(m_ctx, m_doc);
    });
    return locked ? NeedsPassword : ok ? Ok : Failed;
}

// ---- looking
QImage Engine::render(int n, double scale, QRectF part, const std::atomic<bool> *stop, bool marks) {
    QImage out;
    for (int tries = 0; tries < 40; ++tries) {
        while (m_wait > 0 && !(stop && *stop)) QThread::usleep(300);
        if (stop && *stop) return {};
        Hold h(this, true); fz_cookie ck{}; bool aborted = false;
        { QMutexLocker l(&m_cookieLock); m_cookie = &ck; }
        onPage(n, [&](pdf_page *p) {
            const fz_matrix m = fz_scale(scale, scale);
            const QRectF full(0, 0, m_sizes[n].width() * scale, m_sizes[n].height() * scale);
            const QRect px = (part.isEmpty() ? full : part.intersected(full)).toAlignedRect();
            out = QImage(px.width(), px.height(), QImage::Format_RGBX8888); out.fill(Qt::white);
            fz_irect b{ px.left(), px.top(), px.left() + px.width(), px.top() + px.height() };
            fz_pixmap *pm = fz_new_pixmap_with_bbox_and_data(m_ctx, fz_device_rgb(m_ctx), b, nullptr, 1, out.bits());
            fz_device *d = nullptr; fz_var(d);
            fz_try(m_ctx) { d = fz_new_draw_device(m_ctx, fz_identity, pm); if (marks) pdf_run_page(m_ctx, p, d, m, &ck); else pdf_run_page_contents(m_ctx, p, d, m, &ck); fz_close_device(m_ctx, d); }
            fz_always(m_ctx) { fz_drop_device(m_ctx, d); fz_drop_pixmap(m_ctx, pm); }
            fz_catch(m_ctx) { if (!ck.abort) out.fill(Qt::white); }
        });
        { QMutexLocker l(&m_cookieLock); aborted = ck.abort; m_cookie = nullptr; }
        if (!aborted) return out;
    }
    return out;
}
QImage Engine::renderMark(int n, int i, double scale) {
    Hold h(this); QImage out;
    onPage(n, [&](pdf_page *p) {
        pdf_annot *a = mark(p, i); if (!a) return;
        const fz_matrix m = fz_scale(scale, scale); const fz_irect b = fz_round_rect(fz_transform_rect(pdf_bound_annot(m_ctx, a), m));
        out = QImage(qMax(1, b.x1 - b.x0), qMax(1, b.y1 - b.y0), QImage::Format_RGBA8888_Premultiplied); out.fill(Qt::transparent);
        fz_pixmap *pm = fz_new_pixmap_with_bbox_and_data(m_ctx, fz_device_rgb(m_ctx), b, nullptr, 1, out.bits());
        fz_device *d = fz_new_draw_device(m_ctx, fz_identity, pm); pdf_run_annot(m_ctx, a, d, m, nullptr); fz_close_device(m_ctx, d); fz_drop_device(m_ctx, d); fz_drop_pixmap(m_ctx, pm);
    });
    return out;
}
static void walk(fz_context *c, pdf_document *d, fz_outline *o, int depth, QVariantList &l) { for (; o && l.size() < 4000; o = o->next) { l << QVariantMap{ { "title", QString::fromUtf8(o->title ? o->title : "") }, { "page", fz_page_number_from_location(c, &d->super, o->page) }, { "depth", depth } }; if (o->down) walk(c, d, o->down, depth + 1, l); } }
QVariantList Engine::outline() { Hold h(this); QVariantList l; guard([&] { fz_outline *o = pdf_load_outline(m_ctx, m_doc); walk(m_ctx, m_doc, o, 0, l); fz_drop_outline(m_ctx, o); }); return l; }
QVariantList Engine::links(int n) {
    Hold h(this); QVariantList l;
    onPage(n, [&](pdf_page *p) { fz_link *f = pdf_load_links(m_ctx, p); for (fz_link *k = f; k; k = k->next) { QVariantMap m = V(k->rect); m["uri"] = QString::fromUtf8(k->uri); if (!fz_is_external_link(m_ctx, k->uri)) { float x, y; m["page"] = fz_page_number_from_location(m_ctx, &m_doc->super, fz_resolve_link(m_ctx, &m_doc->super, k->uri, &x, &y)); } l << m; } fz_drop_link(m_ctx, f); });
    return l;
}
// Edited words are stored at the end of the page: put pieces that sit right after each other back into one line
static void stitch(fz_context *c, fz_stext_page *t) {
    struct L { fz_stext_block *b; fz_stext_line *l; }; QList<L> ls;
    for (fz_stext_block *b = t->first_block; b; b = b->next) if (b->type == FZ_STEXT_BLOCK_TEXT) for (fz_stext_line *l = b->u.t.first_line; l; l = l->next) if (l->first_char) ls << L{ b, l };
    if (ls.size() > 1500) return;
    for (int i = 0; i < ls.size(); ++i) for (int j = i + 1; ls[i].l && j < ls.size();) {
        fz_stext_line *a = ls[i].l, *b = ls[j].l; bool join = false; double gap = 0, z = 0;
        if (b && a->wmode == 0 && b->wmode == 0 && std::fabs(a->dir.x - b->dir.x) + std::fabs(a->dir.y - b->dir.y) < .01) {
            const fz_point d = a->dir, e = a->last_char->quad.lr, f = b->first_char->origin, o = a->last_char->origin; z = qMax(a->last_char->size, b->first_char->size);
            gap = (f.x - e.x) * d.x + (f.y - e.y) * d.y; join = std::fabs((f.x - o.x) * -d.y + (f.y - o.y) * d.x) < z * .06 && gap > -z * .2 && gap < z * .45;
        }
        if (!join) { ++j; continue; }
        if (gap > z * .12 && a->last_char->c != ' ' && b->first_char->c != ' ') { auto *s = static_cast<fz_stext_char *>(fz_pool_alloc(c, t->pool, sizeof(fz_stext_char))); *s = *a->last_char; fz_keep_font(c, s->font); s->c = ' '; s->origin = a->last_char->quad.lr; s->quad = { a->last_char->quad.ur, b->first_char->quad.ul, a->last_char->quad.lr, b->first_char->quad.ll }; s->next = nullptr; a->last_char->next = s; a->last_char = s; }
        a->last_char->next = b->first_char; a->last_char = b->last_char; a->bbox = fz_union_rect(a->bbox, b->bbox); ls[i].b->bbox = fz_union_rect(ls[i].b->bbox, b->bbox);
        if (b->prev) b->prev->next = b->next; else ls[j].b->u.t.first_line = b->next; if (b->next) b->next->prev = b->prev; else ls[j].b->u.t.last_line = b->prev;
        ls[j].l = nullptr; j = i + 1;
    }
}
static fz_stext_page *readText(fz_context *c, pdf_page *p) {
    fz_stext_options o{}; o.flags = FZ_STEXT_ACCURATE_BBOXES;
    fz_rect b = pdf_bound_page(c, p, FZ_CROP_BOX); fz_stext_page *t = fz_new_stext_page(c, b); fz_device *d = fz_new_stext_device(c, t, &o);
    fz_try(c) { pdf_run_page_contents(c, p, d, fz_identity, nullptr); fz_close_device(c, d); } fz_always(c) fz_drop_device(c, d); fz_catch(c) { fz_drop_stext_page(c, t); fz_rethrow(c); }
    stitch(c, t); return t;
}
template<class F> static void eachLine(fz_stext_page *t, F f) { int i = 0; for (fz_stext_block *b = t->first_block; b; b = b->next) if (b->type == FZ_STEXT_BLOCK_TEXT) for (fz_stext_line *l = b->u.t.first_line; l; l = l->next) if (l->first_char) f(i++, l, b); }
static QString str(const fz_stext_line *l) { QString s; for (fz_stext_char *c = l->first_char; c; c = c->next) s += QChar::fromUcs4(c->c > 0 && c->c < 0x110000 ? c->c : 0xFFFD); return s; }
QVariantList Engine::lines(int n) {
    Hold h(this); QVariantList out;
    onPage(n, [&](pdf_page *p) { fz_stext_page *t = readText(m_ctx, p);
        eachLine(t, [&](int i, fz_stext_line *l, fz_stext_block *) { if (str(l).trimmed().isEmpty() || l->bbox.y1 - l->bbox.y0 < .5) return; QVariantMap m = V(l->bbox); auto *c = l->first_char; m["i"] = i; m["text"] = str(l); m["size"] = c->size; m["color"] = QColor::fromRgb(c->argb | 0xff000000); m["bold"] = bool(fz_font_is_bold(m_ctx, c->font)); m["italic"] = bool(fz_font_is_italic(m_ctx, c->font)); m["serif"] = bool(fz_font_is_serif(m_ctx, c->font)); m["mono"] = bool(fz_font_is_monospaced(m_ctx, c->font)); m["angle"] = std::atan2(l->dir.y, l->dir.x) * 180 / M_PI; out << m; });
        fz_drop_stext_page(m_ctx, t); });
    return out;
}
QVariantMap Engine::select(int n, QPointF a, QPointF b, int snap) {
    Hold h(this); QVariantList qs; QString s;
    onPage(n, [&](pdf_page *p) { fz_stext_page *t = readText(m_ctx, p); fz_point x{ float(a.x()), float(a.y()) }, y{ float(b.x()), float(b.y()) }; if (snap) fz_snap_selection(m_ctx, t, &x, &y, snap); fz_quad q[2000]; const int k = fz_highlight_selection(m_ctx, t, x, y, q, 2000); for (int i = 0; i < k; ++i) qs << V(fz_rect_from_quad(q[i])); s = S(m_ctx, fz_copy_selection(m_ctx, t, x, y, 0)); fz_drop_stext_page(m_ctx, t); });
    return { { "text", s }, { "quads", qs } };
}
QVariantList Engine::find(const QString &what, const std::function<bool(int, QVariantList)> &each) {
    QVariantList all; const QByteArray u = what.toUtf8();
    for (int n = 0; n < m_sizes.size(); ++n) {
        QVariantList here;
        { Hold h(this, true); onPage(n, [&](pdf_page *p) { fz_stext_page *t = readText(m_ctx, p); int mk[500]; fz_quad q[500]; const int k = fz_search_stext_page(m_ctx, t, u.constData(), mk, q, 500); for (int i = 0; i < k; ++i) { QVariantMap m = V(fz_rect_from_quad(q[i])); m["page"] = n; m["first"] = bool(mk[i]); here << m; } fz_drop_stext_page(m_ctx, t); }); }
        all += here; if (each && !each(n, here)) break;
    }
    return all;
}
QString Engine::text(int n) { Hold h(this, true); QString s; onPage(n, [&](pdf_page *p) { fz_stext_page *t = readText(m_ctx, p); eachLine(t, [&](int, fz_stext_line *l, fz_stext_block *b) { s += str(l) + '\n'; if (!l->next && b->next) s += '\n'; }); fz_drop_stext_page(m_ctx, t); }); return s; }
QString Engine::html() { QString s = "<!DOCTYPE html><meta charset=utf-8><style>body{max-width:46em;margin:3em auto;font:17px/1.55 sans-serif;padding:0 1em}</style>\n"; const QString m = markdown(); for (const QString &b : m.split("\n\n", Qt::SkipEmptyParts)) { int h = 0; while (h < b.size() && b[h] == '#') ++h; const QString t = b.mid(h).trimmed().toHtmlEscaped(); s += h ? QString("<h%1>%2</h%1>\n").arg(h).arg(t) : "<p>" + t + "</p>\n"; } return s; }
QString Engine::markdown() {
    struct P { QString t; double size; }; QList<P> ps; QHash<int, int> count;
    for (int n = 0; n < m_sizes.size(); ++n) { Hold h(this, true); onPage(n, [&](pdf_page *p) { fz_stext_page *t = readText(m_ctx, p); for (fz_stext_block *b = t->first_block; b; b = b->next) { if (b->type != FZ_STEXT_BLOCK_TEXT) continue; QString s; double z = 0; for (fz_stext_line *l = b->u.t.first_line; l; l = l->next) { if (!l->first_char) continue; const QString x = str(l).trimmed(); if (s.endsWith('-') && !x.isEmpty() && x[0].isLower()) s.chop(1); else if (!s.isEmpty()) s += ' '; s += x; z = qMax(z, double(l->first_char->size)); } if (!s.trimmed().isEmpty()) { ps << P{ s, z }; count[qRound(z)] += s.size(); } } fz_drop_stext_page(m_ctx, t); }); }
    int body = 12, most = 0; for (auto i = count.begin(); i != count.end(); ++i) if (i.value() > most) { most = i.value(); body = i.key(); }
    QString o; for (const P &p : ps) o += (p.size > body * 1.6 ? "# " : p.size > body * 1.3 ? "## " : p.size > body * 1.12 ? "### " : "") + p.t + "\n\n"; return o;
}

// ---- marks (things laid on top of a page)
pdf_annot *Engine::mark(pdf_page *p, int i) { int k = 0; for (pdf_annot *a = pdf_first_annot(m_ctx, p); a; a = pdf_next_annot(m_ctx, a), ++k) if (k == i) return a; return nullptr; }
int Engine::indexOf(pdf_page *p, pdf_annot *w) { int k = 0; for (pdf_annot *a = pdf_first_annot(m_ctx, p); a; a = pdf_next_annot(m_ctx, a), ++k) if (a == w) return k; return -1; }
QVariantList Engine::marks(int n) {
    Hold h(this); QVariantList l;
    onPage(n, [&](pdf_page *p) { int i = 0; for (pdf_annot *a = pdf_first_annot(m_ctx, p); a; a = pdf_next_annot(m_ctx, a), ++i) {
        const enum pdf_annot_type t = ::pdf_annot_type(m_ctx, a); if (t == PDF_ANNOT_POPUP || t == PDF_ANNOT_LINK || t == PDF_ANNOT_WIDGET) continue;
        QVariantMap m = V(pdf_bound_annot(m_ctx, a)); m["i"] = i; m["type"] = QString::fromLatin1(pdf_string_from_annot_type(m_ctx, t)); m["text"] = QString::fromUtf8(pdf_annot_contents(m_ctx, a));
        m["moves"] = t == PDF_ANNOT_STAMP || t == PDF_ANNOT_FREE_TEXT || t == PDF_ANNOT_INK || t == PDF_ANNOT_TEXT || t == PDF_ANNOT_SQUARE || t == PDF_ANNOT_CIRCLE || t == PDF_ANNOT_REDACT;
        if (t == PDF_ANNOT_FREE_TEXT) { const char *f; float z, c[4]; int k; pdf_annot_default_appearance(m_ctx, a, &f, &z, &k, c); m["size"] = z; m["color"] = k == 3 ? QColor::fromRgbF(c[0], c[1], c[2]) : QColor(Qt::black); }
        l << m; } });
    return l;
}
bool Engine::markText(int n, QPointF a, QPointF b, int kind, QColor c) {
    Hold h(this);
    return changePage(n, "Mark", [&](pdf_page *p) {
        fz_stext_page *t = readText(m_ctx, p); fz_quad q[2000]; const int k = fz_highlight_selection(m_ctx, t, { float(a.x()), float(a.y()) }, { float(b.x()), float(b.y()) }, q, 2000); fz_drop_stext_page(m_ctx, t);
        if (!k) fz_throw(m_ctx, FZ_ERROR_GENERIC, "nothing selected");
        static const enum pdf_annot_type ty[] = { PDF_ANNOT_HIGHLIGHT, PDF_ANNOT_UNDERLINE, PDF_ANNOT_STRIKE_OUT, PDF_ANNOT_REDACT };
        pdf_annot *an = pdf_create_annot(m_ctx, p, ty[qBound(0, kind, 3)]); pdf_set_annot_quad_points(m_ctx, an, k, q); if (kind < 3) { float f[3]; rgb(c, f); pdf_set_annot_color(m_ctx, an, 3, f); } pdf_drop_annot(m_ctx, an); });
}
QRectF Engine::fitText(QRectF r, const QString &t, double size) {
    double w = 0; const QStringList ls = t.split('\n'); fz_font *f = fz_new_base14_font(m_ctx, "Helvetica");
    for (const QString &l : ls) { double x = 0; for (uint u : l.toUcs4()) { fz_font *o; const int g = fz_encode_character_with_fallback(m_ctx, f, u, 0, 0, &o); x += fz_advance_glyph(m_ctx, o, g, 0); } w = qMax(w, x); }
    fz_drop_font(m_ctx, f); return QRectF(r.left(), r.top(), w * size + 6, ls.size() * size * 1.2 + 6);
}
int Engine::addText(int n, QRectF r, const QString &t, double size, QColor c) {
    Hold h(this); int at = -1;
    changePage(n, "Add text", [&](pdf_page *p) { float f[3]; rgb(c, f); pdf_annot *a = pdf_create_annot(m_ctx, p, PDF_ANNOT_FREE_TEXT); pdf_set_annot_default_appearance(m_ctx, a, "Helv", size, 3, f); pdf_set_annot_border_width(m_ctx, a, 0); pdf_set_annot_rect(m_ctx, a, R(fitText(r, t, size))); pdf_set_annot_contents(m_ctx, a, t.toUtf8().constData()); at = indexOf(p, a); pdf_drop_annot(m_ctx, a); });
    return at;
}
int Engine::addImage(int n, QRectF r, const QString &file) {
    Hold h(this); int at = -1;
    changePage(n, "Sign", [&](pdf_page *p) { fz_image *im = fz_new_image_from_file(m_ctx, QFile::encodeName(file).constData()); pdf_annot *a = pdf_create_annot(m_ctx, p, PDF_ANNOT_STAMP); pdf_set_annot_rect(m_ctx, a, R(r)); pdf_set_annot_stamp_image(m_ctx, a, im); pdf_set_annot_rect(m_ctx, a, R(r)); at = indexOf(p, a); pdf_drop_annot(m_ctx, a); fz_drop_image(m_ctx, im); });
    return at;
}
int Engine::addInk(int n, const QVariantList &st, QColor c, double w) {
    Hold h(this); int at = -1;
    changePage(n, "Draw", [&](pdf_page *p) { float f[3]; rgb(c, f); pdf_annot *a = pdf_create_annot(m_ctx, p, PDF_ANNOT_INK); pdf_set_annot_color(m_ctx, a, 3, f); pdf_set_annot_border_width(m_ctx, a, w); for (const QVariant &s : st) { pdf_add_annot_ink_list_stroke(m_ctx, a); const QVariantList v = s.toList(); for (int i = 0; i + 1 < v.size(); i += 2) pdf_add_annot_ink_list_stroke_vertex(m_ctx, a, { v[i].toFloat(), v[i + 1].toFloat() }); } at = indexOf(p, a); pdf_drop_annot(m_ctx, a); });
    return at;
}
int Engine::addNote(int n, QPointF q, const QString &t) {
    Hold h(this); int at = -1;
    changePage(n, "Add note", [&](pdf_page *p) { pdf_annot *a = pdf_create_annot(m_ctx, p, PDF_ANNOT_TEXT); float f[3] = { 1, .82f, .3f }; pdf_set_annot_color(m_ctx, a, 3, f); pdf_set_annot_rect(m_ctx, a, { float(q.x()), float(q.y()), float(q.x() + 20), float(q.y() + 20) }); pdf_set_annot_contents(m_ctx, a, t.toUtf8().constData()); at = indexOf(p, a); pdf_drop_annot(m_ctx, a); });
    return at;
}
int Engine::addBox(int n, QRectF r, int kind, QColor c, double w) {
    Hold h(this); int at = -1;
    changePage(n, kind == 0 ? "Cover" : kind == 3 ? "Black out" : "Shape", [&](pdf_page *p) {
        float f[3]; rgb(c, f); pdf_annot *a = pdf_create_annot(m_ctx, p, kind == 2 ? PDF_ANNOT_CIRCLE : kind == 3 ? PDF_ANNOT_REDACT : kind >= 4 ? PDF_ANNOT_LINE : PDF_ANNOT_SQUARE);
        if (kind >= 4) { pdf_set_annot_line(m_ctx, a, { float(r.left()), float(r.top()) }, { float(r.right()), float(r.bottom()) }); if (kind == 5) pdf_set_annot_line_ending_styles(m_ctx, a, PDF_ANNOT_LE_NONE, PDF_ANNOT_LE_CLOSED_ARROW); }
        else pdf_set_annot_rect(m_ctx, a, R(r.normalized()));
        if (kind != 3) { pdf_set_annot_color(m_ctx, a, 3, f); pdf_set_annot_border_width(m_ctx, a, kind ? w : 0); if (kind == 0 || kind == 5) pdf_set_annot_interior_color(m_ctx, a, 3, f); }
        at = indexOf(p, a); pdf_drop_annot(m_ctx, a); });
    return at;
}
bool Engine::moveMark(int n, int i, QRectF r) {
    Hold h(this);
    return changePage(n, "Move", [&](pdf_page *p) { pdf_annot *a = mark(p, i); if (!a) return; const enum pdf_annot_type t = ::pdf_annot_type(m_ctx, a);
        if (t == PDF_ANNOT_INK) { const QRectF o = Q(pdf_bound_annot(m_ctx, a)); const double sx = r.width() / qMax(1., o.width()), sy = r.height() / qMax(1., o.height()); const int k = pdf_annot_ink_list_count(m_ctx, a); QList<QList<fz_point>> st; for (int s = 0; s < k; ++s) { QList<fz_point> v; for (int j = 0; j < pdf_annot_ink_list_stroke_count(m_ctx, a, s); ++j) { const fz_point q = pdf_annot_ink_list_stroke_vertex(m_ctx, a, s, j); v << fz_point{ float(r.left() + (q.x - o.left()) * sx), float(r.top() + (q.y - o.top()) * sy) }; } st << v; } pdf_clear_annot_ink_list(m_ctx, a); for (const auto &v : st) { pdf_add_annot_ink_list_stroke(m_ctx, a); for (const fz_point &q : v) pdf_add_annot_ink_list_stroke_vertex(m_ctx, a, q); } }
        else pdf_set_annot_rect(m_ctx, a, R(r)); });
}
bool Engine::removeMark(int n, int i) { Hold h(this); return changePage(n, "Remove", [&](pdf_page *p) { if (pdf_annot *a = mark(p, i)) pdf_delete_annot(m_ctx, p, a); }); }
bool Engine::setMark(int n, int i, const QString &t, double size, QColor c) {
    Hold h(this);
    return changePage(n, "Edit text", [&](pdf_page *p) { pdf_annot *a = mark(p, i); if (!a) return; if (::pdf_annot_type(m_ctx, a) == PDF_ANNOT_FREE_TEXT) { float f[3]; rgb(c, f); pdf_set_annot_default_appearance(m_ctx, a, "Helv", size, 3, f); pdf_set_annot_rect(m_ctx, a, R(fitText(Q(pdf_annot_rect(m_ctx, a)), t, size))); } pdf_set_annot_contents(m_ctx, a, t.toUtf8().constData()); });
}
int Engine::waitingBlackOuts() { int k = 0; for (int n = 0; n < m_sizes.size(); ++n) for (const QVariant &m : marks(n)) k += m.toMap()["type"].toString() == "Redact"; return k; }
bool Engine::blackOut(int *done) {
    Hold h(this); *done = 0; QList<int> on; for (int n = 0; n < m_sizes.size(); ++n) for (const QVariant &m : marks(n)) if (m.toMap()["type"].toString() == "Redact") { ++*done; if (!on.contains(n)) on << n; }
    return change("Black out", [&] { for (int n : on) if (!onPage(n, [&](pdf_page *p) { pdf_redact_options o{}; o.black_boxes = 1; o.image_method = PDF_REDACT_IMAGE_PIXELS; o.line_art = PDF_REDACT_LINE_ART_REMOVE_IF_COVERED; o.text = PDF_REDACT_TEXT_REMOVE; pdf_redact_page(m_ctx, m_doc, p, &o); pdf_update_page(m_ctx, p); })) fz_throw(m_ctx, FZ_ERROR_GENERIC, "%s", error.toUtf8().constData()); });
}
QVariantList Engine::fields(int n) {
    Hold h(this); QVariantList l;
    onPage(n, [&](pdf_page *p) { int i = 0; for (pdf_annot *w = pdf_first_widget(m_ctx, p); w; w = pdf_next_widget(m_ctx, w), ++i) {
        const enum pdf_widget_type t = pdf_widget_type(m_ctx, w); const int f = pdf_annot_field_flags(m_ctx, w); if (f & PDF_FIELD_IS_READ_ONLY || t == PDF_WIDGET_TYPE_BUTTON || t == PDF_WIDGET_TYPE_UNKNOWN) continue;
        QVariantMap m = V(pdf_bound_widget(m_ctx, w)); m["i"] = i; m["value"] = QString::fromUtf8(pdf_annot_field_value(m_ctx, w)); m["label"] = QString::fromUtf8(pdf_annot_field_label(m_ctx, w));
        m["type"] = t == PDF_WIDGET_TYPE_TEXT ? "text" : t == PDF_WIDGET_TYPE_CHECKBOX ? "check" : t == PDF_WIDGET_TYPE_RADIOBUTTON ? "radio" : t == PDF_WIDGET_TYPE_SIGNATURE ? "sign" : "choice"; m["lines"] = t == PDF_WIDGET_TYPE_TEXT && f & PDF_TX_FIELD_IS_MULTILINE;
        if (m["type"] == "choice") { const int k = pdf_choice_widget_options(m_ctx, w, 0, nullptr); QList<const char *> o(qMax(1, k)); pdf_choice_widget_options(m_ctx, w, 0, o.data()); QStringList s; for (int j = 0; j < k; ++j) s << QString::fromUtf8(o[j]); m["options"] = s; }
        l << m; } });
    return l;
}
bool Engine::setField(int n, int i, const QString &v) {
    Hold h(this);
    return changePage(n, "Fill in", [&](pdf_page *p) { int k = 0; for (pdf_annot *w = pdf_first_widget(m_ctx, p); w; w = pdf_next_widget(m_ctx, w), ++k) if (k == i) { const enum pdf_widget_type t = pdf_widget_type(m_ctx, w); if (t == PDF_WIDGET_TYPE_TEXT) pdf_set_text_field_value(m_ctx, w, v.toUtf8().constData()); else if (t == PDF_WIDGET_TYPE_CHECKBOX || t == PDF_WIDGET_TYPE_RADIOBUTTON) pdf_toggle_widget(m_ctx, w); else if (t == PDF_WIDGET_TYPE_COMBOBOX || t == PDF_WIDGET_TYPE_LISTBOX) pdf_set_choice_field_value(m_ctx, w, v.toUtf8().constData()); pdf_update_annot(m_ctx, w); } });
}

// ---- changing words that are already on the page
namespace {
struct Glyph { fz_font *font; int gid, cid, ucs; fz_matrix m; float c[3]; };   // m places it on the page
struct Spy { fz_device super; QList<Glyph> *out; };
void spyText(fz_context *c, fz_device *d, const fz_text *t, fz_matrix ctm, fz_colorspace *cs, const float *col, float, fz_color_params cp) {
    float k[3] = { 0, 0, 0 }; if (cs) fz_convert_color(c, cs, col, fz_device_rgb(c), k, nullptr, cp);
    for (fz_text_span *s = t->head; s; s = s->next) for (int i = 0; i < s->len; ++i) { fz_matrix m = s->trm; m.e = s->items[i].x; m.f = s->items[i].y; Glyph g{ s->font, s->items[i].gid, s->items[i].cid, s->items[i].ucs, fz_concat(m, ctm), { k[0], k[1], k[2] } }; reinterpret_cast<Spy *>(d)->out->append(g); }
}
QList<Glyph> glyphs(fz_context *c, pdf_page *p) { QList<Glyph> l; Spy *s = reinterpret_cast<Spy *>(fz_new_device_of_size(c, sizeof(Spy))); s->super.fill_text = spyText; s->out = &l; fz_try(c) { pdf_run_page_contents(c, p, &s->super, fz_identity, nullptr); fz_close_device(c, &s->super); } fz_always(c) fz_drop_device(c, &s->super); fz_catch(c) fz_rethrow(c); return l; }
struct Face { pdf_obj *ref = nullptr; pdf_font_desc *desc = nullptr; int bytes = 0; QByteArray name; };
// the document's own font behind a drawn letter, if we can write with it
Face faceOf(fz_context *c, pdf_document *d, pdf_obj *res, fz_font *f, int depth = 0) {
    pdf_obj *fs = pdf_dict_get(c, res, PDF_NAME(Font));
    for (int i = 0; i < pdf_dict_len(c, fs); ++i) { pdf_obj *o = pdf_dict_get_val(c, fs, i); pdf_font_desc *fd = nullptr; fz_try(c) fd = pdf_load_font(c, d, nullptr, o); fz_catch(c) { continue; }
        if (fd->font != f) { pdf_drop_font(c, fd); continue; }
        int by = 1; if (pdf_name_eq(c, pdf_dict_get(c, o, PDF_NAME(Subtype)), PDF_NAME(Type0))) by = pdf_name_eq(c, pdf_dict_get(c, o, PDF_NAME(Encoding)), PDF_NAME(Identity_H)) ? 2 : 0;
        return { o, fd, by, pdf_to_name(c, pdf_dict_get_key(c, fs, i)) }; }
    if (depth < 4) { pdf_obj *xs = pdf_dict_get(c, res, PDF_NAME(XObject)); for (int i = 0; i < pdf_dict_len(c, xs); ++i) if (pdf_obj *r = pdf_dict_get(c, pdf_dict_get_val(c, xs, i), PDF_NAME(Resources))) { Face a = faceOf(c, d, r, f, depth + 1); if (a.ref) return a; } }
    return {};
}
QByteArray num(double v) { QByteArray b = QByteArray::number(v, 'f', 4); return b; }
QString squash(QString s) { static const QRegularExpression w("\\s+"); return s.normalized(QString::NormalizationForm_KC).remove(w); }
QString systemFont(fz_context *c, fz_font *f, bool plain) {
    QString n = QString::fromUtf8(fz_font_name(c, f)); if (n.size() > 7 && n[6] == '+') n = n.mid(7); n = n.section('-', 0, 0).section(',', 0, 0);
    const QString gen = fz_font_is_monospaced(c, f) ? "Liberation Mono" : fz_font_is_serif(c, f) ? "Liberation Serif" : "Liberation Sans";
    const QString style = QString(":bold=%1:slant=%2:variable=false").arg(fz_font_is_bold(c, f) ? "200" : "80").arg(fz_font_is_italic(c, f) ? 100 : 0).replace("bold=", "weight=");
    QString spaced = n; spaced.replace(QRegularExpression("([a-z])([A-Z])"), "\\1 \\2").remove(QRegularExpression("(PS)?(MT)?$"));
    QProcess p; p.start("fc-match", { "-f", "%{file}", (plain ? gen : spaced + "," + gen) + style }); p.waitForFinished(3000); return QString::fromUtf8(p.readAllStandardOutput());
}
}
bool Engine::editLine(int page, int line, const QString &now) { Hold h(this); if (tryEdit(page, line, now, true)) return true; if (error == "same") return true; return tryEdit(page, line, now, false); }
bool Engine::tryEdit(int page, int line, const QString &now, bool own) {
    QStringList before, after; QString old; QList<Glyph> gs; QString fail;
    const bool ok = change("Edit text", [&] {
        const bool fine = onPage(page, [&](pdf_page *p) {
            fz_context *c = m_ctx; fz_stext_page *t = readText(c, p);
            struct Ch { int u; fz_point o; fz_quad q; float size; }; QList<Ch> ch; fz_point dir{ 1, 0 }; int found = 0;
            eachLine(t, [&](int i, fz_stext_line *l, fz_stext_block *) { if (i != line) { before << squash(str(l)); return; } found = 1; dir = l->dir; old = str(l); for (fz_stext_char *k = l->first_char; k; k = k->next) ch << Ch{ k->c, k->origin, k->quad, k->size }; });
            fz_drop_stext_page(c, t);
            if (!found) fz_throw(c, FZ_ERROR_GENERIC, "that line has changed");
            QList<uint> O, N; for (const Ch &k : ch) O << uint(k.u); for (uint u : now.toUcs4()) N << u;
            int a = 0, z = 0; while (a < O.size() && a < N.size() && O[a] == N[a]) ++a; while (z < O.size() - a && z < N.size() - a && O[O.size() - 1 - z] == N[N.size() - 1 - z]) ++z;
            if (a == O.size() && a == N.size()) fz_throw(c, FZ_ERROR_GENERIC, "same");
            gs = glyphs(c, p);
            auto along = [&](fz_point q) { return q.x * dir.x + q.y * dir.y; }; auto across = [&](fz_point q) { return q.x * -dir.y + q.y * dir.x; };
            const Ch &ref = ch[qBound(0, a < ch.size() ? a : a - 1, int(ch.size()) - 1)];
            const double startAt = a < ch.size() ? along(ch[a].o) : qMax(along(ch.last().q.ur), along(ch.last().q.lr)), base = across(ref.o);
            // letters of this line after the change, and the one whose look new letters copy
            QList<Glyph> rest; const Glyph *like = nullptr; double best = 1e9; const double restAt = z ? along(ch[ch.size() - z].o) : 1e9;
            for (const Glyph &g : std::as_const(gs)) { const fz_point q{ g.m.e, g.m.f }; if (std::fabs(across(q) - base) > ref.size * 0.45) continue; const double x = along(q); if (x < along(ch.first().o) - 0.5 || x > along(ch.last().o) + 0.5) continue; if (z && x >= restAt - 0.05 && g.gid >= 0) rest << g; const double dd = std::fabs(x - along(ch[a > 0 ? a - 1 : 0].o)); if (dd < best && g.gid >= 0 && g.ucs != ' ') { best = dd; like = &g; } }
            if (!like) fz_throw(c, FZ_ERROR_GENERIC, "these letters are drawn as shapes, not text");
            const Glyph look = *like; const double em = std::hypot(look.m.a, look.m.b);
            // take the old letters away, from the first change to the end of the line
            for (int i = a; i < ch.size(); ++i) { const fz_rect r = fz_rect_from_quad(ch[i].q); const float ix = (r.x1 - r.x0) * .25f, iy = (r.y1 - r.y0) * .3f; if (r.x1 - r.x0 < .01f || ch[i].u == ' ') continue; pdf_annot *an = pdf_create_annot(c, p, PDF_ANNOT_REDACT); pdf_set_annot_rect(c, an, { r.x0 + ix, r.y0 + iy, r.x1 - ix, r.y1 - iy }); pdf_drop_annot(c, an); }
            pdf_redact_options ro{}; ro.black_boxes = 0; ro.image_method = PDF_REDACT_IMAGE_NONE; ro.line_art = PDF_REDACT_LINE_ART_NONE; ro.text = PDF_REDACT_TEXT_REMOVE; pdf_redact_page(c, m_doc, p, &ro);
            // our own copy of the page's fonts
            pdf_obj *res = pdf_dict_get_inheritable(c, p->obj, PDF_NAME(Resources)); res = res ? pdf_copy_dict(c, pdf_resolve_indirect(c, res)) : pdf_new_dict(c, m_doc, 4); pdf_dict_put_drop(c, p->obj, PDF_NAME(Resources), res);
            pdf_obj *fonts = pdf_dict_get(c, res, PDF_NAME(Font)); fonts = fonts ? pdf_copy_dict(c, pdf_resolve_indirect(c, fonts)) : pdf_new_dict(c, m_doc, 4); pdf_dict_put_drop(c, res, PDF_NAME(Font), fonts);
            QHash<fz_font *, Face> faces; auto face = [&](fz_font *f) -> Face { if (!faces.contains(f)) { Face x = faceOf(c, m_doc, res, f); if (x.ref) { x.name = "Fr" + QByteArray::number(pdf_to_num(c, x.ref) ? pdf_to_num(c, x.ref) : int(9000 + faces.size())); pdf_dict_puts(c, fonts, x.name.constData(), x.ref); } faces[f] = x; } return faces[f]; };
            fz_rect box; fz_matrix pm; pdf_page_transform(c, p, &box, &pm); const fz_matrix inv = fz_invert_matrix(pm); QByteArray ops = "\nQ q\n";
            auto draw = [&](const Face &f, int code, fz_matrix m, const float *col) { m = fz_concat(m, inv); ops += "BT /" + f.name + " 1 Tf " + num(col[0]) + ' ' + num(col[1]) + ' ' + num(col[2]) + " rg " + num(m.a) + ' ' + num(m.b) + ' ' + num(m.c) + ' ' + num(m.d) + ' ' + num(m.e) + ' ' + num(m.f) + " Tm <" + QByteArray::number(code, 16).rightJustified(f.bytes * 2, '0') + "> Tj ET\n"; };
            const QList<uint> mid = N.mid(a, N.size() - a - z); double x = startAt; Face f = face(look.font); QHash<int, int> code;
            for (const Glyph &g : std::as_const(gs)) if (g.font == look.font && g.gid >= 0 && g.ucs > 0) code.insert(g.ucs, g.cid);
            bool have = own && f.ref && f.bytes; auto missing = [&] { for (uint u : mid) if (u != ' ' && !code.contains(u)) return true; return false; };
            for (int n = 0; have && missing() && n < qMin(60, int(m_sizes.size())); ++n) if (n != page) { pdf_page *o = pdf_load_page(c, m_doc, n); const QList<Glyph> more = glyphs(c, o); fz_drop_page(c, &o->super); for (const Glyph &g : more) if (g.font == look.font && g.gid >= 0 && g.ucs > 0) code.insert(g.ucs, g.cid); }
            if (have && missing()) have = false;
            if (own && !have && !mid.isEmpty()) fz_throw(c, FZ_ERROR_GENERIC, "font");
            fz_font *sys = nullptr; Face sf; if (!have && !mid.isEmpty()) { for (bool plain : { false, true }) { if (sys) fz_drop_font(c, sys); sys = fz_new_font_from_file(c, nullptr, systemFont(c, look.font, plain).toUtf8().constData(), 0, 0); bool all = true; for (uint u : mid) all = all && (u == ' ' || fz_encode_character(c, sys, u)); if (all) break; } sf.ref = pdf_add_cid_font(c, m_doc, sys); sf.bytes = 2; sf.name = "Fs" + QByteArray::number(pdf_to_num(c, sf.ref)); pdf_dict_puts(c, fonts, sf.name.constData(), sf.ref); }
            auto put = [&](double at) { fz_matrix m = look.m; const double d = at - along({ m.e, m.f }), s = base - across({ m.e, m.f }); m.e += dir.x * d - dir.y * s; m.f += dir.y * d + dir.x * s; return m; };
            for (uint u : mid) {
                double adv;
                if (have) { if (code.contains(u)) { const int k = code[u]; if (u != ' ') draw(f, k, put(x), look.c); adv = pdf_lookup_hmtx(c, f.desc, k).w / 1000.0; } else adv = 0.26; }
                else { const int g = fz_encode_character(c, sys, u); if (!g) fz_throw(c, FZ_ERROR_GENERIC, "no font has the letter %s", QString::fromUcs4(reinterpret_cast<const char32_t *>(&u), 1).toUtf8().constData()); if (u != ' ') draw(sf, g, put(x), look.c); adv = fz_advance_glyph(c, sys, g, 0); }
                x += adv * em;
            }
            for (Glyph g : std::as_const(rest)) { const Face rf = face(g.font); if (!rf.ref || !rf.bytes) fz_throw(c, FZ_ERROR_GENERIC, "this font can't be edited"); const double d = x - restAt; g.m.e += dir.x * d; g.m.f += dir.y * d; draw(rf, g.cid, g.m, g.c); }
            // wrap what was there, so leftover settings don't leak into ours
            pdf_obj *cont = pdf_dict_get(c, p->obj, PDF_NAME(Contents)); pdf_obj *arr = pdf_new_array(c, m_doc, 4); fz_buffer *b1 = fz_new_buffer_from_copied_data(c, reinterpret_cast<const unsigned char *>("q\n"), 2), *b2 = fz_new_buffer_from_copied_data(c, reinterpret_cast<const unsigned char *>((ops + "Q\n").constData()), ops.size() + 2);
            pdf_array_push_drop(c, arr, pdf_add_stream(c, m_doc, b1, nullptr, 0)); if (pdf_is_array(c, cont)) for (int i = 0; i < pdf_array_len(c, cont); ++i) pdf_array_push(c, arr, pdf_array_get(c, cont, i)); else if (cont) pdf_array_push(c, arr, cont); pdf_array_push_drop(c, arr, pdf_add_stream(c, m_doc, b2, nullptr, 0)); pdf_dict_put_drop(c, p->obj, PDF_NAME(Contents), arr); fz_drop_buffer(c, b1); fz_drop_buffer(c, b2);
            if (sys) { pdf_drop_obj(c, sf.ref); fz_drop_font(c, sys); } for (const Face &q : std::as_const(faces)) if (q.desc) pdf_drop_font(c, q.desc);
        });
        if (!fine) fz_throw(m_ctx, FZ_ERROR_GENERIC, "%s", error.toUtf8().constData());
        // read the page again: the new line must be there and nothing else may have changed
        onPage(page, [&](pdf_page *p) { fz_stext_page *t = readText(m_ctx, p); eachLine(t, [&](int, fz_stext_line *l, fz_stext_block *) { after << squash(str(l)); }); fz_drop_stext_page(m_ctx, t); });
        // the same letters as before, plus the change, and not one more or less
        QString have = after.join(""), want = before.join("") + squash(now); std::sort(have.begin(), have.end()); std::sort(want.begin(), want.end());
        if (have != want) fail = have.size() < want.size() ? "some letters got lost" : "it would disturb the text around it";
        if (!fail.isEmpty()) fz_throw(m_ctx, FZ_ERROR_GENERIC, "%s", fail.toUtf8().constData());
    });
    return ok;
}

// ---- pages
bool Engine::rotate(const QList<int> &ps, int by) { Hold h(this); const bool ok = change("Turn", [&] { for (int n : ps) { pdf_obj *o = pdf_lookup_page_obj(m_ctx, m_doc, n); pdf_dict_put_int(m_ctx, o, PDF_NAME(Rotate), ((pdf_to_int(m_ctx, pdf_dict_get_inheritable(m_ctx, o, PDF_NAME(Rotate))) + by) % 360 + 360) % 360); } }); measure(); return ok; }
bool Engine::removePages(const QList<int> &ps0) { Hold h(this); QList<int> ps = ps0; std::sort(ps.rbegin(), ps.rend()); if (ps.size() >= m_sizes.size()) { error = "a PDF needs at least one page"; return false; } const bool ok = change("Remove pages", [&] { for (int n : ps) pdf_delete_page(m_ctx, m_doc, n); }); measure(); return ok; }
bool Engine::movePage(int from, int to) { Hold h(this); if (from == to) return true; const bool ok = change("Move page", [&] { pdf_obj *o = pdf_keep_obj(m_ctx, pdf_lookup_page_obj(m_ctx, m_doc, from)); pdf_flatten_inheritable_page_items(m_ctx, o); pdf_delete_page(m_ctx, m_doc, from); pdf_insert_page(m_ctx, m_doc, to >= m_sizes.size() - 1 ? INT_MAX : to, o); pdf_drop_obj(m_ctx, o); }); measure(); return ok; }
bool Engine::addBlank(int at) { Hold h(this); const QSizeF s = m_sizes[qBound(0, at - 1, int(m_sizes.size()) - 1)]; const bool ok = change("Add page", [&] { pdf_obj *r = pdf_new_dict(m_ctx, m_doc, 1), *o = pdf_add_page(m_ctx, m_doc, { 0, 0, float(s.width()), float(s.height()) }, 0, r, nullptr); pdf_insert_page(m_ctx, m_doc, at >= m_sizes.size() ? INT_MAX : at, o); pdf_drop_obj(m_ctx, o); pdf_drop_obj(m_ctx, r); }); measure(); return ok; }
bool Engine::insertFile(int at, const QString &f, int *count) {
    Hold h(this); const bool ok = change("Add pages", [&] {
        fz_document *any = fz_open_document(m_ctx, QFile::encodeName(f).constData()); pdf_document *d = pdf_specifics(m_ctx, any);
        if (d) { if (pdf_needs_password(m_ctx, d)) fz_throw(m_ctx, FZ_ERROR_GENERIC, "that file needs a password"); const int n = pdf_count_pages(m_ctx, d); pdf_graft_map *g = pdf_new_graft_map(m_ctx, m_doc); for (int i = 0; i < n; ++i) pdf_graft_mapped_page(m_ctx, g, at + i >= pdf_count_pages(m_ctx, m_doc) ? -1 : at + i, d, i); pdf_drop_graft_map(m_ctx, g); *count = n; }
        else { const int n = fz_count_pages(m_ctx, any); for (int i = 0; i < n; ++i) { fz_page *pg = fz_load_page(m_ctx, any, i); fz_rect b = fz_bound_page(m_ctx, pg); const float k = qMin(1.f, 842.f / qMax(b.x1 - b.x0, b.y1 - b.y0)); const fz_rect mb{ 0, 0, (b.x1 - b.x0) * k, (b.y1 - b.y0) * k }; pdf_obj *r = nullptr; fz_buffer *q = nullptr; fz_device *dv = pdf_page_write(m_ctx, m_doc, mb, &r, &q); fz_run_page(m_ctx, pg, dv, fz_pre_translate(fz_scale(k, k), -b.x0, -b.y0), nullptr); fz_close_device(m_ctx, dv); fz_drop_device(m_ctx, dv); pdf_obj *o = pdf_add_page(m_ctx, m_doc, mb, 0, r, q); pdf_insert_page(m_ctx, m_doc, at + i >= pdf_count_pages(m_ctx, m_doc) ? INT_MAX : at + i, o); pdf_drop_obj(m_ctx, o); pdf_drop_obj(m_ctx, r); fz_drop_buffer(m_ctx, q); fz_drop_page(m_ctx, pg); } *count = n; }
        fz_drop_document(m_ctx, any); });
    measure(); return ok;
}
bool Engine::canUndo() { Hold h(this); int n = 0; return m_doc && pdf_undoredo_state(m_ctx, m_doc, &n) > 1; }
bool Engine::canRedo() { Hold h(this); return m_doc && pdf_can_redo(m_ctx, m_doc); }
int Engine::state() { Hold h(this); int n = 0; return m_doc ? pdf_undoredo_state(m_ctx, m_doc, &n) : 0; }
bool Engine::undo() { Hold h(this); if (!canUndo()) return false; const bool ok = guard([&] { pdf_undo(m_ctx, m_doc); }); measure(); return ok; }
bool Engine::redo() { Hold h(this); const bool ok = guard([&] { pdf_redo(m_ctx, m_doc); }); measure(); return ok; }

// ---- saving. The open document is only ever copied out; cleaning up happens on that copy
// everything reachable from the open document is copied into a new one, so the open one (and its undo) is only read
bool Engine::snapshot(const QString &to) {
    Hold h(this); if (!m_doc) return false; pdf_document *d = nullptr; pdf_graft_map *g = nullptr;
    fz_var(d); fz_var(g); bool ok = false;
    fz_try(m_ctx) {
        d = pdf_create_document(m_ctx); g = pdf_new_graft_map(m_ctx, d); pdf_obj *tr = pdf_trailer(m_ctx, m_doc);
        pdf_dict_put_drop(m_ctx, pdf_trailer(m_ctx, d), PDF_NAME(Root), pdf_graft_mapped_object(m_ctx, g, pdf_dict_get(m_ctx, tr, PDF_NAME(Root))));
        if (pdf_obj *i = pdf_dict_get(m_ctx, tr, PDF_NAME(Info))) pdf_dict_put_drop(m_ctx, pdf_trailer(m_ctx, d), PDF_NAME(Info), pdf_graft_mapped_object(m_ctx, g, i));
        pdf_write_options o = pdf_default_write_options; o.do_garbage = 1; pdf_save_document(m_ctx, d, QFile::encodeName(to).constData(), &o); ok = true;
    }
    fz_always(m_ctx) { pdf_drop_graft_map(m_ctx, g); pdf_drop_document(m_ctx, d); }
    fz_catch(m_ctx) error = QString::fromUtf8(fz_caught_message(m_ctx));
    return ok;
}
bool Engine::write(const QString &from, const QString &to, bool bake, const QString &pw, QString *err, const QList<int> &only, const QString &open) {
    fz_context *c = newContext(); bool ok = false; fz_var(ok);
    fz_try(c) {
        pdf_document *d = pdf_open_document(c, QFile::encodeName(from).constData()); if (pdf_needs_password(c, d)) pdf_authenticate_password(c, d, open.toUtf8().constData());
        if (!only.isEmpty()) pdf_rearrange_pages(c, d, only.size(), only.constData(), PDF_CLEAN_STRUCTURE_DROP);
        if (bake) pdf_bake_document(c, d, 1, 1);
        pdf_write_options o = pdf_default_write_options; o.do_garbage = 3; o.do_compress = 1; o.do_compress_images = 1; o.do_compress_fonts = 1; o.do_encrypt = PDF_ENCRYPT_NONE;
        if (!pw.isEmpty()) { o.do_encrypt = PDF_ENCRYPT_AES_256; o.permissions = ~0; qstrncpy(o.upwd_utf8, pw.toUtf8().constData(), sizeof o.upwd_utf8); qstrncpy(o.opwd_utf8, pw.toUtf8().constData(), sizeof o.opwd_utf8); }
        pdf_save_document(c, d, QFile::encodeName(to).constData(), &o); pdf_drop_document(c, d); ok = true;
    } fz_catch(c) { if (err) *err = QString::fromUtf8(fz_caught_message(c)); }
    fz_drop_context(c); return ok;
}
bool Engine::convert(const QString &from, const QString &to, const char *format, const char *opts, QString *err) {
    fz_context *c = newContext(); bool ok = false; fz_var(ok);
    fz_try(c) { fz_document *d = fz_open_document(c, QFile::encodeName(from).constData()); fz_document_writer *w = fz_new_document_writer(c, QFile::encodeName(to).constData(), format, opts); fz_write_document(c, w, d); fz_close_document_writer(c, w); fz_drop_document_writer(c, w); fz_drop_document(c, d); ok = true; }
    fz_catch(c) { if (err) *err = QString::fromUtf8(fz_caught_message(c)); }
    fz_drop_context(c); return ok;
}
