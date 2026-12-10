#ifndef RISO_TABELLEN_H
#define RISO_TABELLEN_H

struct riso_format {
    const char *ppd;
    int breite, laenge;
    int mm_breite, mm_laenge;
    double rand_links_pt, rand_oben_pt, rand_unten_pt;
    unsigned rw, rh;
    unsigned breite_px, zeilen;
    unsigned rw_6x6, rh_6x6, breite_px_6x6, zeilen_6x6;
    int pt_breite, pt_laenge;
};

int riso_formate_anzahl(void);
int riso_format_bei(int i, struct riso_format *f);

int riso_format_frei(double breite_mm, double laenge_mm, struct riso_format *f);

#endif
