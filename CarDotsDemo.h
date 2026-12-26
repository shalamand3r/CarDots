#pragma once
#include "CarDotsModel.h"
#include <math.h>

static inline double CDDemoPush(double time, double start, double length, double strength) {
    double at = time - start;
    if (at <= 0 || at >= length) return 0;
    double ease = fmin(1, fmin(at, length - at) / 0.6);
    return strength * ease * ease * (3 - 2 * ease);
}

static inline CDSample CDDemoSample(double seconds) {
    double time = fmod(seconds, 17);
    double forwards = CDDemoPush(time, 0.5, 3.5, 0.13) + CDDemoPush(time, 12.5, 3, -0.15);
    double right = CDDemoPush(time, 5, 3, -0.14) + CDDemoPush(time, 8.7, 3, 0.14);
    double road = 0.006 * sin(seconds * 101) + 0.004 * sin(seconds * 67);
    const double tilt = 1.1;
    CDSample s = { 0 };
    s.ax = right + road;
    s.ay = (forwards - road) * cos(tilt) + road * sin(tilt);
    s.az = road * cos(tilt) - (forwards - road) * sin(tilt);
    s.gy = -sin(tilt);
    s.gz = -cos(tilt);
    double turn = -right * 1.2;
    s.ry = turn * sin(tilt);
    s.rz = turn * cos(tilt);
    s.pitch = tilt;
    return s;
}
