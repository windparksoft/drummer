#include <math.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include "riso_kern.h"
#include "riso_gamma.h"
#include "riso_phasen_6x6.h"
#include "riso_geometrie.h"
#include "riso_geometrie_6x6.h"
#include "riso_farben.h"
#include "riso_blaurauschen.h"
#include "risokorn_kurven.h"

#define SCREEN_DIR "/Library/Printers/EZ570-Rasterizer/Screens"

#define THUMB_W 100
#define THUMB_H 141
#define THUMB_BYTES (14 + 40 + 256 * 4 + THUMB_W * THUMB_H)

static const unsigned char e_block[64] = {
    0x00, 0x00, 0x00, 0x05, 0x00, 0x01, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x0c, 0x00, 0x00, 0x00, 0xd2,
    0x01, 0x29, 0x00, 0x00, 0x00, 0x00, 0x00, 0x0a
};

struct screen {
    int w, h, dx, dy;
    unsigned char *thr;
};

struct seite {
    int breite, zeilen, yoff, xoff;
    size_t bpl_out;
};

struct zelt {
    int w, pos;
    uint32_t *h, *r, *s1, *s2;
};

#define ZEICH_RING 80

struct riso_kern {
    struct riso_optionen o;
    riso_senke senke;
    void *senkeziel;
    riso_log log;
    void *logziel;
    riso_punkte punkte;
    void *punkteziel;
    int fehler;

    struct screen sc, sc2, *akt;
    char stamm[64], stamm2[64];
    int trommel;
    const unsigned char *kurve;
    const unsigned short *kurve_korn;

    char jobname[256], hostname[256], zeit[64];
    int kopf_geschrieben;
    int page;

    struct seite sp;
    unsigned px_breite, px_hoehe, xdpi, ydpi;
    unsigned blatt_zeile, blatt_spalte;
    unsigned raster_breite;
    unsigned char *grau;
    unsigned char *bits, *packed;
    unsigned char *thumb;
    int thumb_j;

    int verf, gx, gy, ncx, ncy, cy, band_rows;
    int zr, zf, zrows[32];
    float amp;
    float lut[256];
    float *sum, *ebuf, *e0, *e1, *e2;
    float *voll, *vvor;
    int *cnt;
    unsigned char *on, *band;
    const unsigned short *blau;
    float rhist[16];
    unsigned char hilbert[32 * 32][2];
    unsigned rnd_state;

    int zn, zul_um;
    float frei;
    float *deck;
    unsigned char *tinte, *tz[5];
    uint16_t *maske, *mz[5];

    int zeich_ein, zeich_rx1, zeich_rx2;
    struct zelt zt[4];
    uint32_t *zeich_tmp;
    unsigned char *zeich_grau, *zeich_aus;
    uint16_t *zeich_mittel;
};

static void meld(riso_kern_t *k, int stufe, const char *fmt, ...)
{
    char buf[512];
    va_list ap;

    if (!k->log)
        return;
    va_start(ap, fmt);
    vsnprintf(buf, sizeof buf, fmt, ap);
    va_end(ap);
    k->log(k->logziel, stufe, buf);
}

static void raw(riso_kern_t *k, const void *p, size_t n)
{
    if (k->fehler || !n || !k->senke)
        return;
    if (k->senke(k->senkeziel, p, n)) {
        meld(k, 2, "Schreiben fehlgeschlagen");
        k->fehler = 1;
    }
}

static void byte(riso_kern_t *k, int c)
{
    unsigned char b = (unsigned char)c;

    raw(k, &b, 1);
}

static void cmd(riso_kern_t *k, const char *fmt, ...)
{
    char buf[256];
    va_list ap;
    int n;

    va_start(ap, fmt);
    n = vsnprintf(buf, sizeof buf, fmt, ap);
    va_end(ap);
    byte(k, 0x1e);
    raw(k, buf, (size_t)n);
}

static void record_bin(riso_kern_t *k, const char *art, const void *daten, size_t len,
                       int breite)
{
    char kopf[16];
    int n = snprintf(kopf, sizeof kopf, "%s%0*d", art, breite, (int)len);

    cmd(k, "&%zu&n", (size_t)(1 + n + 1 + len));
    byte(k, 0x1f);
    raw(k, kopf, (size_t)n);
    byte(k, 0x1f);
    raw(k, daten, len);
}

static void record(riso_kern_t *k, const char *art, const char *text, int breite)
{
    record_bin(k, art, text, strlen(text), breite);
}

static void thumbnail_write(riso_kern_t *k, const unsigned char *grau)
{
    unsigned char *bmp = calloc(THUMB_BYTES, 1);
    unsigned char *p;
    int i, j;

    if (!bmp) {
        meld(k, 2, "kein Speicher fuer das Vorschaubild");
        k->fehler = 1;
        return;
    }
    bmp[0] = 'B'; bmp[1] = 'M';
    bmp[2] = (unsigned char)(THUMB_BYTES & 0xff);
    bmp[3] = (unsigned char)(THUMB_BYTES >> 8 & 0xff);
    bmp[4] = (unsigned char)(THUMB_BYTES >> 16 & 0xff);
    bmp[10] = 0x36; bmp[11] = 0x04;
    bmp[14] = 40;
    bmp[18] = THUMB_W;
    bmp[22] = (unsigned char)(THUMB_H & 0xff);
    bmp[26] = 1;
    bmp[28] = 8;
    bmp[34] = (unsigned char)(THUMB_W * THUMB_H & 0xff);
    bmp[35] = (unsigned char)(THUMB_W * THUMB_H >> 8 & 0xff);
    p = bmp + 54;
    for (i = 0; i < 256; i++) {
        *p++ = (unsigned char)i;
        *p++ = (unsigned char)i;
        *p++ = (unsigned char)i;
        *p++ = 0;
    }
    for (j = 0; j < THUMB_H; j++)
        memcpy(bmp + 1078 + (size_t)(THUMB_H - 1 - j) * THUMB_W,
               grau + (size_t)j * THUMB_W, THUMB_W);
    record_bin(k, "THUM", bmp, THUMB_BYTES, 6);
    free(bmp);
}

static int u16(const unsigned char *p) { return p[0] | p[1] << 8; }
static unsigned u32(const unsigned char *p)
{
    return (unsigned)p[0] | (unsigned)p[1] << 8 | (unsigned)p[2] << 16 | (unsigned)p[3] << 24;
}

static int screen_load(riso_kern_t *k, struct screen *s, const char *path, const char *stamm)
{
    unsigned char kopf[8], eintrag[12], blk[8];
    unsigned off, size;
    FILE *f = fopen(path, "rb");
    int i;

    if (!f) {
        meld(k, 2, "%s nicht lesbar", path);
        return -1;
    }
    if (fread(kopf, 1, 8, f) != 8 || memcmp(kopf, "tHsG", 4)) {
        meld(k, 2, "%s ist keine .hft", path);
        fclose(f);
        return -1;
    }
    if (fread(eintrag, 1, 12, f) != 12) {
        fclose(f);
        return -1;
    }
    off = u32(eintrag + 4);
    size = u32(eintrag + 8);
    if (fseek(f, (long)off, SEEK_SET) || fread(blk, 1, 8, f) != 8) {
        fclose(f);
        return -1;
    }
    s->w = u16(blk);
    s->h = u16(blk + 2);
    if (s->w <= 0 || s->h <= 0 || (unsigned)(s->w * s->h) + 8 > size) {
        meld(k, 2, "%s hat unplausible Zellmasse %dx%d", path, s->w, s->h);
        fclose(f);
        return -1;
    }
    s->thr = malloc((size_t)s->w * s->h);
    if (!s->thr || fread(s->thr, 1, (size_t)s->w * s->h, f) != (size_t)s->w * s->h) {
        meld(k, 2, "Rasterdatei zu kurz");
        fclose(f);
        return -1;
    }
    fclose(f);

    s->dx = s->dy = 0;
    for (i = 0; riso_phasen[i].hft; i++)
        if (!strcmp(riso_phasen[i].hft, stamm)) {
            s->dx = riso_phasen[i].dx;
            s->dy = riso_phasen[i].dy;
            return 0;
        }
    for (i = 0; riso_phasen_6x6[i].hft; i++)
        if (!strcmp(riso_phasen_6x6[i].hft, stamm)) {
            s->dx = riso_phasen_6x6[i].dx;
            s->dy = riso_phasen_6x6[i].dy;
            return 0;
        }
    return 0;
}

static size_t packbits(const unsigned char *src, size_t n, unsigned char *dst)
{
    size_t i = 0, o = 0, lit = 0;

    while (i < n) {
        unsigned char c = src[i];
        const unsigned char *p = src + i - lit;

        if (lit >= 2 && p[lit - 1] == c && p[lit - 2] == c) {
            size_t run = 3;

            if (lit > 2) {
                dst[o++] = (unsigned char)(lit - 2 - 1);
                memcpy(dst + o, p, lit - 2);
                o += lit - 2;
            }
            i++;
            while (i < n && src[i] == c && run < 128) {
                run++;
                i++;
            }
            dst[o++] = (unsigned char)(257 - run);
            dst[o++] = c;
            lit = 0;
            continue;
        }
        if (lit == 126) {
            dst[o++] = (unsigned char)(lit - 1);
            memcpy(dst + o, p, lit);
            o += lit;
            lit = 0;
        }
        lit++;
        i++;
    }
    if (lit) {
        dst[o++] = (unsigned char)(lit - 1);
        memcpy(dst + o, src + n - lit, lit);
        o += lit;
    }
    return o;
}

static void zeile_schreiben(riso_kern_t *k, unsigned zeile, const unsigned char *bits,
                            size_t bpl, int v, int xoff)
{
    size_t n;

    if (k->fehler)
        return;
    if (k->punkte && k->punkte(k->punkteziel, zeile, bits, bpl)) {
        meld(k, 2, "Punktbild: Abnehmer meldet Fehler");
        k->fehler = 1;
        return;
    }
    if (!k->senke)
        return;
    n = packbits(bits, bpl, k->packed);

    cmd(k, "&%d&V", v);
    cmd(k, "&%d&H", xoff);
    cmd(k, "&%zu&i", n);
    raw(k, k->packed, n);
}

static float rnd01(riso_kern_t *k)
{
    unsigned s = k->rnd_state;

    s ^= s << 13;
    s ^= s >> 17;
    s ^= s << 5;
    k->rnd_state = s;
    return (float)(s >> 8) * (1.0f / 16777216.0f);
}

void riso_optionen_vorgabe(struct riso_optionen *o)
{
    memset(o, 0, sizeof *o);
    o->original   = 1;
    o->halftone   = 3;
    o->screenfreq = 71;
    o->angle      = 45;
    o->grain      = 0;
    o->spread     = 25;
    o->noise      = 15;
    o->process    = 1;
    o->tray       = 8;
    o->rotate     = 14;
    o->speed      = 19;
    o->density    = 25;
    o->copies     = 1;
    o->langcode   = 1;
    o->xdpi       = 300;
    o->ydpi       = 600;
    o->trommel    = 0;
    o->farbcode   = 1001;
    o->zweifarbig = 0;
    o->farbcode2  = 1003;
    o->angle2     = 15;
    o->density2   = 25;
}

static const struct riso_farbkennung *farbkennung(int code)
{
    size_t i;

    for (i = 0; i < sizeof riso_farbkennungen / sizeof riso_farbkennungen[0]; i++)
        if (riso_farbkennungen[i].code == code)
            return &riso_farbkennungen[i];
    return NULL;
}

int riso_farbcode_gueltig(int code)
{
    return farbkennung(code) != NULL;
}

static int ist_6x6(unsigned xdpi, unsigned ydpi)
{
    return xdpi == 600 && ydpi == 600;
}

static int winkel_gibt_es(int a)
{
    return a == 0 || a == 15 || a == 30 || a == 45 || a == 60 || a == 75;
}

void riso_optionen_pruefen(struct riso_optionen *o, riso_log log, void *logziel)
{
    if (o->zweifarbig && o->trommel) {
        if (log)
            log(logziel, 1, "zweifarbig gilt keine einzelne Trommel, nehme beide");
        o->trommel = 0;
    }
    if (!winkel_gibt_es(o->angle)) {
        if (log) {
            char b[128];

            snprintf(b, sizeof b, "RIAngle=%d gibt es nicht, nehme 45 Grad", o->angle);
            log(logziel, 1, b);
        }
        o->angle = 45;
    }
    if (o->diffusion < 0 || o->diffusion >= RISO_DIFF_ANZAHL) {
        if (log) {
            char b[128];

            snprintf(b, sizeof b, "Kornverfahren %d gibt es nicht, nehme das bisherige",
                     o->diffusion);
            log(logziel, 1, b);
        }
        o->diffusion = RISO_DIFF_WIE_BISHER;
    }
    if (o->grain > 80)
        o->grain = 80;
    if (o->grain < 0)
        o->grain = 0;
    if (o->spread < 0)
        o->spread = 0;
    if (o->spread > 100)
        o->spread = 100;
    if (o->noise < 0)
        o->noise = 0;
    if (o->noise > 100)
        o->noise = 100;
    if (o->zeichnung < 0)
        o->zeichnung = 0;
    if (o->zeichnung > 100)
        o->zeichnung = 100;
    if (o->copies < 1)
        o->copies = 1;
    if (!o->xdpi && !o->ydpi) {
        o->xdpi = 300;
        o->ydpi = 600;
    }
    if (!(o->xdpi == 300 && o->ydpi == 600) && !ist_6x6(o->xdpi, o->ydpi)) {
        if (log) {
            char b[128];

            snprintf(b, sizeof b, "%ux%u dpi gibt es nicht, nehme 300x600", o->xdpi, o->ydpi);
            log(logziel, 1, b);
        }
        o->xdpi = 300;
        o->ydpi = 600;
    }
    if (o->trommel < 0 || o->trommel > 2) {
        if (log) {
            char b[128];

            snprintf(b, sizeof b, "Trommel %d gibt es nicht, nehme den einfarbigen Strom",
                     o->trommel);
            log(logziel, 1, b);
        }
        o->trommel = 0;
    }
    if (!riso_farbcode_gueltig(o->farbcode)) {
        int vorgabe = o->trommel == 2 ? 1003 : 1001;

        if (log && o->farbcode) {
            char b[128];

            snprintf(b, sizeof b, "Farbcode %d kennt RISO nicht, nehme %d", o->farbcode, vorgabe);
            log(logziel, 1, b);
        }
        o->farbcode = vorgabe;
    }
    if (o->zweifarbig) {
        o->zweifarbig = 1;
        if (!winkel_gibt_es(o->angle2)) {
            if (log) {
                char b[128];

                snprintf(b, sizeof b, "Winkel %d fuer Trommel 2 gibt es nicht, nehme 15 Grad",
                         o->angle2);
                log(logziel, 1, b);
            }
            o->angle2 = 15;
        }
        if (o->density2 < 25 || o->density2 > 30)
            o->density2 = 25;
        if (!riso_farbcode_gueltig(o->farbcode2)) {
            if (log && o->farbcode2) {
                char b[128];

                snprintf(b, sizeof b, "Farbcode %d kennt RISO nicht, nehme 1003 fuer Trommel 2",
                         o->farbcode2);
                log(logziel, 1, b);
            }
            o->farbcode2 = 1003;
        }
    }
}

int riso_langcode(void)
{
    const char *l = getenv("LANG");

    if (!l)
        return 1;
    if (!strncmp(l, "de", 2)) return 3;
    if (!strncmp(l, "fr", 2)) return 4;
    if (!strncmp(l, "ja", 2)) return 18;
    return 1;
}

static const struct riso_geometrie *geo_tabelle(unsigned xdpi, unsigned ydpi)
{
    if (xdpi == 300 && ydpi == 600)
        return riso_geometrien;
    if (ist_6x6(xdpi, ydpi))
        return riso_geometrien_6x6;
    return NULL;
}

static const struct riso_geometrie *geo_finden(const char *format, unsigned w, unsigned h,
                                               unsigned xdpi, unsigned ydpi)
{
    const struct riso_geometrie *tab = geo_tabelle(xdpi, ydpi);
    int gi;

    for (gi = 0; tab && tab[gi].pagesize; gi++) {
        const struct riso_geometrie *g = &tab[gi];

        if ((format && !strcmp(g->pagesize, format)) || (g->rw == w && g->rh == h))
            return g;
    }
    return NULL;
}

int riso_frei_pt(int pt_breite, int pt_hoehe, unsigned xdpi, unsigned ydpi,
                 struct riso_frei *f)
{
    long mb, mh, b, z;

    memset(f, 0, sizeof *f);
    if (!(xdpi == 300 && ydpi == 600) && !ist_6x6(xdpi, ydpi))
        return -1;
    if (pt_breite <= 0 || pt_hoehe <= 0)
        return -1;
    mb = (long)pt_breite * 1000 / 72;
    mh = (long)pt_hoehe * 1000 / 72;
    b = mb * (long)xdpi / 1000 - (xdpi == 300 ? 70 : 140);
    z = mh * 600 / 1000 - 165;
    f->pt_breite = pt_breite;
    f->pt_hoehe  = pt_hoehe;
    f->mm_breite = (int)((mb * 254 + 5000) / 10000);
    f->mm_hoehe  = (int)((mh * 254 + 5000) / 10000);
    f->breite    = b > 0 ? (unsigned)b : 0;
    f->zeilen    = z > 0 ? (unsigned)z : 0;
    f->yoff      = 118;
    return 0;
}

int riso_frei_mm(double breite_mm, double hoehe_mm, unsigned xdpi, unsigned ydpi,
                 struct riso_frei *f)
{
    double wpt = breite_mm * 72.0 / 25.4, hpt = hoehe_mm * 72.0 / 25.4;
    double rw, rh;

    if (breite_mm < RISO_FREI_MIN_MM || breite_mm > RISO_FREI_MAX_BREITE ||
        hoehe_mm < RISO_FREI_MIN_MM || hoehe_mm > RISO_FREI_MAX_HOEHE) {
        memset(f, 0, sizeof *f);
        return -1;
    }
    if (riso_frei_pt((int)wpt, (int)hpt, xdpi, ydpi, f))
        return -1;
    rw = floor((wpt - RISO_FREI_RAND_LINKS - RISO_FREI_RAND_RECHTS) * xdpi / 72.0 + 0.5);
    rh = floor((hpt - RISO_FREI_RAND_UNTEN - RISO_FREI_RAND_OBEN) * ydpi / 72.0 + 0.5);
    f->rw = (unsigned)rw;
    f->rh = (unsigned)rh;
    if (f->breite > f->rw)
        f->breite = f->rw;
    if (f->zeilen > f->rh)
        f->zeilen = f->rh;
    return 0;
}

static void seite_masse(riso_kern_t *k, const struct riso_seitenmass *m, struct seite *sp)
{
    const struct riso_geometrie *geo = geo_finden(m->format, k->px_breite, k->px_hoehe,
                                                  m->xdpi, m->ydpi);
    struct riso_frei frei;

    if (geo) {
        sp->breite = geo->breite;
        sp->zeilen = geo->zeilen;
        sp->yoff   = geo->yoff;
    } else if (m->blatt_breite_pt > 0 && m->blatt_hoehe_pt > 0 &&
               !riso_frei_pt(m->blatt_breite_pt, m->blatt_hoehe_pt, m->xdpi, m->ydpi, &frei)) {
        sp->breite = (int)frei.breite;
        sp->zeilen = (int)frei.zeilen;
        sp->yoff   = (int)frei.yoff;
        meld(k, 0, "Freies Format %d x %d pt (%d x %d mm): %d Spalten, %d Zeilen",
             m->blatt_breite_pt, m->blatt_hoehe_pt, frei.mm_breite, frei.mm_hoehe,
             sp->breite, sp->zeilen);
    } else {
        sp->breite = (int)k->px_breite;
        sp->zeilen = (int)k->px_hoehe;
        sp->yoff   = (int)(m->rand_oben_pt * (double)m->ydpi / 72.0);
        meld(k, 1, "Format %s (%ux%u bei %ux%u dpi) nicht vermessen, nehme das ganze Raster",
             m->format ? m->format : "?", k->px_breite, k->px_hoehe, m->xdpi, m->ydpi);
    }
    sp->xoff = (int)(m->rand_links_pt * (double)m->xdpi / 72.0);

    if (m->zeilen_vorgabe > 0)
        sp->zeilen = m->zeilen_vorgabe;
    if (sp->zeilen > (int)k->px_hoehe)
        sp->zeilen = (int)k->px_hoehe;
    if (sp->breite > (int)k->px_breite)
        sp->breite = (int)k->px_breite;

    sp->bpl_out = ((size_t)sp->breite + 31) / 32 * 4;
}

static int raster_laden(riso_kern_t *k, const char *screens, const char *raster, int angle,
                        struct screen *sc, char *stamm, size_t stammgr)
{
    char pfad[1024];

    snprintf(stamm, stammgr, "gekoernt");
    if (k->o.halftone != 4 && raster && *raster) {
        const char *name = strrchr(raster, '/');
        size_t len;

        name = name ? name + 1 : raster;
        len = strlen(name);
        if (len > 4 && !strcmp(name + len - 4, ".hft"))
            len -= 4;
        snprintf(stamm, stammgr, "%.*s", (int)len, name);
        if (strchr(raster, '/'))
            snprintf(pfad, sizeof pfad, "%s", raster);
        else
            snprintf(pfad, sizeof pfad, "%s/%s.hft",
                     screens && *screens ? screens : SCREEN_DIR, stamm);
        if (screen_load(k, sc, pfad, stamm)) {
            meld(k, 2, "Rasterdatei %s fehlt oder ist kaputt", pfad);
            return -1;
        }
    } else if (k->o.halftone != 4) {
        const char *aufl = ist_6x6(k->o.xdpi, k->o.ydpi) ? "6x6" : "3x6";

        if (!screens || !*screens)
            screens = SCREEN_DIR;
        if (k->o.halftone == 5)
            snprintf(stamm, stammgr, "ht6");
        else if (k->o.original == 2)
            snprintf(stamm, stammgr, "ht5_%s_%d", aufl, angle);
        else
            snprintf(stamm, stammgr, "ht1_%s_%d_%d", aufl, k->o.screenfreq, angle);
        snprintf(pfad, sizeof pfad, "%s/%s.hft", screens, stamm);

        if (angle == 45 && k->o.halftone == 3 && access(pfad, R_OK) != 0) {
            char ersatz[64];

            snprintf(ersatz, sizeof ersatz, "%s_eigen", stamm);
            snprintf(pfad, sizeof pfad, "%s/%s.hft", screens, ersatz);
            if (access(pfad, R_OK) == 0) {
                meld(k, 1, "%s.hft fehlt (RISOs Datei aus dem EZ-5x1-Treiber%s). "
                     "Nehme das eigene Raster %s.hft — druckt, ist aber nicht "
                     "byte-gleich mit RISOs Filter.", stamm,
                     ist_6x6(k->o.xdpi, k->o.ydpi) ? ", bei 600 x 600 nur im Pruefstand"
                     : ", uebernimmt raster-uebernehmen.sh", ersatz);
                snprintf(stamm, stammgr, "%s", ersatz);
            } else {
                snprintf(pfad, sizeof pfad, "%s/%s.hft", screens, stamm);
            }
        }
        if (screen_load(k, sc, pfad, stamm)) {
            meld(k, 2, "Rasterdateien fehlen. Erwartet werden sie in %s; erzeugt "
                 "werden sie mit tools/build-screens.py.", screens);
            return -1;
        }
    }
    return 0;
}

riso_kern_t *riso_kern_neu(const struct riso_optionen *o, const struct riso_kopf *kopf,
                           const char *screens,
                           riso_senke senke, void *senkeziel,
                           riso_log log, void *logziel)
{
    riso_kern_t *k = calloc(1, sizeof *k);

    if (!k)
        return NULL;
    k->o = *o;
    if (!k->o.xdpi && !k->o.ydpi) {
        k->o.xdpi = 300;
        k->o.ydpi = 600;
    }
    k->senke = senke;
    k->senkeziel = senkeziel;
    k->log = log;
    k->logziel = logziel;

    snprintf(k->jobname, sizeof k->jobname, "%s",
             kopf->jobname && *kopf->jobname ? kopf->jobname : "DefaultFileName");
    snprintf(k->hostname, sizeof k->hostname, "%s",
             kopf->hostname && *kopf->hostname ? kopf->hostname : "DefaultIDName");
    snprintf(k->zeit, sizeof k->zeit, "%s", kopf->zeit ? kopf->zeit : "");

    if (raster_laden(k, screens, k->o.raster, k->o.angle, &k->sc, k->stamm, sizeof k->stamm)) {
        free(k->sc.thr);
        free(k);
        return NULL;
    }
    snprintf(k->stamm2, sizeof k->stamm2, "%s", k->stamm);
    if (k->o.zweifarbig) {
        const char *r2 = k->o.raster2 && *k->o.raster2 ? k->o.raster2 : k->o.raster;

        if (raster_laden(k, screens, r2, k->o.angle2, &k->sc2, k->stamm2, sizeof k->stamm2)) {
            free(k->sc.thr);
            free(k->sc2.thr);
            free(k);
            return NULL;
        }
    }
    k->akt = &k->sc;
    k->kurve      = (k->o.original != 2) ? riso_gamma_foto
                    : ist_6x6(k->o.xdpi, k->o.ydpi) ? riso_gamma_linie_6x6 : riso_gamma_linie;
    k->kurve_korn = (k->o.original == 2) ? kurve_linie : kurve_foto;

    k->thumb = malloc(THUMB_W * THUMB_H);
    if (!k->thumb) {
        free(k->sc.thr);
        free(k->sc2.thr);
        free(k);
        return NULL;
    }
    return k;
}

const char *riso_kern_raster(const riso_kern_t *k)
{
    return k->stamm;
}

const char *riso_kern_raster2(const riso_kern_t *k)
{
    return k->stamm2;
}

void riso_kern_seitennummer(riso_kern_t *k, int nummer)
{
    k->page = nummer > 0 ? nummer - 1 : 0;
}

void riso_kern_punkte(riso_kern_t *k, riso_punkte f, void *ziel)
{
    k->punkte = f;
    k->punkteziel = ziel;
}

void riso_kern_bildmass(const riso_kern_t *k, struct riso_bildmass *b)
{
    b->seite  = k->page;
    b->breite = k->sp.breite;
    b->zeilen = k->sp.zeilen;
    b->bpl    = k->sp.bpl_out;
    b->xoff   = k->sp.xoff;
    b->yoff   = k->sp.yoff;
    b->xdpi   = k->xdpi;
    b->ydpi   = k->ydpi;
    b->trommel = k->trommel;
}

int riso_kern_zeilen(const riso_kern_t *k)
{
    return k->sp.zeilen;
}

static void auszug_kopf(riso_kern_t *k)
{
    const struct riso_farbkennung *f =
        farbkennung(k->o.zweifarbig && k->trommel == 2 ? k->o.farbcode2 : k->o.farbcode);

    if (!f)
        f = farbkennung(1001);
    cmd(k, "&%d;%d;%d;%d&O", f->code, f->rgb[0], f->rgb[1], f->rgb[2]);
    cmd(k, "&%d;%d;%d;%d&o", f->code, f->lab[0], f->lab[1], f->lab[2]);
    cmd(k, "&1&M");
}

static void zeichnung_frei(riso_kern_t *k);

static void seite_frei(riso_kern_t *k)
{
    free(k->grau);   k->grau = NULL;
    free(k->bits);   k->bits = NULL;
    free(k->packed); k->packed = NULL;
    free(k->sum);    k->sum = NULL;
    free(k->voll);   k->voll = NULL;
    free(k->vvor);   k->vvor = NULL;
    free(k->cnt);    k->cnt = NULL;
    free(k->on);     k->on = NULL;
    free(k->band);   k->band = NULL;
    free(k->ebuf);   k->ebuf = NULL;
    free(k->deck);   k->deck = NULL;
    free(k->tinte);  k->tinte = NULL;
    free(k->maske);  k->maske = NULL;
    zeichnung_frei(k);
}

#define RIEM_B 32
#define RIEM_Q 16

#define ADAPTIV_K 1.5f

const char *riso_diffusion_name(int d)
{
    switch (d) {
    case RISO_DIFF_FLOYD:        return "Floyd-Steinberg";
    case RISO_DIFF_STUCKI:       return "Stucki";
    case RISO_DIFF_ADAPTIV:      return "Adaptives FS 3x3";
    case RISO_DIFF_ATKINSON:     return "Atkinson";
    case RISO_DIFF_BLAURAUSCHEN: return "Blaues Rauschen";
    case RISO_DIFF_JJN:          return "Jarvis-Judice-Ninke";
    case RISO_DIFF_RIEMERSMA:    return "Riemersma";
    case RISO_DIFF_SIERRA_LITE:  return "Sierra-2-4A";
    case RISO_DIFF_SIERRA:       return "Sierra";
    case RISO_DIFF_ZULAUF:       return "Diffusion mit Zulauf";
    default:                     return "wie bisher";
    }
}

static void hilbert_punkt(int n, int d, int *x, int *y)
{
    int s, rx, ry, t = d, h;

    *x = *y = 0;
    for (s = 1; s < n; s *= 2) {
        rx = 1 & (t / 2);
        ry = 1 & (t ^ rx);
        if (ry == 0) {
            if (rx == 1) {
                *x = s - 1 - *x;
                *y = s - 1 - *y;
            }
            h = *x; *x = *y; *y = h;
        }
        *x += s * rx;
        *y += s * ry;
        t /= 4;
    }
}

#define ZUL_BEZUG 25

#define ZUL_FLACH 50

#define ZUL_MAX 14
static const signed char zul_dx[ZUL_MAX] = { -1, 0, 1, -1, 1, -1, 0, 1, -1, 0, 1, -1, 0, 1 };
static const signed char zul_dy[ZUL_MAX] = { -1, -1, -1, 0, 0, 1, 1, 1, -2, -2, -2, 2, 2, 2 };
static const unsigned char zul_gegen[ZUL_MAX] = { 7, 6, 5, 4, 3, 2, 1, 0, 13, 12, 11, 10, 9, 8 };

#define ZUL_LICHT 0.3f
#define ZUL_TIEF 0.2f

#define ZUL_SX 32
#define ZUL_SY 16
#define ZUL_WORTE (ZUL_SX * ZUL_SY / 64)

static int zulauf_vorbereiten(riso_kern_t *k)
{
#pragma STDC FP_CONTRACT OFF
    double a = k->gx * 25400.0 / k->xdpi, b = k->gy * 25400.0 / k->ydpi;
    double s = a > 1.5 * b ? ZUL_FLACH : a;
    uint64_t nachbar[ZUL_MAX][ZUL_WORTE], *menge;
    size_t breit = (size_t)k->ncx + 2, m, anzahl;
    int n, i, j;

    if (k->o.spread < s)
        s = k->o.spread;
    k->zul_um = (int)(s + 0.5);
    k->zn = s >= b ? 14 : 8;
    anzahl = (size_t)1 << k->zn;
    k->deck = malloc(anzahl * sizeof(float));
    k->tinte = malloc(5 * breit);
    k->maske = calloc(5 * breit, sizeof(uint16_t));
    menge = malloc(anzahl * sizeof *menge * ZUL_WORTE);
    if (!k->deck || !k->tinte || !k->maske || !menge) {
        free(menge);
        return -1;
    }

    memset(nachbar, 0, sizeof nachbar);
    for (n = 0; n < k->zn; n++)
        for (j = 0; j < ZUL_SY; j++)
            for (i = 0; i < ZUL_SX; i++) {
                double x = (i + 0.5) * a / ZUL_SX, y = (j + 0.5) * b / ZUL_SY;
                double dx = zul_dx[n] < 0 ? x : zul_dx[n] > 0 ? a - x : 0;
                double dy = zul_dy[n] < 0 ? y - (zul_dy[n] + 1) * b
                          : zul_dy[n] > 0 ? zul_dy[n] * b - y : 0;
                int bit = j * ZUL_SX + i;

                if (dx * dx + dy * dy <= s * s)
                    nachbar[n][bit >> 6] |= (uint64_t)1 << (bit & 63);
            }
    memset(menge, 0, sizeof *menge * ZUL_WORTE);
    k->deck[0] = 0;
    for (m = 1; m < anzahl; m++) {
        const uint64_t *vor = menge + (m & (m - 1)) * ZUL_WORTE;
        uint64_t *hier = menge + m * ZUL_WORTE;
        int zahl = 0;

        n = __builtin_ctz((unsigned)m);
        for (i = 0; i < ZUL_WORTE; i++) {
            hier[i] = vor[i] | nachbar[n][i];
            zahl += __builtin_popcountll(hier[i]);
        }
        k->deck[m] = (float)zahl / (ZUL_SX * ZUL_SY);
    }
    free(menge);
    k->frei = 1;
    for (n = 0; n < k->zn; n++)
        k->frei += k->deck[(size_t)1 << n];

    memset(k->tinte, 1, 5 * breit);
    for (i = 0; i < 5; i++) {
        k->tz[i] = k->tinte + i * breit + 1;
        k->mz[i] = k->maske + i * breit + 1;
        if (i >= 2 && i - 2 < k->ncy)
            memset(k->tz[i], 0, (size_t)k->ncx);
    }

    a = 25400.0 / k->xdpi;
    b = 25400.0 / k->ydpi;
    s = (a + 2 * ZUL_BEZUG) * (b + 2 * ZUL_BEZUG) / (a * b);
    for (i = 0; i < 256; i++)
        k->lut[i] = (float)(1.0 - pow(1.0 - k->kurve_korn[i] / 65535.0, s));
    return 0;
}

static int zeichnung_vorbereiten(riso_kern_t *k);

static int korn_vorbereiten(riso_kern_t *k)
{
    int W = (int)k->px_breite, H = (int)k->px_hoehe;
    double px, py, kpix, kkorn, ex;
    int i, pixel;

    int x2 = ist_6x6(k->xdpi, k->ydpi) ? 2 : 1;

    if (k->o.diffusion) {
        k->verf = k->o.diffusion;
        pixel = k->o.grain < 15;
    } else {
        k->verf = k->o.grain < 10 ? RISO_DIFF_FLOYD : RISO_DIFF_STUCKI;
        pixel = k->o.grain < 10;
    }
    k->gx = (pixel ? 1 : (k->o.grain + 5) / 10) * x2;
    k->gy = pixel ? 1 : (int)floor(k->gx * (double)k->ydpi / k->xdpi + 0.5);
    if (k->gy < 1)
        k->gy = 1;
    k->ncx = (W + k->gx - 1) / k->gx;
    k->ncy = (H + k->gy - 1) / k->gy;
    k->amp = k->o.noise / 100.0f;
    k->zr = k->verf == RISO_DIFF_RIEMERSMA ? RIEM_B : k->verf == RISO_DIFF_ADAPTIV ? 2 : 1;
    k->zf = 0;

    px = 25400.0 / k->xdpi;
    py = 25400.0 / k->ydpi;
    kpix  = (px + 2 * k->o.spread) * (py + 2 * k->o.spread) / (px * py);
    kkorn = (k->gx * px + 2 * k->o.spread) * (k->gy * py + 2 * k->o.spread)
            / (k->gx * px * k->gy * py);
    ex = kpix / kkorn;
    for (i = 0; i < 256; i++)
        k->lut[i] = (float)(1.0 - pow(1.0 - k->kurve_korn[i] / 65535.0, ex));

    k->sum  = calloc((size_t)k->zr * k->ncx, sizeof(float));
    k->cnt  = calloc((size_t)k->zr * k->ncx, sizeof(int));
    k->on   = calloc((size_t)k->zr * k->ncx, 1);
    k->band = malloc((size_t)W * k->gy * k->zr);
    k->ebuf = calloc(3 * (size_t)(k->ncx + 4), sizeof(float));
    if (k->verf == RISO_DIFF_ADAPTIV || k->verf == RISO_DIFF_ZULAUF)
        k->voll = calloc((size_t)k->zr * k->ncx, sizeof(float));
    if (k->verf == RISO_DIFF_ADAPTIV)
        k->vvor = calloc((size_t)k->ncx, sizeof(float));
    if (!k->sum || !k->cnt || !k->on || !k->band || !k->ebuf ||
        (k->verf == RISO_DIFF_ADAPTIV && (!k->voll || !k->vvor)) ||
        (k->verf == RISO_DIFF_ZULAUF && (!k->voll || zulauf_vorbereiten(k))) ||
        (k->o.zeichnung && zeichnung_vorbereiten(k))) {
        meld(k, 2, "kein Speicher");
        return -1;
    }
    k->e0 = k->ebuf + 2;
    k->e1 = k->e0 + k->ncx + 4;
    k->e2 = k->e1 + k->ncx + 4;
    k->cy = 0;
    k->band_rows = 0;
    k->rnd_state = 0x9E3779B9u ^ (unsigned)k->page;

    if (k->verf == RISO_DIFF_RIEMERSMA) {
        for (i = 0; i < RIEM_B * RIEM_B; i++) {
            int hx, hy;

            hilbert_punkt(RIEM_B, i, &hx, &hy);
            k->hilbert[i][0] = (unsigned char)hx;
            k->hilbert[i][1] = (unsigned char)hy;
        }
        memset(k->rhist, 0, sizeof k->rhist);
    }
    k->blau = k->gx * (double)k->ydpi > 1.5 * k->gy * (double)k->xdpi
              ? blau_breit : blau_quadratisch;

    meld(k, 0, "Korn %dx%d px, %s, Tonwertexponent %.3f, Rauschen %d %%",
         k->gx, k->gy, riso_diffusion_name(k->verf), k->verf == RISO_DIFF_ZULAUF ? 1.0 : ex,
         k->verf == RISO_DIFF_BLAURAUSCHEN ? 0 : k->o.noise);
    if (k->verf == RISO_DIFF_ZULAUF)
        meld(k, 0, "  Zulauf %d um, gerechnet mit %d, %d Nachbarn", k->o.spread, k->zul_um, k->zn);
    if (k->o.zeichnung)
        meld(k, 0, "  Zeichnung %d %%", k->o.zeichnung);
    return 0;
}

int riso_kern_seite(riso_kern_t *k, const struct riso_seitenmass *m)
{
    if (k->fehler)
        return -1;
    seite_frei(k);

    k->px_breite   = m->px_breite;
    k->px_hoehe    = m->px_hoehe;
    k->raster_breite = m->px_breite;
    k->xdpi        = m->xdpi;
    k->ydpi        = m->ydpi;
    k->blatt_zeile = k->blatt_spalte = 0;
    if (m->xdpi != k->o.xdpi || m->ydpi != k->o.ydpi)
        meld(k, 1, "Seite in %ux%u dpi, Raster und Kurve sind fuer %ux%u gewaehlt",
             m->xdpi, m->ydpi, k->o.xdpi, k->o.ydpi);

    if (m->ganzes_blatt) {
        const struct riso_geometrie *g = geo_finden(m->format, 0, 0, m->xdpi, m->ydpi);
        unsigned links = (unsigned)(m->rand_links_pt  * (double)m->xdpi / 72.0);
        unsigned unten = (unsigned)(m->rand_unten_pt  * (double)m->ydpi / 72.0);
        unsigned oben  = (unsigned)(m->rand_oben_pt   * (double)m->ydpi / 72.0);
        unsigned breit = g ? g->rw : (2 * links < m->px_breite
                                      ? m->px_breite - 2 * links : m->px_breite);
        unsigned hoch  = g ? g->rh : (oben + unten < m->px_hoehe
                                      ? m->px_hoehe - oben - unten : m->px_hoehe);

        if (breit <= m->px_breite && hoch + unten <= m->px_hoehe) {
            k->px_breite    = breit;
            k->px_hoehe     = hoch;
            k->blatt_spalte = links;
            k->blatt_zeile  = m->px_hoehe - hoch - unten;
            meld(k, 0, "Blattraster %ux%u px, bedruckbar %ux%u ab (%u, %u)",
                 m->px_breite, m->px_hoehe, k->px_breite, k->px_hoehe,
                 k->blatt_spalte, k->blatt_zeile);
        } else {
            meld(k, 1, "Blattraster %ux%u px ist für %s zu knapp (gebraucht "
                 "%ux%u ab Zeile %u) — nehme es, wie es ist",
                 m->px_breite, m->px_hoehe, m->format ? m->format : "?",
                 breit, hoch, unten);
        }
    }
    seite_masse(k, m, &k->sp);

    if (!k->kopf_geschrieben) {
        byte(k, 0x1e);
        byte(k, 'R');
        cmd(k, "&64&e");
        raw(k, e_block, sizeof e_block);

        cmd(k, "&40;%d;%d&z", m->blatt_breite_mm, m->blatt_hoehe_mm);
        cmd(k, "&%u;%u&r", m->xdpi, m->ydpi);
        cmd(k, "&%d&C", k->o.copies);
        cmd(k, "&%d&J", (k->o.rotate != 14) + 1);
        cmd(k, "&%d&G", k->o.process == 3 ? 2 : k->o.process == 4 ? 7
                        : k->o.process == 2 ? 6 : 1);
        cmd(k, "&%d&S", k->o.speed - 19);
        if (k->o.zweifarbig)
            cmd(k, "&%d;%d&D", k->o.density - 25, k->o.density2 - 25);
        else if (k->o.trommel == 2)
            cmd(k, "&%d;%d&D", 0, k->o.density - 25);
        else
            cmd(k, "&%d;%d&D", k->o.density - 25, 0);
        cmd(k, "&51;0;0;0&Q");
        cmd(k, "&51;0;0;0&O");
        cmd(k, "&61;0;0;0&O");
        if (k->o.trommel || k->o.zweifarbig)
            cmd(k, "&71;0;0;0&O");
        record(k, "FILE", k->jobname, 4);
        record(k, "TIME", k->zeit, 4);
        record(k, "HOST", k->hostname, 4);
        cmd(k, "&%d;0;0;0&O", k->o.tray == 9 ? 2 : k->o.tray == 8 ? 9
                              : k->o.tray == 10 ? 3 : k->o.tray == 12 ? 1 : 0);
        cmd(k, "&11;0;0;0&O");
        cmd(k, "&%d;0;0;0&O", k->o.zweifarbig ? 33 : k->o.trommel == 1 ? 35
                              : k->o.trommel == 2 ? 36 : 31);
        cmd(k, "&95;0;0;0&O");
        cmd(k, "&98;0;0;0&O");
        cmd(k, "&42;0;0;0&O");
        cmd(k, "&%d;0;0;0&s", k->o.langcode);
        cmd(k, "&122;0;0;0&s");
        cmd(k, "&201;328;0;0&s");
        cmd(k, "&211;8;0;0&s");
        cmd(k, "&301;50;%d;20&s", m->xdpi == 300 && m->ydpi == 600 ? 15 : 30);
        k->kopf_geschrieben = 1;
    }
    k->page++;
    k->trommel = k->o.zweifarbig ? (k->page % 2 ? 1 : 2) : k->o.trommel;
    k->akt = k->trommel == 2 && k->o.zweifarbig ? &k->sc2 : &k->sc;

    k->bits   = calloc(k->sp.bpl_out, 1);
    k->packed = malloc(k->sp.bpl_out * 2 + 16);
    k->grau   = malloc(k->raster_breite ? k->raster_breite : 1);
    if (!k->bits || !k->packed || !k->grau) {
        meld(k, 2, "kein Speicher");
        k->fehler = 1;
        return -1;
    }
    k->thumb_j = 0;
    memset(k->thumb, 0xff, THUMB_W * THUMB_H);

    meld(k, 0, "Seite %d, %ux%u px, %s, Bild %d Spalten, %d Zeilen ab %d, "
         "Spalte %d, %zu byte/Zeile", k->page, m->px_breite, m->px_hoehe,
         k->akt == &k->sc2 ? k->stamm2 : k->stamm,
         k->sp.breite, k->sp.zeilen, k->sp.yoff, k->sp.xoff, k->sp.bpl_out);
    if (k->o.zweifarbig)
        meld(k, 0, "  Auszug fuer Trommel %d, Blatt %d", k->trommel, (k->page + 1) / 2);

    auszug_kopf(k);

    if (k->o.halftone == 4 && korn_vorbereiten(k)) {
        k->fehler = 1;
        return -1;
    }
    return k->fehler ? -1 : 0;
}

static void thumb_zeile(riso_kern_t *k, const unsigned char *grau)
{
    int i;

    for (i = 0; i < THUMB_W; i++)
        k->thumb[(size_t)k->thumb_j * THUMB_W + i] =
            grau[(long)i * k->px_breite / THUMB_W];
    k->thumb_j++;
}

struct gewicht { signed char dx, dy; float w; };

static const struct gewicht g_atkinson[] = {
    { 1, 0, 1 / 8.0f }, { 2, 0, 1 / 8.0f },
    { -1, 1, 1 / 8.0f }, { 0, 1, 1 / 8.0f }, { 1, 1, 1 / 8.0f },
    { 0, 2, 1 / 8.0f }, { 0, 0, 0 }
};
static const struct gewicht g_jjn[] = {
    { 1, 0, 7 / 48.0f }, { 2, 0, 5 / 48.0f },
    { -2, 1, 3 / 48.0f }, { -1, 1, 5 / 48.0f }, { 0, 1, 7 / 48.0f },
    { 1, 1, 5 / 48.0f }, { 2, 1, 3 / 48.0f },
    { -2, 2, 1 / 48.0f }, { -1, 2, 3 / 48.0f }, { 0, 2, 5 / 48.0f },
    { 1, 2, 3 / 48.0f }, { 2, 2, 1 / 48.0f }, { 0, 0, 0 }
};
static const struct gewicht g_sierra[] = {
    { 1, 0, 5 / 32.0f }, { 2, 0, 3 / 32.0f },
    { -2, 1, 2 / 32.0f }, { -1, 1, 4 / 32.0f }, { 0, 1, 5 / 32.0f },
    { 1, 1, 4 / 32.0f }, { 2, 1, 2 / 32.0f },
    { -1, 2, 2 / 32.0f }, { 0, 2, 3 / 32.0f }, { 1, 2, 2 / 32.0f }, { 0, 0, 0 }
};
static const struct gewicht g_sierra_lite[] = {
    { 1, 0, 2 / 4.0f }, { -1, 1, 1 / 4.0f }, { 0, 1, 1 / 4.0f }, { 0, 0, 0 }
};

static const float riem_w[RIEM_Q] = { 1, 1, 1, 2, 2, 3, 3, 4, 4, 5, 6, 8, 9, 11, 13, 16 };
#define RIEM_SUMME 89.0f

static void korn_diffundieren(riso_kern_t *k, int s, const float *zusatz)
{
    float *sum = k->sum + (size_t)s * k->ncx;
    int *cnt = k->cnt + (size_t)s * k->ncx;
    unsigned char *on = k->on + (size_t)s * k->ncx;
    const struct gewicht *gw = k->verf == RISO_DIFF_ATKINSON ? g_atkinson
                             : k->verf == RISO_DIFF_JJN ? g_jjn
                             : k->verf == RISO_DIFF_SIERRA ? g_sierra
                             : k->verf == RISO_DIFF_SIERRA_LITE ? g_sierra_lite : NULL;
    int dir = (k->cy & 1) ? -1 : 1;
    int i;
    float *tmp;

    for (i = 0; i < k->ncx; i++) {
        int c = dir > 0 ? i : k->ncx - 1 - i;
        float n = (float)cnt[c], v, e, t;

        if (!cnt[c]) {
            on[c] = 0;
            continue;
        }
        if (k->verf == RISO_DIFF_BLAURAUSCHEN) {
            unsigned r = k->blau[(k->cy % BLAU_N) * BLAU_N + c % BLAU_N];

            on[c] = sum[c] > n * ((float)r + 0.5f) * (1.0f / (BLAU_N * BLAU_N));
            continue;
        }
        v = sum[c] + k->e0[c];
        if (zusatz)
            v += zusatz[c];
        t = 0.5f * n;
        if (k->amp > 0)
            t += k->amp * n * (rnd01(k) - 0.5f);
        on[c] = v > t;
        e = v - (on[c] ? n : 0.0f);
        if (k->verf == RISO_DIFF_FLOYD || k->verf == RISO_DIFF_ADAPTIV) {
            float f = e * (1.0f / 16.0f);

            k->e0[c + dir] += 7 * f;
            k->e1[c - dir] += 3 * f;
            k->e1[c]       += 5 * f;
            k->e1[c + dir] += 1 * f;
        } else if (k->verf == RISO_DIFF_STUCKI) {
            e *= 1.0f / 42.0f;
            k->e0[c + dir]         += 8 * e;
            k->e0[c + 2 * dir]     += 4 * e;
            k->e1[c - 2 * dir]     += 2 * e;
            k->e1[c - dir]         += 4 * e;
            k->e1[c]               += 8 * e;
            k->e1[c + dir]         += 4 * e;
            k->e1[c + 2 * dir]     += 2 * e;
            k->e2[c - 2 * dir]     += 1 * e;
            k->e2[c - dir]         += 2 * e;
            k->e2[c]               += 4 * e;
            k->e2[c + dir]         += 2 * e;
            k->e2[c + 2 * dir]     += 1 * e;
        } else if (gw) {
            float *zeile[3];
            const struct gewicht *g;

            zeile[0] = k->e0; zeile[1] = k->e1; zeile[2] = k->e2;
            for (g = gw; g->w > 0; g++)
                zeile[g->dy][c + g->dx * dir] += g->w * e;
        }
    }

    tmp = k->e0 - 2;
    k->e0 = k->e1;
    k->e1 = k->e2;
    k->e2 = tmp + 2;
    memset(k->e2 - 2, 0, (size_t)(k->ncx + 4) * sizeof(float));
}

static void korn_ausgabe(riso_kern_t *k, int s)
{
    const unsigned char *on = k->on + (size_t)s * k->ncx;
    int rows = k->zrows[s], y0 = k->cy * k->gy;
    int i, x;

    for (i = 0; i < rows; i++) {
        const unsigned char *gr = k->band + ((size_t)s * k->gy + i) * k->px_breite;
        int y = y0 + i;

        if (y >= k->sp.zeilen)
            continue;
        memset(k->bits, 0, k->sp.bpl_out);
        for (x = 0; x < k->sp.breite; x++)
            if (gr[x] == 0 || (gr[x] != 255 && on[x / k->gx]))
                k->bits[x >> 3] |= (unsigned char)(0x80 >> (x & 7));
        zeile_schreiben(k, (unsigned)y, k->bits, k->sp.bpl_out, k->sp.yoff + y, k->sp.xoff);
    }
}

static void korn_umziehen(riso_kern_t *k, int s, int t)
{
    size_t n = (size_t)k->ncx;

    memcpy(k->sum + t * n, k->sum + s * n, n * sizeof(float));
    memcpy(k->cnt + t * n, k->cnt + s * n, n * sizeof(int));
    if (k->voll)
        memcpy(k->voll + t * n, k->voll + s * n, n * sizeof(float));
    memcpy(k->band + (size_t)t * k->gy * k->px_breite,
           k->band + (size_t)s * k->gy * k->px_breite,
           (size_t)k->zrows[s] * k->px_breite);
    k->zrows[t] = k->zrows[s];
}

static void adaptiv_mittel(const riso_kern_t *k, int s, float *m)
{
    const float *voll = k->voll + (size_t)s * k->ncx;
    int c;

    for (c = 0; c < k->ncx; c++) {
        int b = (int)k->px_breite - c * k->gx;

        if (b > k->gx)
            b = k->gx;
        m[c] = voll[c] / (float)(b * k->zrows[s]);
    }
}

static void korn_adaptiv_reihe(riso_kern_t *k, int unten)
{
    int n = k->ncx, c, dc, dr;
    float *m = malloc(3 * (size_t)n * sizeof(float));
    float *zusatz;
    const float *reihe[3];

    if (!m) {
        meld(k, 2, "kein Speicher");
        k->fehler = 1;
        return;
    }
    zusatz = m + 2 * (size_t)n;
    adaptiv_mittel(k, 0, m);
    if (unten)
        adaptiv_mittel(k, 1, m + n);
    reihe[0] = k->cy > 0 ? k->vvor : NULL;
    reihe[1] = m;
    reihe[2] = unten ? m + n : NULL;

    for (c = 0; c < n; c++) {
        float lo = 1, hi = 0, s = 0, z, nn = (float)k->cnt[c];
        int anz = 0;

        zusatz[c] = 0;
        if (!k->cnt[c])
            continue;
        for (dr = 0; dr < 3; dr++)
            for (dc = -1; dc <= 1; dc++) {
                float v;

                if (!reihe[dr] || c + dc < 0 || c + dc >= n)
                    continue;
                v = reihe[dr][c + dc];
                if (v < lo) lo = v;
                if (v > hi) hi = v;
                s += v;
                anz++;
            }
        z = nn * ADAPTIV_K * (hi - lo) * (m[c] - s / (float)anz);
        if (k->sum[c] + z > nn)
            z = nn - k->sum[c];
        if (k->sum[c] + z < 0)
            z = -k->sum[c];
        zusatz[c] = z;
    }

    korn_diffundieren(k, 0, zusatz);
    korn_ausgabe(k, 0);
    memcpy(k->vvor, m, (size_t)n * sizeof(float));
    k->cy++;
    free(m);
    if (unten)
        korn_umziehen(k, 1, 0);
    k->zf = unten ? 1 : 0;
}

static void korn_riemersma(riso_kern_t *k)
{
#pragma STDC FP_CONTRACT OFF
    int bx, d, r;

    memset(k->rhist, 0, sizeof k->rhist);
    for (bx = 0; bx < k->ncx; bx += RIEM_B)
        for (d = 0; d < RIEM_B * RIEM_B; d++) {
            int c = bx + k->hilbert[d][0], z = k->hilbert[d][1], i;
            size_t j;
            float p, e = 0, t;

            if (c >= k->ncx || z >= k->zf)
                continue;
            j = (size_t)z * k->ncx + c;
            if (!k->cnt[j]) {
                k->on[j] = 0;
                memset(k->rhist, 0, sizeof k->rhist);
                continue;
            }
            for (i = 0; i < RIEM_Q; i++)
                e += k->rhist[i] * riem_w[i];
            p = k->sum[j] / (float)k->cnt[j] + e * (1.0f / RIEM_SUMME);
            t = 0.5f;
            if (k->amp > 0)
                t += k->amp * (rnd01(k) - 0.5f);
            k->on[j] = p > t;
            memmove(k->rhist, k->rhist + 1, (RIEM_Q - 1) * sizeof(float));
            k->rhist[RIEM_Q - 1] = p - (k->on[j] ? 1.0f : 0.0f);
        }

    for (r = 0; r < k->zf; r++) {
        korn_ausgabe(k, r);
        k->cy++;
    }
    k->zf = 0;
}

static void zulauf_tinte(riso_kern_t *k, int c)
{
    int n;

    k->tz[2][c] = 1;
    for (n = 0; n < k->zn; n++)
        k->mz[2 + zul_dy[n]][c + zul_dx[n]] |= (uint16_t)(1u << zul_gegen[n]);
}

static void korn_zulauf(riso_kern_t *k)
{
#pragma STDC FP_CONTRACT OFF
    float amp = k->frei * k->amp, ganz = 1.0f / (float)(k->gx * k->gy);
    int dir = (k->cy & 1) ? -1 : 1;
    int flach = k->gx * (double)k->ydpi > 1.5 * k->gy * (double)k->xdpi;
    int i, n;
    float *tmp;
    unsigned char *t0;
    uint16_t *m0;

    for (i = 0; i < k->ncx; i++) {
        int c = dir > 0 ? i : k->ncx - 1 - i;
        float teil = (float)k->cnt[c] * ganz, ziel, t, neu, e;

        if (!k->cnt[c]) {
            k->on[c] = 0;
            if (k->voll[c] > 0)
                zulauf_tinte(k, c);
            continue;
        }
        ziel = k->sum[c] / (float)k->cnt[c];
        neu = 1.0f - k->deck[k->mz[2][c]];
        for (n = 0; n < k->zn; n++) {
            const int x = c + zul_dx[n], z = 2 + zul_dy[n];

            if (!k->tz[z][x]) {
                unsigned m = k->mz[z][x];

                neu += k->deck[m | 1u << zul_gegen[n]] - k->deck[m];
            }
        }
        t = ziel < ZUL_LICHT ? ZUL_TIEF + (0.5f - ZUL_TIEF) / ZUL_LICHT * ziel : 0.5f;
        t *= neu;
        if (amp > 0)
            t += amp * (rnd01(k) - 0.5f);
        k->on[c] = ziel + k->e0[c] > t;
        if (k->on[c] || k->voll[c] * ganz >= 0.5f)
            zulauf_tinte(k, c);
        e = ziel * teil + k->e0[c] - (k->on[c] ? neu * teil : 0.0f);
        if (e > k->frei) e = k->frei;
        if (e < -k->frei) e = -k->frei;
        if (flach) {
            e *= 1.0f / 32.0f;
            k->e0[c + dir] += 10 * e;
            k->e1[c - dir] += 5 * e;
            k->e1[c]       += 8 * e;
            k->e1[c + dir] += 3 * e;
            k->e2[c - dir] += 1 * e;
            k->e2[c]       += 4 * e;
            k->e2[c + dir] += 1 * e;
        } else {
            e *= 1.0f / 42.0f;
            k->e0[c + dir]     += 8 * e;
            k->e0[c + 2 * dir] += 4 * e;
            k->e1[c - 2 * dir] += 2 * e;
            k->e1[c - dir]     += 4 * e;
            k->e1[c]           += 8 * e;
            k->e1[c + dir]     += 4 * e;
            k->e1[c + 2 * dir] += 2 * e;
            k->e2[c - 2 * dir] += 1 * e;
            k->e2[c - dir]     += 2 * e;
            k->e2[c]           += 4 * e;
            k->e2[c + dir]     += 2 * e;
            k->e2[c + 2 * dir] += 1 * e;
        }
    }

    tmp = k->e0 - 2;
    k->e0 = k->e1;
    k->e1 = k->e2;
    k->e2 = tmp + 2;
    memset(k->e2 - 2, 0, (size_t)(k->ncx + 4) * sizeof(float));

    t0 = k->tz[0];
    m0 = k->mz[0];
    for (i = 0; i < 4; i++) {
        k->tz[i] = k->tz[i + 1];
        k->mz[i] = k->mz[i + 1];
    }
    k->tz[4] = t0;
    k->mz[4] = m0;
    memset(t0, k->cy + 3 >= k->ncy, (size_t)k->ncx);
    memset(m0 - 1, 0, ((size_t)k->ncx + 2) * sizeof(uint16_t));
}

static void korn_zellreihe(riso_kern_t *k)
{
    k->zrows[k->zf++] = k->band_rows;
    k->band_rows = 0;
    if (k->verf == RISO_DIFF_RIEMERSMA) {
        if (k->zf == k->zr)
            korn_riemersma(k);
    } else if (k->verf == RISO_DIFF_ADAPTIV) {
        if (k->zf == 2)
            korn_adaptiv_reihe(k, 1);
    } else {
        if (k->verf == RISO_DIFF_ZULAUF)
            korn_zulauf(k);
        else
            korn_diffundieren(k, 0, NULL);
        korn_ausgabe(k, 0);
        k->cy++;
        k->zf = 0;
    }
}

static void korn_rest(riso_kern_t *k)
{
    if (k->band_rows)
        korn_zellreihe(k);
    if (k->verf == RISO_DIFF_RIEMERSMA && k->zf)
        korn_riemersma(k);
    if (k->verf == RISO_DIFF_ADAPTIV && k->zf)
        korn_adaptiv_reihe(k, 0);
}

static void korn_zeile(riso_kern_t *k, const unsigned char *grau)
{
    size_t z0 = (size_t)k->zf * k->ncx;
    unsigned char *gr = k->band + ((size_t)k->zf * k->gy + k->band_rows) * k->px_breite;
    float *sum = k->sum + z0, *voll = k->voll ? k->voll + z0 : NULL;
    int *cnt = k->cnt + z0;
    unsigned x;

    if (k->band_rows == 0) {
        memset(sum, 0, (size_t)k->ncx * sizeof(float));
        memset(cnt, 0, (size_t)k->ncx * sizeof(int));
        if (voll)
            memset(voll, 0, (size_t)k->ncx * sizeof(float));
    }
    memcpy(gr, grau, k->px_breite);
    for (x = 0; x < k->px_breite; x++)
        if (gr[x] != 0 && gr[x] != 255) {
            sum[x / k->gx] += k->lut[gr[x]];
            cnt[x / k->gx]++;
        }
    if (voll && k->verf == RISO_DIFF_ZULAUF)
        for (x = 0; x < k->px_breite; x++)
            voll[x / k->gx] += gr[x] == 0;
    else if (voll)
        for (x = 0; x < k->px_breite; x++)
            voll[x / k->gx] += gr[x] == 0 ? 1.0f : gr[x] == 255 ? 0.0f : k->lut[gr[x]];
    k->band_rows++;
    if (k->band_rows == k->gy)
        korn_zellreihe(k);
}

#define ZEICH_RY1 10
#define ZEICH_RY2 28
#define ZEICH_MAX 2.0f
#define ZEICH_ZIEL 45.0f
#define ZEICH_KORN 6.5f
#define ZEICH_SCHARF 1.0f
#define ZEICH_GRENZE 90.0f

static void zeichnung_frei(riso_kern_t *k)
{
    int i;

    for (i = 0; i < 4; i++) {
        free(k->zt[i].h);
        k->zt[i].h = NULL;
    }
    free(k->zeich_tmp);    k->zeich_tmp = NULL;
    free(k->zeich_grau);   k->zeich_grau = NULL;
    free(k->zeich_aus);    k->zeich_aus = NULL;
    free(k->zeich_mittel); k->zeich_mittel = NULL;
}

static int zeichnung_vorbereiten(riso_kern_t *k)
{
    size_t n = k->px_breite;
    int i;

    k->zeich_ein = 0;
    k->zeich_rx1 = k->xdpi * 2 == k->ydpi ? ZEICH_RY1 / 2 : ZEICH_RY1;
    k->zeich_rx2 = k->xdpi * 2 == k->ydpi ? ZEICH_RY2 / 2 : ZEICH_RY2;
    for (i = 0; i < 4; i++) {
        struct zelt *z = &k->zt[i];

        z->w = 2 * (i < 2 ? ZEICH_RY1 : ZEICH_RY2) + 1;
        z->pos = 0;
        z->h = malloc((2 * (size_t)z->w + 2) * n * sizeof(uint32_t));
        if (!z->h)
            return -1;
        z->r = z->h + (size_t)z->w * n;
        z->s1 = z->r + (size_t)z->w * n;
        z->s2 = z->s1 + n;
    }
    k->zeich_tmp = malloc(6 * n * sizeof(uint32_t));
    k->zeich_grau = malloc(ZEICH_RING * n);
    k->zeich_aus = malloc(n ? n : 1);
    k->zeich_mittel = malloc(ZEICH_RING * n * sizeof(uint16_t));
    return k->zeich_tmp && k->zeich_grau && k->zeich_aus && k->zeich_mittel ? 0 : -1;
}

static void kasten(const uint64_t *ein, uint64_t *aus, int n, int r)
{
    uint64_t s = ein[0] * (uint64_t)(r + 1);
    int x;

    for (x = 1; x <= r; x++)
        s += ein[x < n ? x : n - 1];
    for (x = 0; x < n && x <= r; x++) {
        aus[x] = s;
        s += ein[x + r + 1 < n ? x + r + 1 : n - 1] - ein[0];
    }
    for (; x < n - r - 1; x++) {
        aus[x] = s;
        s += ein[x + r + 1] - ein[x - r];
    }
    for (; x < n; x++) {
        aus[x] = s;
        s += ein[n - 1] - ein[x - r];
    }
}

static void zelt_waagrecht(uint64_t *z, uint64_t *hilf, int n, int r, uint32_t *a, uint32_t *b)
{
    int x;

    kasten(z, hilf, n, r);
    kasten(hilf, z, n, r);
    for (x = 0; x < n; x++) {
        a[x] = (uint32_t)(z[x] >> 32);
        b[x] = (uint32_t)z[x];
    }
}

static void zelt_schieben(struct zelt *z, int n, const uint32_t *zeile, int erste)
{
    uint32_t *h, *r, *s1 = z->s1, *s2 = z->s2;
    uint32_t w = (uint32_t)z->w;
    int x, i;

    if (erste) {
        for (i = 0; i < z->w; i++) {
            h = z->h + (size_t)i * n;
            r = z->r + (size_t)i * n;
            for (x = 0; x < n; x++) {
                h[x] = zeile[x];
                r[x] = zeile[x] * w;
            }
        }
        for (x = 0; x < n; x++) {
            s1[x] = zeile[x] * w;
            s2[x] = zeile[x] * w * w;
        }
        z->pos = 0;
    }
    h = z->h + (size_t)z->pos * n;
    r = z->r + (size_t)z->pos * n;
    for (x = 0; x < n; x++) {
        uint32_t neu = zeile[x], s = s1[x] + neu - h[x];

        h[x] = neu;
        s1[x] = s;
        s2[x] += s - r[x];
        r[x] = s;
    }
    if (++z->pos == z->w)
        z->pos = 0;
}

static void zeichnung_aus(riso_kern_t *k, int y, int letzte)
{
#pragma STDC FP_CONTRACT OFF
    static const uint32_t g7[7] = { 1, 3, 6, 7, 6, 3, 1 };
    const int n = (int)k->px_breite;
    const unsigned char *g = k->zeich_grau + (size_t)(y % ZEICH_RING) * n;
    const uint16_t *mi = k->zeich_mittel + (size_t)(y % ZEICH_RING) * n;
    const uint32_t *q = k->zt[2].s2, *qw = k->zt[3].s2;
    uint32_t *sg = k->zeich_tmp, *sw = sg + n, *a = sw + n, *b = a + n;
    unsigned char *aus = k->zeich_aus;
    const int wx = 2 * k->zeich_rx2 + 1;
    const float qn = (float)(wx * wx) / 16.0f, st = k->o.zeichnung / 100.0f;
    const float korn4 = ZEICH_KORN * ZEICH_KORN * ZEICH_KORN * ZEICH_KORN;
    int x, i;

    memset(sg, 0, 2 * (size_t)n * sizeof(uint32_t));
    for (i = -3; i <= 3; i++) {
        int z = y + i < 0 ? 0 : y + i > letzte ? letzte : y + i;
        const unsigned char *gz = k->zeich_grau + (size_t)(z % ZEICH_RING) * n;
        uint32_t w = g7[i + 3];

        for (x = 0; x < n; x++) {
            uint32_t v = gz[x], zwischen = (v != 0) & (v != 255);

            sg[x] += w * zwischen * v;
            sw[x] += w * zwischen;
        }
    }
    if (k->xdpi == k->ydpi) {
        for (x = 0; x < n; x++) {
            int innen = x >= 3 && x + 3 < n;

            a[x] = b[x] = 0;
            for (i = -3; i <= 3; i++) {
                int z = innen ? x + i : x + i < 0 ? 0 : x + i >= n ? n - 1 : x + i;

                a[x] += g7[i + 3] * sg[z];
                b[x] += g7[i + 3] * sw[z];
            }
        }
    } else {
        for (x = 1; x < n - 1; x++) {
            a[x] = sg[x - 1] + 2 * sg[x] + sg[x + 1];
            b[x] = sw[x - 1] + 2 * sw[x] + sw[x + 1];
        }
        for (x = 0; x < n; x += n > 1 ? n - 1 : 1) {
            int l = x ? x - 1 : 0, r = x + 1 < n ? x + 1 : x;

            a[x] = sg[l] + 2 * sg[x] + sg[r];
            b[x] = sw[l] + 2 * sw[x] + sw[r];
        }
    }

    for (x = 0; x < n; x++) {
        float v = (float)(int)g[x];
        float d = v - (float)(int)mi[x] * (1.0f / 16.0f);
        float f = v - (float)a[x] / (float)(b[x] | (b[x] == 0));
        float var = (float)q[x] / (float)(qw[x] | (qw[x] == 0)) * qn;
        float kern = var * var / (var * var + korn4), plus, platz;

        plus = ZEICH_ZIEL / (sqrtf(var) + ZEICH_ZIEL / (1 + ZEICH_MAX)) - 1;
        plus = plus > 0 ? plus * st * kern : 0;
        plus = plus * d + st * ZEICH_SCHARF * kern * (1 + plus) * f;
        platz = plus < 0 ? v - 1 : 254 - v;
        platz = platz > ZEICH_GRENZE ? ZEICH_GRENZE : platz;
        platz = platz < 0.5f ? 0.5f : platz;
        plus /= platz;
        v += platz * plus / sqrtf(1 + plus * plus);
        v = v < 1 ? 1 : v;
        v = v > 254 ? 254 : v;
        aus[x] = (unsigned char)(int)(v + 0.5f);
    }
    for (x = 0; x < n; x++)
        aus[x] = (g[x] == 0 || g[x] == 255) ? g[x] : aus[x];
}

static void zeichnung_schritt(riso_kern_t *k, const unsigned char *grau, int hoehe)
{
    const int n = (int)k->px_breite, y = k->zeich_ein++;
    const int y1 = y - 2 * ZEICH_RY1, y2 = y1 - 2 * ZEICH_RY2;
    uint32_t *a = k->zeich_tmp, *b = a + n;
    uint64_t *z2 = (uint64_t *)(void *)(b + n), *hilf = z2 + n;
    int x;

    if (grau) {
        memcpy(k->zeich_grau + (size_t)(y % ZEICH_RING) * n, grau, (size_t)n);
    } else {
        grau = k->zeich_grau + (size_t)((hoehe - 1) % ZEICH_RING) * n;
    }
    for (x = 0; x < n; x++) {
        uint32_t v = grau[x], zwischen = (v != 0) & (v != 255);

        z2[x] = (uint64_t)(v * zwischen) << 32 | zwischen;
    }
    zelt_waagrecht(z2, hilf, n, k->zeich_rx1, a, b);
    zelt_schieben(&k->zt[0], n, a, y == 0);
    zelt_schieben(&k->zt[1], n, b, y == 0);

    if (y1 >= 0) {
        int z = hoehe && y1 >= hoehe ? hoehe - 1 : y1;
        const unsigned char *g = k->zeich_grau + (size_t)(z % ZEICH_RING) * n;
        uint16_t *mi = k->zeich_mittel + (size_t)(z % ZEICH_RING) * n;
        const uint32_t *sg = k->zt[0].s2, *sw = k->zt[1].s2;
        const uint32_t wx = 2 * (uint32_t)k->zeich_rx2 + 1, kehr = 0xffffffffu / (wx * wx);

        if (z == y1)
            for (x = 0; x < n; x++)
                mi[x] = (uint16_t)(int)((float)sg[x] / (float)(sw[x] | (sw[x] == 0)) * 16.0f + 0.5f);
        for (x = 0; x < n; x++) {
            uint32_t v = g[x], zwischen = (v != 0) & (v != 255);
            int e = (int)v * 16 - mi[x];

            z2[x] = (uint64_t)(zwischen * ((uint32_t)(e * e) >> 4)) << 32 | zwischen;
        }
        zelt_waagrecht(z2, hilf, n, k->zeich_rx2, a, b);
        for (x = 0; x < n; x++)
            a[x] = (uint32_t)((uint64_t)a[x] * kehr >> 32);
        zelt_schieben(&k->zt[2], n, a, y1 == 0);
        zelt_schieben(&k->zt[3], n, b, y1 == 0);
    }
    if (y2 >= 0) {
        zeichnung_aus(k, y2, hoehe ? hoehe - 1 : y);
        korn_zeile(k, k->zeich_aus);
    }
}

static void zeichnung_zeile(riso_kern_t *k, const unsigned char *grau)
{
    zeichnung_schritt(k, grau, 0);
}

static void zeichnung_rest(riso_kern_t *k)
{
    int hoehe = k->zeich_ein, i;

    for (i = 0; hoehe && i < 2 * ZEICH_RY1 + 2 * ZEICH_RY2; i++)
        zeichnung_schritt(k, NULL, hoehe);
}

int riso_kern_zeile(riso_kern_t *k, unsigned y, const unsigned char *rgb)
{
    unsigned x;

    if (k->fehler)
        return -1;
    for (x = 0; x < k->raster_breite; x++, rgb += 3)
        k->grau[x] = (unsigned char)((299 * rgb[0] + 587 * rgb[1] + 114 * rgb[2] + 500) / 1000);
    return riso_kern_zeile_grau(k, y, k->grau);
}

int riso_kern_zeile_grau(riso_kern_t *k, unsigned y, const unsigned char *grau)
{
    if (k->fehler)
        return -1;

    if (k->blatt_zeile || k->blatt_spalte) {
        if (y < k->blatt_zeile)
            return 0;
        y -= k->blatt_zeile;
        if (y >= k->px_hoehe)
            return 0;
        grau += k->blatt_spalte;
    }

    if (k->o.halftone == 4) {
        while (k->thumb_j < THUMB_H &&
               (unsigned)((long)k->thumb_j * k->px_hoehe / THUMB_H) == y)
            thumb_zeile(k, grau);
        if (k->o.zeichnung)
            zeichnung_zeile(k, grau);
        else
            korn_zeile(k, grau);
        return k->fehler ? -1 : 0;
    }

    if (y >= (unsigned)k->sp.zeilen)
        return 0;
    while (k->thumb_j < THUMB_H &&
           (unsigned)((long)k->thumb_j * k->px_hoehe / THUMB_H) == y)
        thumb_zeile(k, grau);

    {
        const struct screen *sc = k->akt;
        unsigned char *thr_row = sc->thr + (size_t)(((int)y + sc->dy) % sc->h) * sc->w;
        unsigned x;

        memset(k->bits, 0, k->sp.bpl_out);
        for (x = 0; x < (unsigned)k->sp.breite; x++)
            if (k->kurve[grau[x]] >= thr_row[((int)x + sc->dx) % sc->w])
                k->bits[x >> 3] |= (unsigned char)(0x80 >> (x & 7));
        zeile_schreiben(k, y, k->bits, k->sp.bpl_out, k->sp.yoff + (int)y, k->sp.xoff);
    }
    return k->fehler ? -1 : 0;
}

int riso_kern_seite_ende(riso_kern_t *k)
{
    if (k->fehler)
        return -1;
    if (k->o.halftone == 4) {
        if (k->o.zeichnung)
            zeichnung_rest(k);
        korn_rest(k);
    }
    thumbnail_write(k, k->thumb);
    byte(k, 0x0c);
    return k->fehler ? -1 : 0;
}

int riso_kern_leerer_auszug(riso_kern_t *k, const struct riso_seitenmass *m)
{
    if (!k->o.zweifarbig) {
        meld(k, 2, "leerer Auszug geht nur zweifarbig");
        k->fehler = 1;
        return -1;
    }
    if (riso_kern_seite(k, m))
        return -1;
    meld(k, 0, "Blatt %d: Trommel %d bleibt leer", (k->page + 1) / 2, k->trommel);
    memset(k->thumb, 0xff, THUMB_W * THUMB_H);
    thumbnail_write(k, k->thumb);
    byte(k, 0x0c);
    return k->fehler ? -1 : 0;
}

int riso_kern_ende(riso_kern_t *k)
{
    if (k->fehler)
        return -1;
    if (k->o.zweifarbig && k->kopf_geschrieben && k->page % 2) {
        k->page++;
        k->trommel = 2;
        meld(k, 0, "Blatt %d: Trommel 2 bleibt leer", k->page / 2);
        auszug_kopf(k);
        memset(k->thumb, 0xff, THUMB_W * THUMB_H);
        thumbnail_write(k, k->thumb);
        byte(k, 0x0c);
    }
    byte(k, 0x1e);
    byte(k, 'R');
    return k->fehler ? -1 : 0;
}

void riso_kern_frei(riso_kern_t *k)
{
    if (!k)
        return;
    seite_frei(k);
    free(k->sc.thr);
    free(k->sc2.thr);
    free(k->thumb);
    free(k);
}
