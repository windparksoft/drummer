#ifndef RISO_MEDIEN_H
#define RISO_MEDIEN_H

struct riso_medium {
    const char *ppd, *pwg;
    int breite, laenge;
    int mm_breite, mm_laenge;
    double rand_links_pt, rand_oben_pt, rand_unten_pt;
};

static const struct riso_medium riso_medien[] = {
    { "RA3", "custom_riso-a3_297x420mm", 29700, 42000, 297, 420, 8.50, 14.17, 5.67 },
    { "RA4", "custom_riso-a4_210x297mm", 21000, 29700, 210, 297, 8.50, 14.17, 5.67 },
    { "RA4_landscape", "custom_riso-a4-r_297x210mm", 29700, 21000, 297, 210, 8.50, 14.18, 5.67 },
    { "RA5", "custom_riso-a5_148x210mm", 14800, 21000, 148, 210, 8.50, 14.18, 5.67 },
    { "RA5_landscape", "custom_riso-a5-r_210x148mm", 21000, 14800, 210, 148, 8.50, 14.18, 5.67 },
    { "RPostcard", "custom_riso-postcard_100x148mm", 10000, 14800, 100, 148, 8.50, 14.18, 5.67 },
    { "RA6", "custom_riso-a6_105x148mm", 10500, 14800, 105, 148, 8.50, 14.18, 5.67 },
    { "RB4", "custom_riso-b4_257x364mm", 25700, 36400, 257, 364, 8.50, 14.17, 5.67 },
    { "RB5", "custom_riso-b5_182x257mm", 18200, 25700, 182, 257, 8.50, 14.17, 5.67 },
    { "RB5_landscape", "custom_riso-b5-r_257x182mm", 25700, 18200, 257, 182, 8.50, 14.18, 5.67 },
    { "RB6", "custom_riso-b6_128x182mm", 12800, 18200, 128, 182, 8.50, 14.18, 5.67 },
    { "RB6_landscape", "custom_riso-b6-r_182x128mm", 18200, 12800, 182, 128, 8.50, 14.17, 5.67 },
    { "RFoolscap", "custom_riso-foolscap_216x340mm", 21600, 34000, 216, 340, 8.50, 14.17, 5.67 },
    { "RTabloid", "custom_riso-tabloid_280x432mm", 28000, 43200, 280, 432, 8.50, 14.18, 5.67 },
    { "RLegal", "custom_riso-legal_216x356mm", 21600, 35600, 216, 356, 8.50, 14.17, 5.67 },
    { "RLetter", "custom_riso-letter_216x280mm", 21600, 28000, 216, 280, 8.50, 14.17, 5.67 },
    { "RLetter_landscape", "custom_riso-letter-r_280x216mm", 28000, 21600, 280, 216, 8.50, 14.17, 5.67 },
    { "RStatement", "custom_riso-statement_140x216mm", 14000, 21600, 140, 216, 8.50, 14.17, 5.67 },
    { "RStatement_landscape", "custom_riso-statement-r_216x140mm", 21600, 14000, 216, 140, 8.50, 14.17, 5.67 },
    { "REnvC4", "custom_riso-envc4_229x324mm", 22900, 32400, 229, 324, 8.50, 14.18, 5.67 },
    { "REnvC5", "custom_riso-envc5_162x229mm", 16200, 22900, 162, 229, 8.50, 14.17, 5.67 },
    { "REnvC5_landscape", "custom_riso-envc5-r_229x162mm", 22900, 16200, 229, 162, 8.50, 14.17, 5.67 },
    { "REnvC6", "custom_riso-envc6_114x162mm", 11400, 16200, 114, 162, 8.50, 14.17, 5.67 },
    { "REnvDL_landscape", "custom_riso-envdl-r_110x220mm", 11000, 22000, 110, 220, 8.50, 14.17, 5.67 },
    { "RExecutive", "custom_riso-executive_190x254mm", 19000, 25400, 190, 254, 8.50, 14.17, 5.67 },
    { "RExecutive_landscape", "custom_riso-executive-r_254x190mm", 25400, 19000, 254, 190, 8.50, 14.17, 5.67 },
    { "REnv9x12", "custom_riso-env9x12_229x305mm", 22900, 30500, 229, 305, 8.50, 14.18, 5.67 },
    { "REnv10x13", "custom_riso-env10x13_254x331mm", 25400, 33100, 254, 331, 8.50, 14.18, 5.67 },
    { "REnv10", "custom_riso-env10_105x242mm", 10500, 24200, 105, 242, 8.50, 14.17, 5.67 },
    { "REightK", "custom_riso-eightk_271x390mm", 27100, 39000, 271, 390, 8.50, 14.17, 5.67 },
    { "RSixteenK", "custom_riso-sixteenk_195x271mm", 19500, 27100, 195, 271, 8.50, 14.17, 5.67 },
    { "RSixTeenK_landscape", "custom_riso-sixteenk-r_271x195mm", 27100, 19500, 271, 195, 8.50, 14.18, 5.67 },
};

#define RISO_MEDIEN_ANZAHL ((int)(sizeof riso_medien / sizeof riso_medien[0]))

#define RISO_MEDIUM_VORGABE "RLetter"

#endif
