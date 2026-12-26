#pragma once
#include "CarDotsModel.h"
#include <math.h>
#include <string.h>

typedef struct { double x, y, z, turn, lasted; } CDPush;

static inline bool CDPushStep(CDPush *p, CDSample s, double dt) {
    double g = s.gx * s.gx + s.gy * s.gy + s.gz * s.gz;
    if (!(g > 0.25) || !(dt > 0)) return false;
    double up = (s.ax * s.gx + s.ay * s.gy + s.az * s.gz) / g, a = dt / (dt + 1 / (2 * M_PI * 0.3));
    p->x += a * (s.ax - up * s.gx - p->x);
    p->y += a * (s.ay - up * s.gy - p->y);
    p->z += a * (s.az - up * s.gz - p->z);
    p->turn += a * (sqrt(s.rx * s.rx + s.ry * s.ry + s.rz * s.rz) - p->turn);
    bool pushed = sqrt(p->x * p->x + p->y * p->y + p->z * p->z) > 0.05 && p->turn < 0.6;
    p->lasted = pushed ? p->lasted + dt : 0;
    return p->lasted >= 2;
}
