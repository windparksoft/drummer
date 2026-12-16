#ifndef RISO_KERN_H
#define RISO_KERN_H

#include <stddef.h>

typedef int (*riso_senke)(void *ziel, const void *daten, size_t n);

typedef int (*riso_punkte)(void *ziel, unsigned zeile, const unsigned char *bits, size_t bpl);

struct riso_bildmass {
    int seite;
    int breite, zeilen;
    size_t bpl;
    int xoff, yoff;
    unsigned xdpi, ydpi;
    int trommel;
};

typedef void (*riso_log)(void *ziel, int stufe, const char *text);

struct riso_optionen {
    int original;
    int halftone;
    int screenfreq;
    int angle;
    int grain;
    int spread;
    int noise;
    int process;
    int tray;
    int rotate;
    int speed;
    int density;
    int copies;
    int langcode;

    const char *raster;

    unsigned xdpi, ydpi;

    int trommel;
    int farbcode;

    int zweifarbig;
    int farbcode2;
    int angle2;
    int density2;
    const char *raster2;

    int diffusion;

    int zeichnung;
};

enum {
    RISO_DIFF_WIE_BISHER     = 0,
    RISO_DIFF_FLOYD          = 1,
    RISO_DIFF_STUCKI         = 2,
    RISO_DIFF_ADAPTIV        = 3,
    RISO_DIFF_ATKINSON       = 4,
    RISO_DIFF_BLAURAUSCHEN   = 5,
    RISO_DIFF_JJN            = 6,
    RISO_DIFF_RIEMERSMA      = 7,
    RISO_DIFF_SIERRA_LITE    = 8,
    RISO_DIFF_SIERRA         = 9,
    RISO_DIFF_ZULAUF         = 10,
    RISO_DIFF_ANZAHL         = 11
};

const char *riso_diffusion_name(int diffusion);

int riso_farbcode_gueltig(int code);

struct riso_kopf {
    const char *jobname;
    const char *hostname;
    const char *zeit;
};

struct riso_seitenmass {
    unsigned px_breite, px_hoehe;
    unsigned xdpi, ydpi;
    const char *format;
    int blatt_breite_mm;
    int blatt_hoehe_mm;
    double rand_links_pt;
    double rand_oben_pt;
    double rand_unten_pt;
    int zeilen_vorgabe;
    int blatt_breite_pt, blatt_hoehe_pt;

    int ganzes_blatt;
};

#define RISO_FREI_MIN_MM      10
#define RISO_FREI_MAX_BREITE  340
#define RISO_FREI_MAX_HOEHE   440
#define RISO_FREI_RAND_LINKS  8.50
#define RISO_FREI_RAND_UNTEN  5.67
#define RISO_FREI_RAND_RECHTS 8.50
#define RISO_FREI_RAND_OBEN   14.17

struct riso_frei {
    int pt_breite, pt_hoehe;
    int mm_breite, mm_hoehe;
    unsigned rw, rh;
    unsigned breite, zeilen;
    unsigned yoff;
};

int riso_frei_mm(double breite_mm, double hoehe_mm, unsigned xdpi, unsigned ydpi,
                 struct riso_frei *f);
int riso_frei_pt(int pt_breite, int pt_hoehe, unsigned xdpi, unsigned ydpi,
                 struct riso_frei *f);

typedef struct riso_kern riso_kern_t;

void riso_optionen_vorgabe(struct riso_optionen *o);
void riso_optionen_pruefen(struct riso_optionen *o, riso_log log, void *logziel);

int riso_langcode(void);

riso_kern_t *riso_kern_neu(const struct riso_optionen *o, const struct riso_kopf *k,
                           const char *screens,
                           riso_senke senke, void *senkeziel,
                           riso_log log, void *logziel);

const char *riso_kern_raster(const riso_kern_t *k);
const char *riso_kern_raster2(const riso_kern_t *k);

int riso_kern_zeilen(const riso_kern_t *k);

void riso_kern_punkte(riso_kern_t *k, riso_punkte f, void *ziel);

void riso_kern_seitennummer(riso_kern_t *k, int nummer);

void riso_kern_bildmass(const riso_kern_t *k, struct riso_bildmass *b);

int riso_kern_seite(riso_kern_t *k, const struct riso_seitenmass *m);
int riso_kern_zeile(riso_kern_t *k, unsigned y, const unsigned char *rgb);
int riso_kern_zeile_grau(riso_kern_t *k, unsigned y, const unsigned char *grau);
int riso_kern_seite_ende(riso_kern_t *k);
int riso_kern_ende(riso_kern_t *k);
void riso_kern_frei(riso_kern_t *k);

int riso_kern_leerer_auszug(riso_kern_t *k, const struct riso_seitenmass *m);

#endif
