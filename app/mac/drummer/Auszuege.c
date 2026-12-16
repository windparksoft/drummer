#include "Auszuege.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "mupdf/fitz.h"
#include "mupdf/pdf.h"

#define STREIFEN 512

struct auszug_dok {
    fz_context *ctx;
    char *pfad;
    fz_document *doc;
    fz_document *doc_op;
    char fehler[512];
};

static void fehler_merken(auszug_dok *d, const char *was)
{
    snprintf(d->fehler, sizeof d->fehler, "%s: %s", was, fz_caught_message(d->ctx));
}

static void ausgabeprofil_entfernen(fz_context *ctx, pdf_document *pdf)
{
    pdf_obj *root = pdf_dict_get(ctx, pdf_trailer(ctx, pdf), PDF_NAME(Root));
    if (root)
        pdf_dict_del(ctx, root, PDF_NAME(OutputIntents));
    int n = pdf_count_pages(ctx, pdf);
    for (int i = 0; i < n; i++) {
        pdf_obj *s = pdf_lookup_page_obj(ctx, pdf, i);
        if (s)
            pdf_dict_del(ctx, s, PDF_NAME(OutputIntents));
    }
}

static void gstates_ueberdrucken(fz_context *ctx, pdf_obj *verz)
{
    int n = pdf_dict_len(ctx, verz);
    for (int i = 0; i < n; i++) {
        pdf_obj *g = pdf_dict_get_val(ctx, verz, i);
        if (pdf_is_dict(ctx, g)) {
            pdf_dict_put_bool(ctx, g, PDF_NAME(OP), 1);
            pdf_dict_put_bool(ctx, g, PDF_NAME(op), 1);
        }
    }
}

static void ueberdrucken_suchen(fz_context *ctx, pdf_obj *o, int tiefe)
{
    if (tiefe > 32 || !o || pdf_is_indirect(ctx, o))
        return;
    if (pdf_is_dict(ctx, o)) {
        int n = pdf_dict_len(ctx, o);
        for (int i = 0; i < n; i++) {
            pdf_obj *k = pdf_dict_get_key(ctx, o, i);
            pdf_obj *v = pdf_dict_get_val(ctx, o, i);
            if (pdf_name_eq(ctx, k, PDF_NAME(ExtGState))) {
                pdf_obj *verz = pdf_resolve_indirect(ctx, v);
                if (pdf_is_dict(ctx, verz))
                    gstates_ueberdrucken(ctx, verz);
            } else {
                ueberdrucken_suchen(ctx, v, tiefe + 1);
            }
        }
    } else if (pdf_is_array(ctx, o)) {
        int n = pdf_array_len(ctx, o);
        for (int i = 0; i < n; i++)
            ueberdrucken_suchen(ctx, pdf_array_get(ctx, o, i), tiefe + 1);
    }
}

static void alles_ueberdrucken(fz_context *ctx, pdf_document *pdf)
{
    int n = pdf_xref_len(ctx, pdf);
    for (int i = 1; i < n; i++) {
        pdf_obj *o = NULL;
        fz_try(ctx)
            o = pdf_load_object(ctx, pdf, i);
        fz_catch(ctx)
            o = NULL;
        if (o) {
            ueberdrucken_suchen(ctx, o, 0);
            pdf_drop_obj(ctx, o);
        }
    }

    pdf_obj *gs = pdf_add_new_dict(ctx, pdf, 3);
    fz_buffer *vorne = NULL;
    fz_try(ctx) {
        pdf_dict_put(ctx, gs, PDF_NAME(Type), PDF_NAME(ExtGState));
        pdf_dict_put_bool(ctx, gs, PDF_NAME(OP), 1);
        pdf_dict_put_bool(ctx, gs, PDF_NAME(op), 1);
        static const char inhalt[] = "/drummerOP gs\n";
        vorne = fz_new_buffer_from_copied_data(ctx, (const unsigned char *)inhalt, sizeof inhalt - 1);
        int seiten = pdf_count_pages(ctx, pdf);
        for (int i = 0; i < seiten; i++) {
            pdf_obj *s = pdf_lookup_page_obj(ctx, pdf, i);
            if (!s)
                continue;
            pdf_obj *res = pdf_dict_get(ctx, s, PDF_NAME(Resources));
            if (!pdf_is_dict(ctx, res)) {
                pdf_obj *geerbt = pdf_dict_get_inheritable(ctx, s, PDF_NAME(Resources));
                res = pdf_is_dict(ctx, geerbt) ? pdf_copy_dict(ctx, geerbt) : pdf_new_dict(ctx, pdf, 1);
                pdf_dict_put_drop(ctx, s, PDF_NAME(Resources), res);
            }
            pdf_obj *ext = pdf_dict_get(ctx, res, PDF_NAME(ExtGState));
            if (!pdf_is_dict(ctx, ext))
                ext = pdf_dict_put_dict(ctx, res, PDF_NAME(ExtGState), 1);
            pdf_dict_puts(ctx, ext, "drummerOP", gs);

            pdf_obj *strom = pdf_add_stream(ctx, pdf, vorne, NULL, 0);
            pdf_obj *alt = pdf_dict_get(ctx, s, PDF_NAME(Contents));
            pdf_obj *neu = pdf_new_array(ctx, pdf, 2);
            pdf_array_push_drop(ctx, neu, strom);
            if (pdf_is_array(ctx, alt)) {
                int k = pdf_array_len(ctx, alt);
                for (int j = 0; j < k; j++)
                    pdf_array_push(ctx, neu, pdf_array_get(ctx, alt, j));
            } else if (alt) {
                pdf_array_push(ctx, neu, alt);
            }
            pdf_dict_put_drop(ctx, s, PDF_NAME(Contents), neu);
        }
    }
    fz_always(ctx) {
        fz_drop_buffer(ctx, vorne);
        pdf_drop_obj(ctx, gs);
    }
    fz_catch(ctx)
        fz_rethrow(ctx);
}

static fz_document *dokument_laden(fz_context *ctx, const char *pfad, int ueberdrucken)
{
    fz_document *doc = fz_open_document(ctx, pfad);
    fz_try(ctx) {
        if (fz_needs_password(ctx, doc))
            fz_throw(ctx, FZ_ERROR_ARGUMENT, "verschlüsselt");
        pdf_document *pdf = pdf_document_from_fz_document(ctx, doc);
        if (!pdf)
            fz_throw(ctx, FZ_ERROR_ARGUMENT, "kein PDF");
        ausgabeprofil_entfernen(ctx, pdf);
        if (ueberdrucken)
            alles_ueberdrucken(ctx, pdf);
    }
    fz_catch(ctx) {
        fz_drop_document(ctx, doc);
        fz_rethrow(ctx);
    }
    return doc;
}

auszug_dok *auszug_oeffnen(const char *pfad, char *fehler, int fehlergroesse)
{
    fz_context *ctx = fz_new_context(NULL, NULL, 64 << 20);
    if (!ctx) {
        snprintf(fehler, fehlergroesse, "MuPDF: kein Speicher");
        return NULL;
    }
    auszug_dok *d = calloc(1, sizeof *d);
    d->ctx = ctx;
    d->pfad = strdup(pfad);
    fz_try(ctx) {
        fz_register_document_handlers(ctx);
        fz_disable_icc(ctx);
        d->doc = dokument_laden(ctx, pfad, 0);
    }
    fz_catch(ctx) {
        snprintf(fehler, fehlergroesse, "MuPDF: %s", fz_caught_message(ctx));
        auszug_schliessen(d);
        return NULL;
    }
    return d;
}

void auszug_schliessen(auszug_dok *d)
{
    if (!d)
        return;
    fz_drop_document(d->ctx, d->doc);
    fz_drop_document(d->ctx, d->doc_op);
    fz_drop_context(d->ctx);
    free(d->pfad);
    free(d);
}

int auszug_seitenzahl(auszug_dok *d)
{
    int n = -1;
    fz_try(d->ctx)
        n = fz_count_pages(d->ctx, d->doc);
    fz_catch(d->ctx) {
        fehler_merken(d, "Seiten zählen");
        n = -1;
    }
    return n;
}

const char *auszug_mupdf_version(void)
{
    return FZ_VERSION;
}

const char *auszug_fehler(auszug_dok *d)
{
    return d->fehler;
}

static fz_separations *seiten_separationen(fz_context *ctx, fz_page *s)
{
    fz_separations *seps = fz_page_separations(ctx, s);
    if (seps) {
        int n = fz_count_separations(ctx, seps);
        for (int i = 0; i < n; i++)
            fz_set_separation_behavior(ctx, seps, i, FZ_SEPARATION_SPOT);
    }
    return seps;
}

int auszug_farben(auszug_dok *d, int seite, auszug_farbe *farben, int hoechstens, int *uebrige)
{
    fz_context *ctx = d->ctx;
    fz_page *s = NULL;
    fz_separations *seps = NULL;
    fz_pixmap *pix = NULL;
    fz_device *dev = NULL;
    int anzahl = -1;
    *uebrige = 0;

    fz_var(s);
    fz_var(seps);
    fz_var(pix);
    fz_var(dev);
    fz_try(ctx) {
        s = fz_load_page(ctx, d->doc, seite);
        seps = seiten_separationen(ctx, s);
        int n = seps ? fz_count_separations(ctx, seps) : 0;
        if (n > hoechstens)
            n = hoechstens;
        for (int i = 0; i < n; i++) {
            auszug_farbe *f = &farben[i];
            snprintf(f->name, sizeof f->name, "%s", fz_separation_name(ctx, seps, i));
            float rgb[FZ_MAX_COLORS] = {0};
            fz_separation_equivalent(ctx, seps, i, fz_device_rgb(ctx), rgb, NULL, fz_default_color_params);
            uint32_t w = 0;
            for (int k = 0; k < 3; k++) {
                float v = rgb[k] < 0 ? 0 : rgb[k] > 1 ? 1 : rgb[k];
                w = (w << 8) | (uint32_t)(v * 255 + 0.5f);
            }
            f->ersatz = w;
            f->benutzt = 0;
        }

        fz_set_aa_level(ctx, 8);
        fz_irect r = fz_round_rect(fz_bound_page(ctx, s));
        pix = fz_new_pixmap_with_bbox(ctx, fz_device_cmyk(ctx), r, seps, 0);
        fz_clear_pixmap(ctx, pix);
        dev = fz_new_draw_device(ctx, fz_identity, pix);
        fz_run_page_contents(ctx, s, dev, fz_identity, NULL);
        fz_close_device(ctx, dev);

        int alle = seps ? fz_count_separations(ctx, seps) : 0;
        int b = pix->w, h = pix->h, kn = pix->n;
        for (int y = 0; y < h; y++) {
            const unsigned char *p = pix->samples + (size_t)y * pix->stride;
            for (int x = 0; x < b; x++, p += kn) {
                int prozess = p[0] | p[1] | p[2] | p[3];
                int pmax = p[0];
                for (int k = 1; k < 4; k++)
                    if (p[k] > pmax)
                        pmax = p[k];
                int smin = 255;
                for (int k = 0; k < alle; k++) {
                    if (k < n && p[4 + k])
                        farben[k].benutzt = 1;
                    if (p[4 + k] < smin)
                        smin = p[4 + k];
                }
                if (prozess && (alle == 0 || pmax > smin))
                    *uebrige = 1;
            }
        }
        anzahl = n;
    }
    fz_always(ctx) {
        fz_drop_device(ctx, dev);
        fz_drop_pixmap(ctx, pix);
        fz_drop_separations(ctx, seps);
        fz_drop_page(ctx, s);
    }
    fz_catch(ctx) {
        fehler_merken(d, "Farben lesen");
        anzahl = -1;
    }
    return anzahl;
}

static inline uint8_t grau_aus_rgb(int r, int g, int b)
{
    return (uint8_t)((299 * r + 587 * g + 114 * b + 500) / 1000);
}

int auszug_rechnen(auszug_dok *d, int seite, int ueberdrucken,
                   const double *matrizen, int lagen,
                   int breite, int hoehe,
                   const char *const *namen, int anzahl, int uebrige, int ganz,
                   uint8_t *grau)
{
    fz_context *ctx = d->ctx;
    fz_page *s = NULL;
    fz_display_list *liste = NULL;
    fz_separations *seps = NULL;
    fz_path *umriss = NULL;
    fz_pixmap *pix = NULL;
    fz_device *dev = NULL;
    int *kanal = NULL;
    int rc = -1;

    fz_var(s);
    fz_var(liste);
    fz_var(seps);
    fz_var(umriss);
    fz_var(pix);
    fz_var(dev);
    fz_var(kanal);
    fz_try(ctx) {
        if (ueberdrucken && !d->doc_op)
            d->doc_op = dokument_laden(ctx, d->pfad, 1);
        fz_document *doc = ueberdrucken ? d->doc_op : d->doc;
        s = fz_load_page(ctx, doc, seite);
        fz_rect b = fz_bound_page(ctx, s);
        liste = fz_new_display_list_from_page_contents(ctx, s);

        fz_colorspace *cs;
        int nseps = 0;
        if (ganz) {
            seps = fz_page_separations(ctx, s);
            if (seps) {
                nseps = fz_count_separations(ctx, seps);
                for (int i = 0; i < nseps; i++)
                    fz_set_separation_behavior(ctx, seps, i, FZ_SEPARATION_COMPOSITE);
            } else {
                seps = fz_new_separations(ctx, 0);
            }
            cs = fz_device_rgb(ctx);
        } else {
            seps = seiten_separationen(ctx, s);
            nseps = seps ? fz_count_separations(ctx, seps) : 0;
            cs = fz_device_cmyk(ctx);
            kanal = fz_malloc(ctx, sizeof(int) * (nseps + 1));
            for (int i = 0; i < nseps; i++) {
                kanal[i] = 0;
                const char *sn = fz_separation_name(ctx, seps, i);
                for (int k = 0; k < anzahl; k++)
                    if (sn && namen[k] && !strcmp(sn, namen[k]))
                        kanal[i] = 1;
            }
        }

        umriss = fz_new_path(ctx);
        fz_rectto(ctx, umriss, b.x0, b.y0, b.x1, b.y1);

        fz_matrix zu_cg = fz_make_matrix(1, 0, 0, -1, -b.x0, b.y1);
        fz_matrix zu_zeile = fz_make_matrix(1, 0, 0, -1, 0, hoehe);

        fz_set_aa_level(ctx, 0);
        for (int y0 = 0; y0 < hoehe; y0 += STREIFEN) {
            int y1 = y0 + STREIFEN < hoehe ? y0 + STREIFEN : hoehe;
            fz_irect streifen = fz_make_irect(0, y0, breite, y1);
            pix = fz_new_pixmap_with_bbox(ctx, cs, streifen, seps, 0);
            if (ganz)
                fz_clear_pixmap_with_value(ctx, pix, 255);
            else
                fz_clear_pixmap(ctx, pix);
            dev = fz_new_draw_device(ctx, fz_identity, pix);
            for (int l = 0; l < lagen; l++) {
                const double *m = matrizen + 6 * l;
                fz_matrix lage = fz_make_matrix((float)m[0], (float)m[1], (float)m[2], (float)m[3],
                                                (float)m[4], (float)m[5]);
                fz_matrix ctm = fz_concat(fz_concat(zu_cg, lage), zu_zeile);
                fz_clip_path(ctx, dev, umriss, 0, ctm, fz_infinite_rect);
                fz_run_display_list(ctx, liste, dev, ctm, fz_rect_from_irect(streifen), NULL);
                fz_pop_clip(ctx, dev);
            }
            fz_close_device(ctx, dev);
            fz_drop_device(ctx, dev);
            dev = NULL;

            int kn = pix->n;
            for (int y = y0; y < y1; y++) {
                const unsigned char *p = pix->samples + (size_t)(y - y0) * pix->stride;
                uint8_t *z = grau + (size_t)y * breite;
                for (int x = 0; x < breite; x++, p += kn) {
                    if (ganz) {
                        z[x] = grau_aus_rgb(p[0], p[1], p[2]);
                        continue;
                    }
                    int menge = 0;
                    if (uebrige) {
                        int r = 255 - p[0] - p[3], g = 255 - p[1] - p[3], bl = 255 - p[2] - p[3];
                        menge = 255 - grau_aus_rgb(r < 0 ? 0 : r, g < 0 ? 0 : g, bl < 0 ? 0 : bl);
                    }
                    for (int k = 0; k < nseps; k++)
                        if (kanal[k])
                            menge += p[4 + k];
                    z[x] = (uint8_t)(menge >= 255 ? 0 : 255 - menge);
                }
            }
            fz_drop_pixmap(ctx, pix);
            pix = NULL;
        }
        rc = 0;
    }
    fz_always(ctx) {
        fz_drop_device(ctx, dev);
        fz_drop_pixmap(ctx, pix);
        fz_drop_path(ctx, umriss);
        fz_drop_separations(ctx, seps);
        fz_drop_display_list(ctx, liste);
        fz_drop_page(ctx, s);
        fz_free(ctx, kanal);
    }
    fz_catch(ctx) {
        fehler_merken(d, "Auszug rechnen");
        rc = -1;
    }
    return rc;
}
