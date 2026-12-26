#pragma once
#include <stdbool.h>

typedef struct {
    double ax, ay, az; // without gravity
    double gx, gy, gz;
    double rx, ry, rz;
    double pitch, roll, yaw;
} CDSample;

typedef struct {
    double vx, vy; // how fast they move
    double sx, sy; // and how strongly the car turns or changes speed which decides how far they reach in
    bool valid;
} CDMotion;

typedef struct { double value, cutoff; } CDFilter;

enum { CDAverageSize = 2048, CDStillSize = 24 };
typedef struct {
    double window, sum;
    double time[CDAverageSize], value[CDAverageSize];
    int first, count;
} CDAverage;

typedef struct { double on, off; bool flag; } CDHold;

typedef struct { double active, turning, straight, against, sign, release; bool flag; } CDDrift;

typedef struct {
    CDFilter ax, ay, gx, gy, yaw, pitch, roll; // in
    CDFilter vx, vy, sx, sy;                   // out
    CDHold holdX, holdY;
    double yawOn, yawSame, yawOff, lastYaw;
    bool yawFlag;
    double reachX, reachY;
    double still[CDStillSize][3];
    int stillCount, stillIndex;
    CDAverage driftX, driftY, driftYaw, gravityX, gravityY;
    CDDrift driftStateX, driftStateY;
    double driftTime;
} CDModel;

void CDModelInit(CDModel *model, double now);
void CDModelReset(CDModel *model); // when the dots come back keeps what it knows about drift

CDMotion CDModelStep(CDModel *model, CDSample sample, int orientation, double dt, double now);

typedef struct {
    double width, height; // of the screen the way it is held
    bool landscape, pad;
} CDScreen;

typedef struct {
    double x, y;
    double target, size; // diameter asked for and smoothed -1 at first
    double shown;        // 1 in the visible band 0 outside -1 at first
} CDDot;

enum { CDMaxDots = 60 };
static const double CDDotSize = 12, CDDotOpacity = 0.8;

int CDLayout(CDScreen screen, CDDot dots[CDMaxDots]);
void CDDotMove(CDDot *dot, CDScreen screen, CDMotion motion, double dt);
double CDDotTarget(CDDot *dot, CDScreen screen, CDMotion motion, double x);
void CDDotResize(CDDot *dot, double target, double dt);
