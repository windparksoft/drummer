#ifndef RISO_GEOMETRIE_H
#define RISO_GEOMETRIE_H

struct riso_geometrie {
    const char *pagesize;
    unsigned short rw, rh;
    unsigned short breite;
    unsigned short zeilen;
    unsigned short yoff;
};

static const struct riso_geometrie riso_geometrien[] = {
    { "RA3", 3437, 9756, 3434, 9751, 118 },
    { "RA4", 2409, 6850, 2408, 6843, 118 },
    { "RA4_landscape", 3437, 4795, 3434, 4792, 118 },
    { "RA5", 1677, 4795, 1675, 4792, 118 },
    { "RA5_landscape", 2409, 3331, 2408, 3326, 118 },
    { "RPostcard", 1110, 3331, 1109, 3326, 118 },
    { "RA6", 1169, 3331, 1167, 3326, 118 },
    { "RB4", 2965, 8433, 2963, 8426, 118 },
    { "RB5", 2079, 5906, 2075, 5901, 118 },
    { "RB5_landscape", 2965, 4134, 2963, 4126, 118 },
    { "RB6", 1441, 4134, 1438, 4126, 118 },
    { "RB6_landscape", 2079, 2858, 2075, 2851, 118 },
    { "RFoolscap", 2480, 7866, 2480, 7860, 118 },
    { "RTabloid", 3236, 10039, 3233, 10035, 118 },
    { "RLegal", 2480, 8244, 2480, 8242, 118 },
    { "RLetter", 2480, 6449, 2480, 6442, 118 },
    { "RLetter_landscape", 3236, 4937, 3233, 4935, 118 },
    { "RStatement", 1583, 4937, 1580, 4935, 118 },
    { "RStatement_landscape", 2480, 3142, 2480, 3135, 118 },
    { "REnvC4", 2634, 7488, 2633, 7485, 118 },
    { "REnvC5", 1843, 5244, 1842, 5242, 118 },
    { "REnvC5_landscape", 2634, 3661, 2633, 3660, 118 },
    { "REnvC6", 1276, 3661, 1275, 3660, 118 },
    { "REnvDL_landscape", 1228, 5032, 1225, 5026, 118 },
    { "RExecutive", 2173, 5835, 2171, 5835, 118 },
    { "RExecutive_landscape", 2929, 4323, 2929, 4318, 118 },
    { "REnv9x12", 2634, 7039, 2633, 7035, 118 },
    { "REnv10x13", 2929, 7654, 2929, 7651, 118 },
    { "REnv10", 1169, 5551, 1167, 5542, 118 },
    { "REightK", 3130, 9047, 3129, 9043, 118 },
    { "RSixteenK", 2232, 6236, 2229, 6234, 118 },
    { "RSixTeenK_landscape", 3130, 4441, 3129, 4434, 118 },
    { 0, 0, 0, 0, 0, 0 }
};

#endif
