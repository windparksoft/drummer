#include <math.h>
#include <stdio.h>
#include <string.h>

#include "riso_tabellen.h"
#include "riso_kern.h"
#include "riso_geometrie.h"
#include "riso_geometrie_6x6.h"
#include "riso_medien.h"

static const struct riso_geometrie *in_tabelle(const struct riso_geometrie *tab,
                                               const char *ppd)
{
    int i;

    for (i = 0; tab[i].pagesize; i++)
        if (!strcmp(tab[i].pagesize, ppd))
            return &tab[i];
    return NULL;
}

static const struct riso_geometrie *geometrie(const char *ppd)
{
    return in_tabelle(riso_geometrien, ppd);
}

int riso_formate_anzahl(void)
{
    int i, n = 0;

    for (i = 0; i < RISO_MEDIEN_ANZAHL; i++)
        if (geometrie(riso_medien[i].ppd))
            n++;
    return n;
}

int riso_format_bei(int nr, struct riso_format *f)
{
    int i, n = 0;

    for (i = 0; i < RISO_MEDIEN_ANZAHL; i++) {
        const struct riso_medium *m = &riso_medien[i];
        const struct riso_geometrie *g = geometrie(m->ppd);

        if (!g)
            continue;
        if (n++ != nr)
            continue;
        memset(f, 0, sizeof *f);
        f->ppd = m->ppd;
        f->breite = m->breite;
        f->laenge = m->laenge;
        f->mm_breite = m->mm_breite;
        f->mm_laenge = m->mm_laenge;
        f->rand_links_pt = m->rand_links_pt;
        f->rand_oben_pt = m->rand_oben_pt;
        f->rand_unten_pt = m->rand_unten_pt;
        f->rw = g->rw;
        f->rh = g->rh;
        f->breite_px = g->breite;
        f->zeilen = g->zeilen;
        if ((g = in_tabelle(riso_geometrien_6x6, m->ppd))) {
            f->rw_6x6 = g->rw;
            f->rh_6x6 = g->rh;
            f->breite_px_6x6 = g->breite;
            f->zeilen_6x6 = g->zeilen;
        }
        return 0;
    }
    return -1;
}

int riso_format_frei(double breite_mm, double laenge_mm, struct riso_format *f)
{
    static _Thread_local char name[64];
    struct riso_frei e, s;

    memset(f, 0, sizeof *f);
    if (riso_frei_mm(breite_mm, laenge_mm, 300, 600, &e) ||
        riso_frei_mm(breite_mm, laenge_mm, 600, 600, &s))
        return -1;
    snprintf(name, sizeof name, "Custom.%gx%gmm", breite_mm, laenge_mm);
    f->ppd = name;
    f->breite = (int)floor(breite_mm * 100 + 0.5);
    f->laenge = (int)floor(laenge_mm * 100 + 0.5);
    f->mm_breite = e.mm_breite;
    f->mm_laenge = e.mm_hoehe;
    f->rand_links_pt = RISO_FREI_RAND_LINKS;
    f->rand_oben_pt = RISO_FREI_RAND_OBEN;
    f->rand_unten_pt = RISO_FREI_RAND_UNTEN;
    f->rw = e.rw;
    f->rh = e.rh;
    f->breite_px = e.breite;
    f->zeilen = e.zeilen;
    f->rw_6x6 = s.rw;
    f->rh_6x6 = s.rh;
    f->breite_px_6x6 = s.breite;
    f->zeilen_6x6 = s.zeilen;
    f->pt_breite = e.pt_breite;
    f->pt_laenge = e.pt_hoehe;
    return 0;
}
