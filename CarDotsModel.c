#include "CarDotsModel.h"
#include <math.h>
#include <string.h>

static double clamp(double value, double low, double high) { return value < low ? low : value > high ? high : value; }
static double sane(double value, double limit) { return isfinite(value) && fabs(value) <= limit ? value : 0; }

static double shrink(double value, double amount) { return value > 0 ? fmax(value - amount, 0) : fmin(value + amount, 0); }
static double deadZone(double value, double size) { return fabs(value) > size ? shrink(value, size) : 0; }

static double smoothing(double cutoff, double dt) { return dt / (dt + 1 / (2 * M_PI * cutoff)); }

static double filter(CDFilter *filter, double value, double dt) {
    double alpha = smoothing(filter->cutoff, dt);
    return filter->value = value * alpha + filter->value * (1 - alpha);
}

#pragma mark - Averages

static double average(CDAverage *a, double value, double now) {
    if (a->count == CDAverageSize) {
        a->sum -= a->value[a->first];
        a->first = (a->first + 1) % CDAverageSize;
        a->count--;
    }
    int last = (a->first + a->count++) % CDAverageSize;
    a->time[last] = now;
    a->value[last] = value;
    a->sum += value;
    while (a->count && now - a->time[a->first] > a->window) {
        a->sum -= a->value[a->first];
        a->first = (a->first + 1) % CDAverageSize;
        a->count--;
    }
    return a->count ? a->sum / a->count : 0;
}

#pragma mark - Reading

static CDSample oriented(CDSample s, int orientation) {
    s.ax = sane(s.ax, 1.5); s.ay = sane(s.ay, 1.5); s.az = sane(s.az, 1.5);
    s.gx = sane(s.gx, 1.5); s.gy = sane(s.gy, 1.5); s.gz = sane(s.gz, 1.5);
    s.rx = sane(s.rx, 10); s.ry = sane(s.ry, 10); s.rz = sane(s.rz, 10);
    s.pitch = sane(s.pitch, 6.4); s.roll = sane(s.roll, 6.4); s.yaw = sane(s.yaw, 6.4);
    CDSample o = s;
    switch (orientation) {
        case 2: // upside down
            o.ax = -s.ax; o.ay = -s.ay; o.gx = -s.gx; o.gy = -s.gy; o.rx = -s.rx; o.ry = -s.ry;
            o.pitch = -s.pitch; o.roll = -s.roll;
            break;
        case 3: // landscape right
            o.ax = -s.ay; o.ay = s.ax; o.gx = -s.gy; o.gy = s.gx; o.rx = -s.ry; o.ry = s.rx;
            o.pitch = -s.roll; o.roll = s.pitch;
            break;
        case 4: // landscape left
            o.ax = s.ay; o.ay = -s.ax; o.gx = s.gy; o.gy = -s.gx; o.rx = s.ry; o.ry = -s.rx;
            o.pitch = s.roll; o.roll = -s.pitch;
            break;
    }
    return o;
}

static CDSample levelled(CDSample s) {
    double angle = sane(s.pitch, 10);
    if (s.gz > 0) angle = M_PI - angle; // held overhead
    double c = cos(angle), n = sin(angle);
    CDSample o = s;
    o.ay = s.ay * c - s.az * n; o.az = s.ay * n + s.az * c;
    o.ry = s.ry * c - s.rz * n; o.rz = s.ry * n + s.rz * c;
    return o;
}

static bool isStill(CDModel *m, CDSample s) {
    if (m->stillIndex >= CDStillSize) m->stillIndex = 0;
    double *slot = m->still[m->stillIndex++];
    slot[0] = s.ax + s.gx; slot[1] = s.ay + s.gy; slot[2] = s.az + s.gz;
    if (m->stillCount < CDStillSize) m->stillCount++;
    int n = m->stillCount;
    double variance = 0;
    for (int axis = 0; axis < 3; axis++) {
        double mean = 0, sum = 0;
        for (int i = 0; i < CDStillSize; i++) mean += m->still[i][axis];
        mean /= n;
        for (int i = 0; i < n; i++) sum += (m->still[i][axis] - mean) * (m->still[i][axis] - mean);
        variance += sum / (n == 1 ? 1 : n - 1);
    }
    return variance < 1e-5;
}

#pragma mark - Drift

static void updateDrift(CDDrift *d, double average, double yaw, double dt) {
    double size = fabs(average), turn = fabs(yaw), slower = 1;
    bool turning = size > 0.02 && turn >= 0.05;
    d->straight = size > 0.05 ? fmin(d->straight + dt, 100) : 0;
    d->turning = turning ? fmin(d->turning + dt, 100) : 0;
    if (size <= 0.05 && !turning) d->active = 0;
    else {
        bool inTurn = turning && d->straight < d->turning;
        d->active = inTurn ? d->turning : d->straight;
        if (inTurn) slower = 5;
        if (d->active > 3.5) {
            d->flag = true;
            d->sign = size < 0.001 ? 1 : average / size;
        }
    }

    if (d->flag && size > 0.005 && average * d->sign >= 0) {
        d->against = d->release = 0;
    } else {
        d->against = fmin(d->against + dt, 100);
        bool gone = d->sign > 0 ? average > -0.005 : average < 0.005;
        double step = size > 0.08 ? dt : gone ? 1.5 * dt : -1;
        d->release = d->flag && d->against > 0.05 && step >= 0 ? fmin(d->release + step / slower, 100) : 0;
    }
    if (d->release > 2.5 || d->against > 35) d->flag = false;
}

static double withoutDrift(const CDDrift *d, double value, double sign, double yaw, double tilt) {
    double amount = clamp(tilt * 0.5, 0.1, 0.2), size = fabs(value), turn = fabs(yaw);
    if (size > 0.1) amount *= clamp((0.2 - size) / 0.1, 0, 1);
    if (turn > 0.03) amount *= clamp((0.1 - turn) / 0.07, 0, 1);
    if (d->against > 25) amount *= clamp((35 - d->against) / 10, 0, 1);
    if (d->release > 2) amount *= clamp((35 - d->against) * 2, 0, 1);
    if (!d->flag || value * sign > 0) return value;
    return value < 0 ? fmin(value + amount, 0) : fmax(value - amount, 0);
}

static void mitigateDrift(CDModel *m, double *x, double *y, double gx, double gy, double yaw, double now) {
    double dt = clamp(now - m->driftTime, 1 / 120.0, 1);
    m->driftTime = now;
    double averageX = average(&m->driftX, deadZone(*x, 0.001), now);
    double averageY = average(&m->driftY, deadZone(*y, 0.001), now);
    double averageYaw = average(&m->driftYaw, deadZone(yaw, 0.01), now);
    double tiltX = fabs(gx - average(&m->gravityX, gx, now));
    double tiltY = fabs(gy - average(&m->gravityY, gy, now));
    updateDrift(&m->driftStateX, averageX, averageYaw, dt);
    updateDrift(&m->driftStateY, averageY, averageYaw, dt);
    *x = withoutDrift(&m->driftStateX, *x, m->driftStateX.sign, averageYaw, tiltX);
    *y = withoutDrift(&m->driftStateY, *y, m->driftStateY.sign, averageYaw, tiltY);
}

#pragma mark - Model

void CDModelInit(CDModel *m, double now) {
    memset(m, 0, sizeof *m);
    m->ax.cutoff = m->ay.cutoff = m->gx.cutoff = m->gy.cutoff = 4;
    m->yaw.cutoff = m->pitch.cutoff = m->roll.cutoff = 4;
    m->vx.cutoff = m->vy.cutoff = 1.5;
    m->sx.cutoff = m->sy.cutoff = 0.1;
    m->driftX.window = m->driftY.window = 1;
    m->driftYaw.window = 0.5;
    m->gravityX.window = m->gravityY.window = 15;
    m->driftStateX.sign = m->driftStateY.sign = 1;
    m->driftStateX.flag = m->driftStateY.flag = true; // careful until the first readings are in
    m->driftTime = now;
}

void CDModelReset(CDModel *m) {
    CDFilter *filters[] = { &m->ax, &m->ay, &m->gx, &m->gy, &m->yaw, &m->pitch, &m->roll, &m->vx, &m->vy, &m->sx, &m->sy };
    for (unsigned i = 0; i < sizeof filters / sizeof *filters; i++) filters[i]->value = 0;
    memset(m->still, 0, sizeof m->still);
    m->stillCount = 0;
}

static void hold(CDHold *h, double value, double dt) {
    bool strong = fabs(value) >= 0.05;
    h->on = strong ? h->on + dt : 0;
    h->off = strong ? 0 : h->off + dt;
    if (h->on >= 0.5) h->flag = true;
    if (h->off >= 0.1) h->flag = false;
}

static double withoutHandling(CDHold *h, double value, double rate, double dt) {
    hold(h, value, dt);
    return h->flag ? value : shrink(value, rate * rate * 20 / 9.81);
}

static double withoutSwinging(CDModel *m, double y, double yaw, double dt) {
    bool strong = fabs(y) >= 0.05, same = yaw * m->lastYaw > 0;
    m->yawOn = strong ? m->yawOn + dt : 0;
    m->yawSame = same ? m->yawSame + dt : 0;
    if (strong && m->yawOn >= 0.5 && m->yawSame < 0.4) m->yawFlag = true;
    if (strong && m->yawSame < 0.4) m->yawOff = 0;
    else if ((m->yawOff += dt) >= 0.05) m->yawFlag = false;
    m->lastYaw = yaw;
    if (m->yawFlag) return y;
    double amount = clamp((fabs(yaw) - 0.4) * 2, 0, 1) * 0.5;
    return shrink(y, yaw * yaw * (y > 0 ? 10 : 9) * amount / 9.81);
}

static double reach(double value, double slow, double *time, double dt) {
    double size = fabs(value);
    *time = size > 0.02 ? fmin(*time + dt, 10) : 0;
    if (*time < 0.3 || fabs(slow) < 0.001) return 0;
    return value / size * fmax(size, fabs(slow));
}

CDMotion CDModelStep(CDModel *m, CDSample sample, int orientation, double dt, double now) {
    CDSample s = levelled(oriented(sample, orientation));
    if (isStill(m, s)) s.ax = s.ay = s.az = 0;

    double step = fmax(dt, 0.008);
    double x = clamp(filter(&m->ax, s.ax, step), -0.3, 0.3);
    double y = clamp(filter(&m->ay, s.ay, step), -0.3, 0.3);
    double gx = filter(&m->gx, s.gx, step), gy = filter(&m->gy, s.gy, step);
    double yaw = filter(&m->yaw, s.rz, step);
    double pitch = filter(&m->pitch, s.rx, step), roll = filter(&m->roll, s.ry, step);

    x = withoutHandling(&m->holdX, x, roll, dt);
    y = withoutSwinging(m, y, yaw, dt);
    y = withoutHandling(&m->holdY, y, pitch, dt);
    x = deadZone(x, 0.025);
    y = deadZone(y, 0.025);

    if (fabs(x) > fabs(y) && fabs(x) > 0.001) y *= (y / x) * (y / x);
    else if (fabs(y) > 0.001 && fabs(x) < y) x *= (x / y) * (x / y); // only when speeding up like ios

    mitigateDrift(m, &x, &y, gx, gy, clamp(yaw, -0.5, 0.5), now);

    CDMotion o = { .valid = true };
    o.vx = sane(filter(&m->vx, x, step), 1);
    o.vy = sane(filter(&m->vy, y, step), 1);
    double slowX = filter(&m->sx, x, step), slowY = filter(&m->sy, y, step);
    o.sx = sane(reach(x, slowX, &m->reachX, dt), 1);
    o.sy = sane(reach(y, slowY, &m->reachY, dt), 1);
    return o;
}

#pragma mark - Dots

int CDLayout(CDScreen screen, CDDot dots[CDMaxDots]) {
    int columns = screen.landscape ? 7 : 5;
    int rows = screen.pad ? (screen.landscape ? 6 : 10) : (screen.landscape ? 4 : 8);
    double across = screen.width * 1.1 / columns, down = screen.height * 1.1 / rows, left = screen.width * -0.05;
    double y = screen.height / 2 - rows / 2.0 * down;
    int count = 0;
    for (int row = 0; row < rows; row++, y += down) {
        double start = left + (row % 2 ? across / 2 : across);
        for (int column = 1; column <= columns; column++) dots[count++] = (CDDot){ start + across * column, y, -1, -1, -1 };
    }
    return count;
}

static double wrapped(double value, double size) {
    double low = size * -0.05, high = size * 1.05, span = size * 1.1;
    return value >= high ? value - span : value <= low ? value + span : value;
}

void CDDotMove(CDDot *dot, CDScreen screen, CDMotion motion, double dt) {
    double speed = (screen.pad ? 16 : 13) * dt * 60;
    dot->x = wrapped(dot->x + speed * motion.vx, screen.width);
    dot->y = wrapped(dot->y - speed * motion.vy, screen.height);
}

double CDDotTarget(CDDot *dot, CDScreen screen, CDMotion motion, double x) {
    const double width = screen.width, edge = 6;
    double side = width * (screen.pad ? (screen.landscape ? 0.23 : 0.21) : (screen.landscape ? 0.145 : 0.09));
    double furthest = width * (screen.pad ? (screen.landscape ? 0.35 : 0.30) : (screen.landscape ? 0.25 : 0.20));
    double sx = motion.valid ? motion.sx : 0, sy = motion.valid ? motion.sy : 0;
    double shown = dot->shown;
    x = clamp(x, 0, width);

    double wider = 1;
    bool left = sx > 0.05 ? dot->x < width / 2 : dot->x <= width / 2;
    bool stays = sx > 0.05 ? left : !left;
    if (sx != 0.05 && shown == (stays ? 1 : 0)) wider = clamp(fabs(sx) * (stays ? 0.5 : 0.25) / 0.05 + 0.5, 1, stays ? 3 : 2);

    double band = side * wider - (shown < 1 ? 1.2 : 0); // the 1.2 keeps dots at the border from flickering
    if (fabs(sx) > 0.05) band = fmax(band, fmin(fabs(sx) * 2.2 * width, furthest));
    else band = fmax(band, fmin(fabs(sy) * 2.2 * width * 1.3, furthest * 1.3));
    shown = x <= edge + band || x > width - edge - band;
    dot->shown = shown;

    double full = side + edge, fade = width * 0.2, inside = fmin(x, width - x);
    double scale = inside <= full ? 1 : inside <= full + fade ? 1 - 0.75 * (inside - full) / fade : 0.25;
    return shown * CDDotSize * scale;
}

void CDDotResize(CDDot *dot, double target, double dt) {
    double last = dot->size == -1 && dot->target == -1 ? 0 : dot->size;
    double alpha = dt > 0 ? smoothing(last > target ? 0.5 : 0.8, dt) : 0; // slower to go than to come
    dot->target = target;
    dot->size = clamp(alpha * target + (1 - alpha) * last, 0, CDDotSize);
}
