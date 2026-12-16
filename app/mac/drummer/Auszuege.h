#ifndef AUSZUEGE_H
#define AUSZUEGE_H

#include <stdint.h>

typedef struct auszug_dok auszug_dok;

auszug_dok *auszug_oeffnen(const char *pfad, char *fehler, int fehlergroesse);
void auszug_schliessen(auszug_dok *d);
int auszug_seitenzahl(auszug_dok *d);
const char *auszug_fehler(auszug_dok *d);
const char *auszug_mupdf_version(void);

typedef struct {
    char name[256];
    uint32_t ersatz;
    int benutzt;
} auszug_farbe;

int auszug_farben(auszug_dok *d, int seite, auszug_farbe *farben, int hoechstens, int *uebrige);

int auszug_rechnen(auszug_dok *d, int seite, int ueberdrucken,
                   const double *matrizen, int lagen,
                   int breite, int hoehe,
                   const char *const *namen, int anzahl, int uebrige, int ganz,
                   uint8_t *grau);

#endif
