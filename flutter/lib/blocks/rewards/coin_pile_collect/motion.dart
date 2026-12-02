// GENERATED from CoinPileCollectMotion.swift by a mechanical translation, then checked.
import 'dart:math' as math;

import 'buffer.dart';
import 'config.dart';

double abs(double x) => x.abs();
double min(double a, double b) => a < b ? a : b;
double max(double a, double b) => a > b ? a : b;
double sqrt(double x) => math.sqrt(x);
double exp(double x) => math.exp(x);
double sin(double x) => math.sin(x);
double cos(double x) => math.cos(x);
double atan2(double y, double x) => math.atan2(y, x);
double pow(double a, double b) => math.pow(a, b).toDouble();
double floor(double x) => x.floorToDouble();
double ceil(double x) => x.ceilToDouble();
double round(double x) => x.roundToDouble();

/// Direct fixed-step translation of cpc-motion, cpc-physics and cpc-engine (CoinPileCollectMotion.swift,
/// itself a translation of the React Native source). All arithmetic stays double.
abstract final class CoinPileCollectMotion {
  static const double LOOP = 8.0;
  static const double DT = 1 / 120;
  static const double RESTORE_IDLE = 2.0;
  static double clamp01(double v) {
    return v < 0
        ? 0
        : v > 1
        ? 1
        : v;
  }

  static double mix(double a, double b, double k) {
    return a + (b - a) * k;
  }

  static double smooth(double a, double b, double v) {
    final double k = clamp01((v - a) / (b - a));
    return k * k * (3 - 2 * k);
  }

  static double easeOut(double k) {
    final double u = 1 - clamp01(k);
    return 1 - u * u * u;
  }

  static double easeInOut(double k) {
    final double x = clamp01(k);
    return x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2;
  }

  static double springAt(double t, double response, double zeta) {
    if (t <= 0) {
      return 0;
    }
    final double w = (2 * math.pi) / response;
    if (zeta >= 1) {
      return 1 - exp(-w * t) * (1 + w * t);
    }
    final double wd = w * sqrt(1 - zeta * zeta);
    return 1 -
        exp(-zeta * w * t) * (cos(wd * t) + ((zeta * w) / wd) * sin(wd * t));
  }

  static void scriptAt(double t, CoinPileCollectBuffer out, double k) {
    final bool held =
        (t >= CpcSCRIPT.down1 && t < CpcSCRIPT.up1) ||
        (t >= CpcSCRIPT.down2 && t < CpcSCRIPT.end);
    final double on = smooth(CpcSCRIPT.slideOn[0], CpcSCRIPT.slideOn[1], t);
    final double off = smooth(CpcSCRIPT.slideOff[0], CpcSCRIPT.slideOff[1], t);
    out[k] = held ? 1 : 0;
    out[k + 1] = CpcSCRIPT.slideMax * on * (1 - off);
  }

  static double xcoinAngle(double t, double kickAt) {
    final double w = (2 * math.pi) / CpcXCOIN.turn;
    double a = w * t;
    if (kickAt >= 0) {
      final double k = (t - kickAt - CpcXCOIN.kickDelay) / CpcXCOIN.kickLength;
      if (k > 0) {
        final double e = k >= 1 ? 1 : easeInOut(k) * 1.0;
        final double over = k >= 1
            ? 0.03 * exp(-(k - 1) * 9) * sin((k - 1) * 22)
            : 0;
        a += 2 * math.pi * CpcXCOIN.kickTurns * (e + over);
      }
    }
    return a;
  }

  static double xcoinEase(double th0, double th1, double w, double s) {
    final double u = clamp01(s);
    final double T = CpcXCOIN.restWindow;
    final double h00 = 2 * u * u * u - 3 * u * u + 1;
    final double h10 = u * u * u - 2 * u * u + u;
    final double h01 = -2 * u * u * u + 3 * u * u;
    return h00 * th0 + h10 * T * w + h01 * th1;
  }

  static double xcoinTarget(double th0, double w) {
    final double ahead = th0 + 0.5 * w * CpcXCOIN.restWindow;
    return 2 * math.pi * ceil(ahead / (2 * math.pi));
  }

  static const double STRIDE = 32;
  static const double X = 0;
  static const double Y = 1;
  static const double PX = 2;
  static const double PY = 3;
  static const double Z = 4;
  static const double AX = 5;
  static const double AY = 6;
  static const double PHI = 7;
  static const double GLOW = 8;
  static const double ALIVE = 9;
  static const double DRAIN = 10;
  static const double VAL = 11;
  static const double FACE = 12;
  static const double RC = 13;
  static const double SLEEP = 14;
  static const double AUX = 15;
  static const double SX = 16;
  static const double SY = 17;
  static const double DUR = 18;
  static const double Z0 = 19;
  static const double RANK = 20;
  static const double ZT = 21;
  static const double ZB = 22;
  static const double CNT = 23;
  static const double R0X = 24;
  static const double R0Y = 25;
  static const double R0Z = 26;
  static const double R0AX = 27;
  static const double R0AY = 28;
  static const double R0PHI = 29;
  static const double RT0 = 30;
  static const double RKIND = 31;
  static const double NMAX = 32;
  static const double FLICK_SPEED = 300;
  static const double FLICK_REACH = 30;
  static const double PUSH_MEMORY = 0.5;
  static const double HS = 9;
  static const double EV_COLLECTED = 0;
  static const double EV_LAST = 1;
  static const double EV_IMPACT = 2;
  static const double EV_CREDIT = 3;
  static const double EV_ALIVE = 4;
  static const double EV_FLOW = 5;
  static const double EV_LASTSPIN = 6;
  static const double EV_CENTS = 7;
  static const double EV_FLICK = 8;
  static const double EV_SIZE = 12;
  static const double IN_RATE = 0;
  static const double IN_FINGER = 1;
  static const double IN_FX = 2;
  static const double IN_FY = 3;
  static const double IN_GX = 4;
  static const double IN_FR = 5;
  static const double IN_FLICKON = 6;
  static const double IN_SIZE = 8;
  static double clamp(double v, double a, double b) {
    return v < a
        ? a
        : v > b
        ? b
        : v;
  }

  static void coinValues(
    double n,
    double totalCents,
    double seed,
    CoinPileCollectBuffer out,
  ) {
    double sum = 0;
    {
      for (double i = 0; i < n; i += 1) {
        final double wgt = 0.55 + rnd(seed, i, 91) * 0.9;
        out[i] = wgt;
        sum += wgt;
      }
    }
    double acc = 0;
    {
      for (double i = 0; i < n; i += 1) {
        final double c = floor((out[i] / sum) * totalCents);
        out[i] = c;
        acc += c;
      }
    }
    double rest = totalCents - acc;
    double i = 0;
    while (rest > 0) {
      out[i.remainder(n)] += 1;
      rest -= 1;
      i += 1;
    }
  }

  static double faceAz(double ax, double ay) {
    return sqrt(max(1 - ax * ax - ay * ay, 0.0004));
  }

  static double radiusOf(CoinPileCollectConfig cfg, double ax, double ay) {
    final double az = sqrt(max(1 - ax * ax - ay * ay, 0.0004));
    return cfg.r * cfg.rcScale * (0.8 + 0.2 * az);
  }

  static void resolveZ(
    CoinPileCollectConfig cfg,
    CoinPileCollectBuffer S,
    double dt,
  ) {
    final double n = cfg.n;
    final double R = cfg.r;
    final double Hh = cfg.t;
    {
      for (double k = 0; k < n; k += 1) {
        final double i = cfg.order[k];
        final double oi = i * STRIDE;
        if (S[oi + ALIVE] < 0.5 || S[oi + DRAIN] > 0) {
          continue;
        }
        final double ax = S[oi + AX];
        final double ay = S[oi + AY];
        final double azi = faceAz(ax, ay);
        final double sinT = sqrt(ax * ax + ay * ay);
        double rx = 0;
        double ry = 1;
        final double rz = 0;
        if (abs(ay) > 0.9) {
          rx = 1;
          ry = 0;
        }
        double ux = ry * azi - rz * ay;
        double uy = rz * ax - rx * azi;
        double uz = rx * ay - ry * ax;
        final double ul = sqrt(ux * ux + uy * uy + uz * uz) + 1e-9;
        ux /= ul;
        uy /= ul;
        uz /= ul;
        final double vx = ay * uz - azi * uy;
        final double vy = azi * ux - ax * uz;
        final double vz = ax * uy - ay * ux;
        double need = Hh * azi + R * sinT + 0.05;
        if (S[oi + ZB] > need) {
          need = S[oi + ZB];
        }
        {
          for (double m = 0; m < k; m += 1) {
            final double j = cfg.order[m];
            final double oj = j * STRIDE;
            if (S[oj + ALIVE] < 0.5 || S[oj + DRAIN] > 0) {
              continue;
            }
            final double cdx = S[oi + X] - S[oj + X];
            final double cdy = S[oi + Y] - S[oj + Y];
            if (cdx * cdx + cdy * cdy > 4 * (R + Hh) * (R + Hh)) {
              continue;
            }
            final double jx = S[oj + AX];
            final double jy = S[oj + AY];
            final double azj = faceAz(jx, jy);
            final double zj = S[oj + ZT];
            {
              for (double q = 0; q < 15; q += 1) {
                final double r = SAMPLE_R[q] * R;
                final double ca = SAMPLE_C[q];
                final double sa = SAMPLE_S[q];
                final double ox = r * (ca * ux + sa * vx);
                final double oy = r * (ca * uy + sa * vy);
                final double oz = r * (ca * uz + sa * vz);
                final double dx = cdx + ox;
                final double dy = cdy + oy;
                final double top = (Hh - jx * dx - jy * dy) / azj;
                final double rad2 = dx * dx + dy * dy + top * top - Hh * Hh;
                if (rad2 > R * R) {
                  continue;
                }
                final double z = zj + top - oz + azi * Hh + 0.12;
                if (z > need) {
                  need = z;
                }
              }
            }
          }
        }
        S[oi + ZT] = need;
      }
    }
    final double kz = dt <= 0 ? 1 : min(dt / 0.05, 1);
    {
      for (double i = 0; i < n; i += 1) {
        final double o = i * STRIDE;
        if (S[o + ALIVE] < 0.5 || S[o + DRAIN] > 0) {
          continue;
        }
        S[o + Z] += (S[o + ZT] - S[o + Z]) * kz;
      }
    }
  }

  static void stepSim(
    CoinPileCollectConfig cfg,
    CoinPileCollectBuffer S,
    double dt,
    CoinPileCollectBuffer inp,
    CoinPileCollectBuffer ev,
  ) {
    final double n = cfg.n;
    final double w = cfg.w;
    final double h = cfg.h;
    final double g = cfg.gravity;
    final double rate = inp[IN_RATE];
    ev[EV_COLLECTED] = 0;
    ev[EV_IMPACT] = 0;
    ev[EV_CENTS] = 0;
    ev[EV_FLICK] = 0;
    final double flowTarget = rate > 0.01 ? 1 : 0;
    final double fk = flowTarget > ev[EV_FLOW] ? dt / 0.25 : dt / 0.12;
    ev[EV_FLOW] = clamp(
      ev[EV_FLOW] + (flowTarget - ev[EV_FLOW]) * min(fk, 1),
      0,
      1,
    );
    if (rate > 0.01) {
      ev[EV_CREDIT] += rate * dt;
      while (ev[EV_CREDIT] >= 1) {
        double best = -1;
        double bd = 1e12;
        {
          for (double i = 0; i < n; i += 1) {
            final double o = i * STRIDE;
            if (S[o + ALIVE] < 0.5 || S[o + DRAIN] > 0 || S[o + CNT] < 0.5) {
              continue;
            }
            final double dx = cfg.mx - S[o + X];
            final double dy = cfg.my - S[o + Y];
            final double d2 = dx * dx + dy * dy * 1.15;
            if (d2 < bd) {
              bd = d2;
              best = i;
            }
          }
        }
        if (best < 0) {
          ev[EV_CREDIT] = 1;
          break;
        }
        final double o = best * STRIDE;
        S[o + DRAIN] = 0.0001;
        S[o + SX] = S[o + X];
        S[o + SY] = S[o + Y];
        S[o + Z0] = S[o + Z];
        S[o + R0AX] = S[o + AX];
        S[o + R0AY] = S[o + AY];
        S[o + DUR] = clamp(sqrt(bd) / 360, 0.13, 0.36);
        ev[EV_CREDIT] -= 1;
      }
    } else {
      ev[EV_CREDIT] = min(ev[EV_CREDIT], 0.999);
    }
    double alive = 0;
    {
      for (double i = 0; i < n; i += 1) {
        final double o = i * STRIDE;
        if (S[o + ALIVE] > 0.5 && S[o + DRAIN] == 0 && S[o + CNT] > 0.5) {
          alive += 1;
        }
      }
    }
    ev[EV_ALIVE] = alive;
    final double damp = 0.9985;
    final double funnel = 900 * clamp(rate / 14, 0, 1.4);
    final bool awakeAll =
        rate > 0.01 || inp[IN_FINGER] > 0.5 || inp[IN_GX] != 0;
    {
      for (double i = 0; i < n; i += 1) {
        final double o = i * STRIDE;
        if (S[o + ALIVE] < 0.5 || S[o + DRAIN] > 0) {
          continue;
        }
        if (awakeAll) {
          S[o + SLEEP] = 0;
        }
        if (S[o + SLEEP] >= 24) {
          S[o + PX] = S[o + X];
          S[o + PY] = S[o + Y];
          continue;
        }
        final double x = S[o + X];
        final double y = S[o + Y];
        double vx = x - S[o + PX];
        double vy = y - S[o + PY];
        final double spd = sqrt(vx * vx + vy * vy) / dt;
        final double dk = damp - 0.045 * (1 - smooth(25, 140, spd));
        vx *= dk;
        vy *= dk;
        if (S[o + R0X] > 0) {
          S[o + R0X] = max(S[o + R0X] - dt, 0);
        }
        double ax = inp[IN_GX];
        double ay = g;
        if (rate > 0.01) {
          final double dx = cfg.mx - x;
          final double dy = cfg.my - y;
          final double d = sqrt(dx * dx + dy * dy) + 0.001;
          if (d < cfg.reach) {
            final double k = (1 - d / cfg.reach) * funnel;
            ax += (dx / d) * k;
            ay += (dy / d) * k * 0.6 - g * 0.25 * (1 - d / cfg.reach);
          }
        }
        vx += ax * dt * dt;
        vy += ay * dt * dt;
        S[o + PX] = x;
        S[o + PY] = y;
        S[o + X] = x + vx;
        S[o + Y] = y + vy;
        if (rate <= 0.01 &&
            inp[IN_FLICKON] > 0.5 &&
            S[o + R0X] > 0 &&
            S[o + CNT] > 0.5) {
          final double sp = sqrt(vx * vx + vy * vy) / dt;
          final double mdx = cfg.mx - (x + vx);
          final double mdy = cfg.my - (y + vy);
          if (sp > FLICK_SPEED &&
              mdx * mdx + mdy * mdy < FLICK_REACH * FLICK_REACH &&
              mdx * vx + mdy * vy > 0) {
            S[o + DRAIN] = 0.0001;
            S[o + SX] = S[o + X];
            S[o + SY] = S[o + Y];
            S[o + Z0] = S[o + Z];
            S[o + R0AX] = S[o + AX];
            S[o + R0AY] = S[o + AY];
            S[o + DUR] = 0.14;
            ev[EV_FLICK] += 1;
          }
        }
      }
    }
    double zTop = 0;
    {
      for (double i = 0; i < n; i += 1) {
        final double o = i * STRIDE;
        if (S[o + ALIVE] > 0.5 && S[o + DRAIN] == 0 && S[o + Z] > zTop) {
          zTop = S[o + Z];
        }
      }
    }
    zTop += cfg.t * 3;
    {
      for (double i = 0; i < n; i += 1) {
        final double o = i * STRIDE;
        if (S[o + ALIVE] < 0.5 || S[o + DRAIN] == 0) {
          continue;
        }
        final double p = min(S[o + DRAIN] + dt / S[o + DUR], 1);
        S[o + DRAIN] = p;
        final double e = p * p * (3 - 2 * p) * 0.35 + p * p * p * 0.65;
        S[o + X] = S[o + SX] + (cfg.mx - S[o + SX]) * e;
        S[o + Y] = S[o + SY] + (cfg.my - S[o + SY]) * e;
        S[o + PX] = S[o + X];
        S[o + PY] = S[o + Y];
        S[o + Z] = S[o + Z0] + (zTop - S[o + Z0]) * smooth(0, 0.35, p);
        S[o + GLOW] = 1;
        final double ddx = cfg.mx - S[o + SX];
        final double ddy = cfg.my - S[o + SY];
        final double dl = sqrt(ddx * ddx + ddy * ddy) + 0.001;
        final double tip = smooth(0.2, 0.85, p);
        S[o + AX] = S[o + R0AX] + (-(ddy / dl) * 0.94 - S[o + R0AX]) * tip;
        S[o + AY] = S[o + R0AY] + ((ddx / dl) * 0.94 - S[o + R0AY]) * tip;
        if (p >= 1) {
          if (alive == 0 && S[o + AUX] == 0) {
            S[o + AUX] = 0.3;
            ev[EV_LASTSPIN] = 0.3;
          }
          if (S[o + AUX] > 0) {
            S[o + AUX] = max(S[o + AUX] - dt, 0.0001);
            ev[EV_LASTSPIN] = S[o + AUX];
            if (S[o + AUX] > 0.0002) {
              continue;
            }
          }
          S[o + ALIVE] = 0;
          S[o + CNT] = 0;
          S[o + DRAIN] = 0;
          S[o + AUX] = 0;
          ev[EV_COLLECTED] += 1;
          ev[EV_CENTS] += S[o + VAL];
          ev[EV_LAST] = i;
        }
      }
    }
    final double fOn = inp[IN_FINGER];
    final double fr = inp[IN_FR];
    {
      for (double it = 0; it < 4; it += 1) {
        {
          for (double i = 0; i < n; i += 1) {
            final double oi = i * STRIDE;
            if (S[oi + ALIVE] < 0.5) {
              continue;
            }
            final bool drainI = S[oi + DRAIN] > 0;
            {
              for (double j = i + 1; j < n; j += 1) {
                final double oj = j * STRIDE;
                if (S[oj + ALIVE] < 0.5) {
                  continue;
                }
                final bool drainJ = S[oj + DRAIN] > 0;
                if (drainI && drainJ) {
                  continue;
                }
                final double dz = abs(S[oi + ZB] - S[oj + ZB]);
                final double same =
                    1 - smooth(cfg.layerGap * 0.4, cfg.layerGap * 1.7, dz);
                final double f = cfg.overlap + (1 - cfg.overlap) * same;
                final double minD = (S[oi + RC] + S[oj + RC]) * f;
                final double dx = S[oj + X] - S[oi + X];
                final double dy = S[oj + Y] - S[oi + Y];
                final double d2 = dx * dx + dy * dy;
                if (d2 >= minD * minD || d2 < 1e-6) {
                  continue;
                }
                final double d = sqrt(d2);
                final double nx = dx / d;
                final double ny = dy / d;
                final double pen = minD - d;
                double wi = 0.5;
                double wj = 0.5;
                if (drainI) {
                  wi = 0;
                  wj = 1;
                } else {
                  if (drainJ) {
                    wi = 1;
                    wj = 0;
                  } else {
                    final bool sI = S[oi + SLEEP] >= 24;
                    final bool sJ = S[oj + SLEEP] >= 24;
                    if (sI && sJ) {
                      continue;
                    }
                    if (sI) {
                      wi = 0;
                      wj = 1;
                      if (pen > 0.8) {
                        S[oi + SLEEP] = 0;
                      }
                    } else {
                      if (sJ) {
                        wi = 1;
                        wj = 0;
                        if (pen > 0.8) {
                          S[oj + SLEEP] = 0;
                        }
                      }
                    }
                  }
                }
                if (it == 0) {
                  final double rv =
                      (S[oj + X] - S[oj + PX] - (S[oi + X] - S[oi + PX])) * nx +
                      (S[oj + Y] - S[oj + PY] - (S[oi + Y] - S[oi + PY])) * ny;
                  final double sp = -rv / dt;
                  if (sp > ev[EV_IMPACT]) {
                    ev[EV_IMPACT] = sp;
                  }
                }
                S[oi + X] -= nx * pen * wi;
                S[oi + Y] -= ny * pen * wi;
                S[oj + X] += nx * pen * wj;
                S[oj + Y] += ny * pen * wj;
                final double tx = -ny;
                final double ty = nx;
                final double rt =
                    (S[oj + X] - S[oj + PX] - (S[oi + X] - S[oi + PX])) * tx +
                    (S[oj + Y] - S[oj + PY] - (S[oi + Y] - S[oi + PY])) * ty;
                final double mu = min(0.5 * same, 1) * 0.55;
                S[oi + X] += tx * rt * mu * wi;
                S[oi + Y] += ty * rt * mu * wi;
                S[oj + X] -= tx * rt * mu * wj;
                S[oj + Y] -= ty * rt * mu * wj;
              }
            }
          }
        }
        {
          for (double i = 0; i < n; i += 1) {
            final double o = i * STRIDE;
            if (S[o + ALIVE] < 0.5 || S[o + DRAIN] > 0) {
              continue;
            }
            final double rc = S[o + RC];
            if (S[o + SLEEP] >= 24 && fOn < 0.5) {
              continue;
            }
            if (S[o + X] < rc) {
              S[o + X] = rc;
            }
            if (S[o + X] > w - rc) {
              S[o + X] = w - rc;
            }
            if (S[o + Y] > h - rc) {
              S[o + Y] = h - rc;
              S[o + PX] += (S[o + X] - S[o + PX]) * 0.35;
            }
            if (cfg.keepOn > 0 &&
                S[o + X] < cfg.keepW + rc * 0.3 &&
                S[o + Y] < cfg.keepH + rc * 0.6 &&
                S[o + Y] > -rc * 2) {
              final double over = cfg.keepH + rc * 0.6 - S[o + Y];
              S[o + Y] += min(over * 0.35, 8);
            }
            if (fOn > 0.5) {
              final double dx = S[o + X] - inp[IN_FX];
              final double dy = S[o + Y] - inp[IN_FY];
              final double d2 = dx * dx + dy * dy;
              final double m = rc * 0.9 + fr;
              if (d2 < m * m && d2 > 1e-6) {
                final double d = sqrt(d2);
                S[o + X] += (dx / d) * (m - d);
                S[o + Y] += (dy / d) * (m - d);
                S[o + SLEEP] = 0;
                S[o + R0X] = PUSH_MEMORY;
                if (S[o + GLOW] < 0.15) {
                  S[o + GLOW] = 0.15;
                }
              }
            }
          }
        }
      }
    }
    {
      for (double i = 0; i < n; i += 1) {
        final double o = i * STRIDE;
        if (S[o + ALIVE] < 0.5) {
          continue;
        }
        if (S[o + DRAIN] == 0) {
          double vx = S[o + X] - S[o + PX];
          double vy = S[o + Y] - S[o + PY];
          final double maxv = 1400 * dt;
          final double sp = sqrt(vx * vx + vy * vy);
          if (sp > maxv) {
            vx *= maxv / sp;
            vy *= maxv / sp;
            S[o + PX] = S[o + X] - vx;
            S[o + PY] = S[o + Y] - vy;
          }
          if (S[o + SLEEP] >= 24) {
            if (sp > 0.6 * dt * 120) {
              S[o + SLEEP] = 0;
            } else {
              S[o + PX] = S[o + X];
              S[o + PY] = S[o + Y];
            }
          } else {
            final double rx = S[o + X] - S[o + SX];
            final double ry = S[o + Y] - S[o + SY];
            if (rx * rx + ry * ry < 0.12) {
              S[o + SLEEP] += 1;
              if (S[o + SLEEP] >= 24) {
                S[o + PX] = S[o + X];
                S[o + PY] = S[o + Y];
              }
            } else {
              S[o + SX] = S[o + X];
              S[o + SY] = S[o + Y];
              S[o + SLEEP] = 0;
            }
          }
          final double dx = cfg.mx - S[o + X];
          final double dy = cfg.my - S[o + Y];
          final double d = sqrt(dx * dx + dy * dy);
          final double river = 40 + 50 * clamp(rate / 14, 0, 1);
          final double target =
              ev[EV_FLOW] *
              smooth(river, 28, d) *
              (rate > 0.01 || ev[EV_FLOW] > 0.05 ? 1 : 0);
          final double k = target > S[o + GLOW] ? dt / 0.06 : dt / 0.28;
          S[o + GLOW] += (target - S[o + GLOW]) * min(k, 1);
        }
      }
    }
    resolveZ(cfg, S, dt);
  }

  static void loadHeap(CoinPileCollectConfig cfg, CoinPileCollectBuffer S) {
    final double n = cfg.n;
    final CoinPileCollectBuffer Hp = cfg.heap;
    {
      for (double i = 0; i < n; i += 1) {
        final double o = i * STRIDE;
        final double h = i * HS;
        S[o + X] = Hp[h];
        S[o + Y] = Hp[h + 1];
        S[o + PX] = Hp[h];
        S[o + PY] = Hp[h + 1];
        S[o + Z] = Hp[h + 2];
        S[o + ZT] = Hp[h + 2];
        S[o + AX] = Hp[h + 3];
        S[o + AY] = Hp[h + 4];
        S[o + PHI] = Hp[h + 5];
        S[o + FACE] = Hp[h + 6];
        S[o + RANK] = Hp[h + 7];
        S[o + RC] = radiusOf(cfg, Hp[h + 3], Hp[h + 4]);
        S[o + ZB] = Hp[h + 8];
        S[o + ALIVE] = 1;
        S[o + CNT] = 1;
        S[o + DRAIN] = 0;
        S[o + GLOW] = 0;
        S[o + SLEEP] = 100;
        S[o + AUX] = 0;
        S[o + R0X] = 0;
      }
    }
  }

  static const double CTL = NMAX * STRIDE;
  static const double C_STEP = 0;
  static const double C_MODE = 1;
  static const double C_MT = 2;
  static const double C_VALVE = 3;
  static const double C_THR = 4;
  static const double C_LATCH = 5;
  static const double C_EMPTYT = 6;
  static const double C_PRESS = 7;
  static const double C_BULGE = 8;
  static const double C_BULGEV = 9;
  static const double C_LIT = 10;
  static const double C_PILLA = 11;
  static const double C_CENTS = 12;
  static const double C_TARGET = 13;
  static const double C_KICKAT = 14;
  static const double C_HOLDPREV = 15;
  static const double C_RETEND = 16;
  static const double C_LANDED = 17;
  static const double C_RET_ALL = 18;
  static const double C_XTH0 = 19;
  static const double C_XTH1 = 20;
  static const double C_XW = 21;
  static const double C_FLOW = 22;
  static const double C_TOTAL = 23;
  static const double C_N = 24;
  static const double C_TAP = 25;
  static const double C_FRESH = 26;
  static const double C_CREDIT = 27;
  static const double C_SFLOW = 28;
  static const double CTL_SIZE = 32;
  static const double STATE_SIZE = CTL + CTL_SIZE;
  static const double IN_HOLD = 8;
  static const double IN_SLIDE = 9;
  static const double IN_REDUCED = 10;
  static const double IN_CMD = 11;
  static const double IN_UP = 12;
  static const double IN_FLICKT = 13;
  static const double INPUT_SIZE = 16;
  static const double MODE_LIVE = 0;
  static const double MODE_RETURN = 1;
  static const double MODE_FADE_OUT = 2;
  static const double MODE_FADE_IN = 3;
  static const double EVX_EMPTY = 12;
  static const double EVX_LANDED = 13;
  static const double EVX_REFILLED = 14;
  static const double EVX_LATCH = 15;
  static const double EVENT_SIZE = 16;
  static CoinPileCollectBuffer makeInputs() {
    final CoinPileCollectBuffer inp = CoinPileCollectBuffer.count(INPUT_SIZE);
    inp[IN_FLICKT] = 99;
    return inp;
  }

  static CoinPileCollectBuffer makeEvents() {
    return CoinPileCollectBuffer.count(EVENT_SIZE);
  }

  static void setValues(
    CoinPileCollectConfig cfg,
    CoinPileCollectBuffer A,
    double totalCents,
  ) {
    final CoinPileCollectBuffer vals = CoinPileCollectBuffer([0]);
    vals.length = cfg.n;
    coinValues(cfg.n, totalCents, cfg.seed, vals);
    {
      for (double i = 0; i < cfg.n; i += 1) {
        A[i * STRIDE + VAL] = vals[i];
      }
    }
    A[CTL + C_TOTAL] = totalCents;
    A[CTL + C_N] = cfg.n;
  }

  static void initState(
    CoinPileCollectConfig cfg,
    CoinPileCollectBuffer A,
    double totalCents,
  ) {
    loadHeap(cfg, A);
    setValues(cfg, A, totalCents);
    A[CTL + C_STEP] = 0;
    A[CTL + C_MODE] = MODE_LIVE;
    A[CTL + C_MT] = 0;
    A[CTL + C_VALVE] = 0;
    A[CTL + C_THR] = 1;
    A[CTL + C_LATCH] = 0;
    A[CTL + C_EMPTYT] = -1;
    A[CTL + C_PRESS] = 0;
    A[CTL + C_BULGE] = 0;
    A[CTL + C_BULGEV] = 0;
    A[CTL + C_LIT] = 0;
    A[CTL + C_PILLA] = 1;
    A[CTL + C_CENTS] = totalCents;
    A[CTL + C_TARGET] = totalCents;
    A[CTL + C_KICKAT] = -1;
    A[CTL + C_HOLDPREV] = 0;
    A[CTL + C_RETEND] = 0;
    A[CTL + C_LANDED] = 0;
    A[CTL + C_RET_ALL] = 0;
    A[CTL + C_FLOW] = 0;
    A[CTL + C_TAP] = 0;
    A[CTL + C_FRESH] = 0;
    A[CTL + C_CREDIT] = 0;
    A[CTL + C_SFLOW] = 0;
  }

  static double clockOf(CoinPileCollectBuffer A) {
    return A[CTL + C_STEP] * DT;
  }

  static double countCents(CoinPileCollectConfig cfg, CoinPileCollectBuffer A) {
    double sum = 0;
    {
      for (double i = 0; i < cfg.n; i += 1) {
        final double o = i * STRIDE;
        if (A[o + CNT] > 0.5) {
          sum += A[o + VAL];
        }
      }
    }
    return sum;
  }

  static void spawnPose(
    CoinPileCollectConfig cfg,
    CoinPileCollectBuffer A,
    double i,
    double order,
  ) {
    final double o = i * STRIDE;
    final double h = i * HS;
    final double rx = cfg.heap[h];
    final double ry = cfg.heap[h + 1];
    final double u = rnd(cfg.seed, i, 41);
    final double v = rnd(cfg.seed, i, 42);
    final double x = min(
      max(rx + (u - 0.5) * 60, cfg.r * 0.8),
      cfg.w - cfg.r * 0.8,
    );
    final double y =
        -cfg.r -
        CpcRAIN.spawnY -
        v * CpcRAIN.spawnSpread -
        (order.remainder(3)) * 14;
    A[o + R0X] = x;
    A[o + R0Y] = y;
    A[o + R0Z] = cfg.heap[h + 2] + 70;
    final double a = rnd(cfg.seed, i, 43) * 6.2831853;
    final double m = 0.55 + 0.4 * rnd(cfg.seed, i, 44);
    A[o + R0AX] = cos(a) * m;
    A[o + R0AY] = sin(a) * m;
    A[o + R0PHI] = rnd(cfg.seed, i, 45) * 6.2831853;
    final double d = max(ry - y, 40);
    A[o + DUR] = sqrt((2 * d) / CpcRAIN.gravity);
  }

  static void beginReturn(
    CoinPileCollectConfig cfg,
    CoinPileCollectBuffer A,
    bool rain,
  ) {
    final double n = cfg.n;
    final double stagger = rain ? CpcRAIN.stagger : CpcRAIN.glideStagger * 2;
    double k = 0;
    double end = 0;
    {
      for (double q = 0; q < n; q += 1) {
        final double i = cfg.order[q];
        final double o = i * STRIDE;
        final double h = i * HS;
        final bool present =
            A[o + ALIVE] > 0.5 &&
            A[o + CNT] > 0.5 &&
            A[o + DRAIN] == 0 &&
            !rain;
        if (present) {
          A[o + RKIND] = 0;
          A[o + R0X] = A[o + X];
          A[o + R0Y] = A[o + Y];
          A[o + R0Z] = A[o + Z];
          A[o + R0AX] = A[o + AX];
          A[o + R0AY] = A[o + AY];
          A[o + R0PHI] = A[o + PHI];
          A[o + RT0] = 0;
          A[o + DUR] = CpcRAIN.glide;
          end = max(end, CpcRAIN.glide);
        } else {
          A[o + RKIND] = 1;
          A[o + CNT] = 0;
          A[o + ALIVE] = 0;
          A[o + DRAIN] = 0;
          A[o + GLOW] = 0;
          spawnPose(cfg, A, i, k);
          A[o + RT0] = k * stagger;
          end = max(end, k * stagger + A[o + DUR] + CpcRAIN.bounce);
          k += 1;
        }
        A[o + FACE] = cfg.heap[h + 6];
      }
    }
    A[CTL + C_MODE] = MODE_RETURN;
    A[CTL + C_MT] = 0;
    A[CTL + C_RETEND] = end + 0.05;
    A[CTL + C_LANDED] = 0;
    A[CTL + C_RET_ALL] = rain ? 1 : 0;
    A[CTL + C_LATCH] = 0;
    A[CTL + C_VALVE] = 0;
    A[CTL + C_LIT] = 0;
    A[CTL + C_CREDIT] = 0;
    A[CTL + C_SFLOW] = 0;
    A[CTL + C_TARGET] = countCents(cfg, A);
  }

  static void returnPose(
    CoinPileCollectConfig cfg,
    CoinPileCollectBuffer A,
    double i,
    double mt,
    CoinPileCollectBuffer ev,
  ) {
    final double o = i * STRIDE;
    final double h = i * HS;
    final double s = mt - A[o + RT0];
    final double rx = cfg.heap[h];
    final double ry = cfg.heap[h + 1];
    final double rz = cfg.heap[h + 2];
    final double rax = cfg.heap[h + 3];
    final double ray = cfg.heap[h + 4];
    final double rphi = cfg.heap[h + 5];
    if (A[o + RKIND] < 0.5) {
      final double k = smooth(0, 1, s / A[o + DUR]);
      A[o + X] = mix(A[o + R0X], rx, k);
      A[o + Y] = mix(A[o + R0Y], ry, k);
      A[o + Z] = mix(A[o + R0Z], rz, k);
      A[o + AX] = mix(A[o + R0AX], rax, k);
      A[o + AY] = mix(A[o + R0AY], ray, k);
      A[o + PHI] = rphi;
      A[o + PX] = A[o + X];
      A[o + PY] = A[o + Y];
      return;
    }
    if (s < 0) {
      A[o + ALIVE] = 0;
      return;
    }
    final double tau = A[o + DUR];
    A[o + ALIVE] = 1;
    if (s < tau) {
      final double k = s / tau;
      A[o + Y] = A[o + R0Y] + (ry - A[o + R0Y]) * k * k;
      final double dx = smooth(0, 1, k);
      A[o + X] = mix(A[o + R0X], rx, dx);
      final double tk = smooth(0.25, 1, k);
      A[o + AX] = mix(A[o + R0AX], rax, tk);
      A[o + AY] = mix(A[o + R0AY], ray, tk);
      A[o + PHI] = rphi + (A[o + R0PHI] - rphi) * (1 - k) + (1 - k) * 9.4;
      A[o + Z] = rz + (A[o + R0Z] - rz) * (1 - k);
      A[o + CNT] = 0;
    } else {
      final double u = s - tau;
      if (A[o + CNT] < 0.5) {
        A[o + CNT] = 1;
        ev[EVX_LANDED] += 1;
        A[CTL + C_LANDED] += 1;
        A[CTL + C_TARGET] += A[o + VAL];
      }
      final double k = clamp01(u / CpcRAIN.bounce);
      final double decay = exp(-u * 9);
      A[o + Y] = ry;
      A[o + X] = rx;
      A[o + Z] = rz + CpcRAIN.bounceZ * decay * abs(sin(u * 17));
      final double wob = decay * sin(u * 22) * 0.12 * (1 - k);
      A[o + AX] = rax + wob;
      A[o + AY] = ray - wob * 0.6;
      A[o + PHI] = rphi;
    }
    A[o + PX] = A[o + X];
    A[o + PY] = A[o + Y];
  }

  static double countAlive(CoinPileCollectConfig cfg, CoinPileCollectBuffer A) {
    double c = 0;
    {
      for (double i = 0; i < cfg.n; i += 1) {
        final double o = i * STRIDE;
        if (A[o + ALIVE] > 0.5 && A[o + CNT] > 0.5 && A[o + DRAIN] == 0) {
          c += 1;
        }
      }
    }
    return c;
  }

  static double countDraining(
    CoinPileCollectConfig cfg,
    CoinPileCollectBuffer A,
  ) {
    double c = 0;
    {
      for (double i = 0; i < cfg.n; i += 1) {
        final double o = i * STRIDE;
        if (A[o + ALIVE] > 0.5 && A[o + DRAIN] > 0) {
          c += 1;
        }
      }
    }
    return c;
  }

  static void stepFade(
    CoinPileCollectConfig cfg,
    CoinPileCollectBuffer A,
    CoinPileCollectBuffer inp,
    CoinPileCollectBuffer ev,
  ) {
    A[CTL + C_MT] += DT;
    final double mt = A[CTL + C_MT];
    final double n = cfg.n;
    final bool out = A[CTL + C_MODE] == MODE_FADE_OUT;
    final double group = 0.12;
    double landed = 0;
    {
      for (double i = 0; i < n; i += 1) {
        final double o = i * STRIDE;
        final double dx = cfg.mx - A[o + X];
        final double dy = cfg.my - A[o + Y];
        final double d = sqrt(dx * dx + dy * dy);
        final double g = d < 90
            ? 0
            : d < 150
            ? 1
            : 2;
        final double gi = out ? g : 2 - g;
        final double k = clamp01((mt - gi * group) / group);
        final double a = out ? 1 - k : k;
        A[o + ALIVE] = a;
        A[o + CNT] = a > 0.5 ? 1 : 0;
        A[o + GLOW] = 0;
        if (a > 0.5) {
          landed += 1;
        }
      }
    }
    A[CTL + C_TARGET] = countCents(cfg, A);
    A[CTL + C_CENTS] = A[CTL + C_TARGET];
    if (mt >= group * 3 + 0.02) {
      if (out) {
        A[CTL + C_MODE] = MODE_LIVE;
        A[CTL + C_EMPTYT] = 0;
        A[CTL + C_KICKAT] = clockOf(A);
        A[CTL + C_PILLA] = CpcEMPTY.pillAlpha;
        A[CTL + C_MT] = 0;
        ev[EVX_EMPTY] = 1;
      } else {
        loadHeap(cfg, A);
        A[CTL + C_MODE] = MODE_LIVE;
        A[CTL + C_EMPTYT] = -1;
        A[CTL + C_TARGET] = A[CTL + C_TOTAL];
        A[CTL + C_CENTS] = A[CTL + C_TOTAL];
        A[CTL + C_PILLA] = 1;
        ev[EVX_REFILLED] = 1;
      }
    }
    if (landed < 0) {
      ev[EVX_LANDED] = 0;
    }
  }

  static void engineStep(
    CoinPileCollectConfig cfg,
    CoinPileCollectBuffer A,
    CoinPileCollectBuffer inp,
    CoinPileCollectBuffer ev,
  ) {
    final double dt = DT;
    double mode = A[CTL + C_MODE];
    final double n = cfg.n;
    {
      for (double q = 0; q < EVENT_SIZE; q += 1) {
        ev[q] = 0;
      }
    }
    A[CTL + C_STEP] += 1;
    final double cmd = inp[IN_CMD];
    inp[IN_CMD] = 0;
    final double hold = inp[IN_HOLD] > 0.5 ? 1 : 0;
    final double prevHold = A[CTL + C_HOLDPREV];
    final bool latched = A[CTL + C_LATCH] > 0.5;
    double held = hold;
    if (hold > 0.5 && prevHold < 0.5) {
      A[CTL + C_TAP] = 0;
      A[CTL + C_FRESH] = latched ? 1 : 0;
      if (latched) {
        A[CTL + C_LATCH] = 0;
        ev[EVX_LATCH] = -1;
      }
    }
    if (hold > 0.5) {
      A[CTL + C_TAP] += dt;
    }
    if (hold < 0.5 && prevHold > 0.5) {
      if (A[CTL + C_TAP] < 0.18 &&
          A[CTL + C_FRESH] < 0.5 &&
          mode == MODE_LIVE &&
          A[CTL + C_EMPTYT] < 0) {
        A[CTL + C_LATCH] = 1;
        ev[EVX_LATCH] = 1;
      }
      A[CTL + C_FRESH] = 0;
    }
    if (A[CTL + C_FRESH] > 0.5) {
      held = 0;
    }
    A[CTL + C_HOLDPREV] = hold;
    final double press = A[CTL + C_PRESS];
    final double pressTarget = hold > 0.5 && mode == MODE_LIVE ? 1 : 0;
    A[CTL + C_PRESS] =
        press + (pressTarget - press) * min(dt / CpcPILL.pressTau, 1);
    if (cmd == 1) {
      A[CTL + C_LATCH] = mode == MODE_LIVE && A[CTL + C_EMPTYT] < 0
          ? 1
          : A[CTL + C_LATCH];
    }
    if (cmd == 2) {
      A[CTL + C_LATCH] = 0;
    }
    if (cmd == 3 && mode == MODE_LIVE) {
      beginReturn(cfg, A, A[CTL + C_TARGET] == 0);
      mode = MODE_RETURN;
    }
    if (mode == MODE_LIVE) {
      final double alive = countAlive(cfg, A);
      final bool lat = A[CTL + C_LATCH] > 0.5;
      final bool want =
          (held > 0.5 || lat) &&
          alive > 0 &&
          A[CTL + C_EMPTYT] < 0 &&
          inp[IN_REDUCED] < 0.5;
      final double v = A[CTL + C_VALVE];
      if (want && v < 0.001 && A[CTL + C_CREDIT] < 0.7) {
        A[CTL + C_CREDIT] = 0.7;
      }
      final double nv =
          v +
          ((want ? 1 : 0) - v) *
              min(dt / (want ? CpcVALVE.attack : CpcVALVE.release), 1);
      A[CTL + C_VALVE] = nv < 0.0005 ? 0 : nv;
      final double slide = held > 0.5 && !lat ? inp[IN_SLIDE] : 0;
      final double thrTarget =
          1 -
          (1 - CpcVALVE.throttleMin) * smooth(0, CpcVALVE.throttleSlide, slide);
      A[CTL + C_THR] +=
          (thrTarget - A[CTL + C_THR]) * min(dt / CpcVALVE.throttleLag, 1);
      final double rate = CpcVALVE.rate * A[CTL + C_VALVE] * A[CTL + C_THR];
      inp[IN_RATE] = rate;
      inp[IN_FLICKT] = inp[IN_FINGER] > 0.5 ? 0 : inp[IN_FLICKT] + dt;
      inp[IN_FLICKON] = inp[IN_FLICKT] < 0.6 ? 1 : 0;
      ev[EV_CREDIT] = A[CTL + C_CREDIT];
      ev[EV_FLOW] = A[CTL + C_SFLOW];
      stepSim(cfg, A, dt, inp, ev);
      A[CTL + C_CREDIT] = ev[EV_CREDIT];
      A[CTL + C_SFLOW] = ev[EV_FLOW];
      A[CTL + C_FLOW] = clamp01(rate / CpcVALVE.rate);
      final double coll = ev[EV_COLLECTED];
      if (coll > 0) {
        A[CTL + C_BULGEV] += coll * 1.8;
      }
      A[CTL + C_TARGET] = countCents(cfg, A);
      final double now = countAlive(cfg, A);
      final double draining = countDraining(cfg, A);
      if (now == 0 &&
          draining == 0 &&
          ev[EV_LASTSPIN] <= 0 &&
          A[CTL + C_EMPTYT] < 0 &&
          A[CTL + C_TARGET] == 0) {
        A[CTL + C_EMPTYT] = 0;
        A[CTL + C_KICKAT] = clockOf(A);
        A[CTL + C_LATCH] = 0;
        ev[EVX_EMPTY] = 1;
      } else {
        if (A[CTL + C_EMPTYT] >= 0) {
          A[CTL + C_EMPTYT] += dt;
          if (A[CTL + C_EMPTYT] >= CpcEMPTY.rainDelay &&
              inp[IN_REDUCED] < 0.5) {
            beginReturn(cfg, A, true);
          }
        }
      }
      final double pillTarget = A[CTL + C_EMPTYT] >= 0 ? CpcEMPTY.pillAlpha : 1;
      A[CTL + C_PILLA] +=
          (pillTarget - A[CTL + C_PILLA]) * min(dt / CpcPILL.alphaTau, 1);
      final double litTarget = A[CTL + C_FLOW] > 0.05 ? 1 : 0;
      A[CTL + C_LIT] +=
          (litTarget - A[CTL + C_LIT]) * min(dt / CpcPILL.litTau, 1);
    } else {
      if (mode == MODE_RETURN) {
        A[CTL + C_MT] += dt;
        final double mt = A[CTL + C_MT];
        {
          for (double i = 0; i < n; i += 1) {
            returnPose(cfg, A, i, mt, ev);
          }
        }
        final double total = A[CTL + C_TOTAL];
        final double frac = total > 0 ? A[CTL + C_TARGET] / total : 1;
        final bool full = A[CTL + C_RET_ALL] > 0.5;
        final double pillTarget = full
            ? CpcEMPTY.pillAlpha + (1 - CpcEMPTY.pillAlpha) * clamp01(frac)
            : 1;
        A[CTL + C_PILLA] +=
            (pillTarget - A[CTL + C_PILLA]) * min(dt / CpcPILL.alphaTau, 1);
        A[CTL + C_LIT] += (0 - A[CTL + C_LIT]) * min(dt / CpcPILL.litTau, 1);
        A[CTL + C_FLOW] = 0;
        A[CTL + C_VALVE] = 0;
        if (mt >= A[CTL + C_RETEND]) {
          loadHeap(cfg, A);
          A[CTL + C_MODE] = MODE_LIVE;
          A[CTL + C_EMPTYT] = -1;
          A[CTL + C_KICKAT] = full ? A[CTL + C_KICKAT] : -1;
          A[CTL + C_TARGET] = A[CTL + C_TOTAL];
          A[CTL + C_PILLA] = 1;
          A[CTL + C_LATCH] = 0;
          ev[EVX_REFILLED] = 1;
        }
      } else {
        stepFade(cfg, A, inp, ev);
      }
    }
    final double bw = (2 * math.pi) / CpcPILLBulgeSpring.response;
    final double zeta = CpcPILLBulgeSpring.zeta;
    double b = A[CTL + C_BULGE];
    double bv = A[CTL + C_BULGEV];
    bv += (-bw * bw * b - 2 * zeta * bw * bv) * dt;
    b += bv * dt;
    A[CTL + C_BULGE] = b;
    A[CTL + C_BULGEV] = bv;
    final double cur = A[CTL + C_CENTS];
    final double tgt = A[CTL + C_TARGET];
    final double nc = cur + (tgt - cur) * min(dt / CpcROLL.tau, 1);
    A[CTL + C_CENTS] = abs(nc - tgt) < 0.004 ? tgt : nc;
  }

  static void reducedStep(
    CoinPileCollectConfig cfg,
    CoinPileCollectBuffer A,
    CoinPileCollectBuffer inp,
    CoinPileCollectBuffer ev,
  ) {
    final double mode = A[CTL + C_MODE];
    A[CTL + C_STEP] += 1;
    {
      for (double q = 0; q < EVENT_SIZE; q += 1) {
        ev[q] = 0;
      }
    }
    final bool hold = inp[IN_HOLD] > 0.5;
    final bool prev = A[CTL + C_HOLDPREV] > 0.5;
    A[CTL + C_HOLDPREV] = hold ? 1 : 0;
    final double cmd = inp[IN_CMD];
    inp[IN_CMD] = 0;
    if (mode == MODE_LIVE) {
      if (A[CTL + C_EMPTYT] < 0) {
        if ((hold && !prev) || cmd == 1) {
          A[CTL + C_MODE] = MODE_FADE_OUT;
          A[CTL + C_MT] = 0;
          A[CTL + C_PRESS] = 1;
        }
      } else {
        A[CTL + C_EMPTYT] += DT;
        A[CTL + C_PRESS] = 0;
        if (A[CTL + C_EMPTYT] >= 1.2) {
          A[CTL + C_MODE] = MODE_FADE_IN;
          A[CTL + C_MT] = 0;
        }
      }
      if (hold == false) {
        A[CTL + C_PRESS] = 0;
      }
    } else {
      stepFade(cfg, A, inp, ev);
    }
  }

  static void autoStep(
    CoinPileCollectConfig cfg,
    CoinPileCollectBuffer A,
    CoinPileCollectBuffer inp,
    CoinPileCollectBuffer ev,
  ) {
    final double t = clockOf(A);
    if (t < 0.62) {
      {
        for (double k = 0; k < 2; k += 1) {
          final double i = cfg.order[cfg.n - 1 - k];
          final double h = i * HS;
          final double w = t < 0.6
              ? 0.035 * exp(-t * 5.5) * sin(t * 24 + k * 1.7)
              : 0;
          A[i * STRIDE + AX] = cfg.heap[h + 3] + w;
          A[i * STRIDE + AY] = cfg.heap[h + 4] - w * 0.6;
        }
      }
    }
    scriptAt(t, inp, IN_HOLD);
    inp[IN_FINGER] = 0;
    engineStep(cfg, A, inp, ev);
  }

  static void replayTo(
    CoinPileCollectConfig cfg,
    CoinPileCollectBuffer A,
    CoinPileCollectBuffer inp,
    CoinPileCollectBuffer ev,
    double t,
    double total,
  ) {
    initState(cfg, A, total);
    {
      for (double q = 0; q < EVENT_SIZE; q += 1) {
        ev[q] = 0;
      }
    }
    final double steps = floor(max(0, min(t, LOOP)) / DT + 1e-6);
    {
      for (double s = 0; s < steps; s += 1) {
        autoStep(cfg, A, inp, ev);
      }
    }
  }

  static void resetInputs(CoinPileCollectBuffer inp) {
    {
      for (double q = 0; q < INPUT_SIZE; q += 1) {
        inp[q] = 0;
      }
    }
    inp[IN_FLICKT] = 99;
    inp[IN_FR] = 0;
    inp[IN_GX] = 0;
  }

  static final SAMPLE_R = CoinPileCollectBuffer(<double>[
    for (var q = 0; q < 15; q++) q == 0 ? 0 : (q < 7 ? .55 : .95),
  ]);
  static final SAMPLE_C = CoinPileCollectBuffer(<double>[
    for (var q = 0; q < 15; q++)
      q == 0 ? 1 : math.cos(q < 7 ? (q - 1) * 1.0471976 : (q - 7) * 0.7853982),
  ]);
  static final SAMPLE_S = CoinPileCollectBuffer(<double>[
    for (var q = 0; q < 15; q++)
      q == 0 ? 0 : math.sin(q < 7 ? (q - 1) * 1.0471976 : (q - 7) * 0.7853982),
  ]);

  static double hash32(double n) {
    var h = n.toInt() & 0xFFFFFFFF;
    h = ((h ^ (h >> 16)) * 0x45d9f3b) & 0xFFFFFFFF;
    h = ((h ^ (h >> 16)) * 0x45d9f3b) & 0xFFFFFFFF;
    h = h ^ (h >> 16);
    return h / 4294967296;
  }

  static double rnd(double seed, double i, double k) {
    final a = ((seed.toInt() & 0xFFFFFFFF) * 0x9e3779b1)
        .toUnsigned(32)
        .toSigned(32);
    final b = (((i + 1).toInt() & 0xFFFFFFFF) * 0x85ebca6b)
        .toUnsigned(32)
        .toSigned(32);
    final c = (((k + 1).toInt() & 0xFFFFFFFF) * 0xc2b2ae35)
        .toUnsigned(32)
        .toSigned(32);
    return hash32((a + b + c).toDouble());
  }

  static CoinPileCollectBuffer makeState() =>
      CoinPileCollectBuffer.count(STATE_SIZE);
}

abstract final class CpcVALVE {
  static const double rate = 20;
  static const double attack = 0.25;
  static const double release = 0.12;
  static const double throttleMin = 0.15;
  static const double throttleSlide = 120;
  static const double throttleLag = 0.08;
}

abstract final class CpcSCRIPT {
  static const double down1 = 0.5;
  static const double up1 = 1.55;
  static const double down2 = 1.75;
  static final CoinPileCollectBuffer slideOn = CoinPileCollectBuffer(<double>[
    1.75,
    1.95,
  ]);
  static final CoinPileCollectBuffer slideOff = CoinPileCollectBuffer(<double>[
    2.45,
    2.8,
  ]);
  static const double slideMax = 100;
  static const double end = 3.9;
}

abstract final class CpcEMPTY {
  static const double rainDelay = 0.6;
  static const double pillAlpha = 0.55;
}

abstract final class CpcRAIN {
  static const double stagger = 0.062;
  static const double gravity = 2400;
  static const double spawnY = 46;
  static const double spawnSpread = 80;
  static const double glide = 0.7;
  static const double glideStagger = 0.02;
  static const double bounce = 0.34;
  static const double bounceZ = 9;
}

abstract final class CpcXCOIN {
  static const double turn = 4.0;
  static const double kickDelay = 0.08;
  static const double kickTurns = 2;
  static const double kickLength = 0.6;
  static const double restWindow = 0.7;
  static const double tilt = 0.16;
}

abstract final class CpcPILL {
  static const double pressScale = 0.97;
  static const double bulge = 0.035;
  static const double lineMax = 0.6;
  static const double litTau = 0.14;
  static const double pressTau = 0.045;
  static const double alphaTau = 0.12;
}

abstract final class CpcPILLBulgeSpring {
  static const double response = 0.2;
  static const double zeta = 0.5;
}

abstract final class CpcROLL {
  static const double tau = 0.04;
}

abstract final class CpcGESTURE {
  static const double tapMax = 0.18;
  static const double fingerRadius = 22;
  static const double hitSlopPill = 8;
  static const double coinTick = 3;
  static const double hapticGap = 0.12;
  static const double impactMin = 200;
  static const double clickGap = 0.12;
  static const double tiltG = 0.25;
}

abstract final class CpcSPRINGSnap {
  static const double damping = 30.5;
  static const double stiffness = 322.3;
  static const double mass = 1;
}

abstract final class CpcSPRINGGlide {
  static const double damping = 22.1;
  static const double stiffness = 157.9;
  static const double mass = 1;
}

abstract final class CpcSPRINGPress {
  static const double damping = 18;
  static const double stiffness = 380;
  static const double mass = 1;
}
