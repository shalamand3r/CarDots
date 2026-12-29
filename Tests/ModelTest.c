#include "../CarDotsDemo.h"
#include <stdio.h>

static int failures;
static void check(bool ok, const char *what) {
    printf("%s  %s\n", ok ? "ok  " : "FAIL", what);
    failures += !ok;
}

int main(void) {
    static CDModel model;
    CDModelInit(&model, 0);
    CDMotion speeding = { 0 }, left = { 0 }, right = { 0 }, braking = { 0 };
    for (int i = 0; i < 17 * 60; i++) {
        double t = i / 60.0;
        CDMotion m = CDModelStep(&model, CDDemoSample(t), 1, 1 / 60.0, t);
        if (i == 150) speeding = m;
        if (i == 390) left = m;
        if (i == 610) right = m;
        if (i == 840) braking = m;
    }
    check(speeding.vy > 0.05 && fabs(speeding.vx) < 0.02, "speeding up moves the dots up the screen");
    check(braking.vy < -0.05 && fabs(braking.vx) < 0.02, "braking moves them down");
    check(left.vx < -0.05, "a left turn moves them one way");
    check(right.vx > 0.05, "a right turn moves them the other way");

    CDModelInit(&model, 0);
    CDMotion still = { 0 };
    CDSample table = { 0 };
    table.gz = -1;
    for (int i = 0; i < 300; i++) still = CDModelStep(&model, table, 1, 1 / 60.0, i / 60.0);
    check(!still.vx && !still.vy, "nothing moves on a table");

    CDDot dots[CDMaxDots];
    CDScreen phone = { 393, 852, false, false }, side = { 852, 393, true, false };
    check(CDLayout(phone, dots) <= CDMaxDots && CDLayout(side, dots) <= CDMaxDots, "the dots fit");
    return failures != 0;
}
