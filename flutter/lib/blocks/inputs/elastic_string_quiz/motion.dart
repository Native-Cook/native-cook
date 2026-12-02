// dart format off
// ignore_for_file: non_constant_identifier_names, prefer_final_locals, unnecessary_parenthesis, curly_braces_in_flow_control_structures, constant_identifier_names, prefer_const_declarations, omit_local_variable_types, unnecessary_brace_in_string_interps

import 'dart:math' as math;

/*
 Elastic String Quiz — the event model and the twelve-second film, converted line by line from the
 Kotlin transcription (`ElasticStringQuizMotion.kt`, itself a port of the RN `esq-motion.ts`). Every
 distance is a reference point on the 402 × 874 canvas. The odd storage (doubles as indices) is kept
 behind `Vs`; do not tidy it, so the maths stays comparable with the sources.
 */

double min(num a, num b) => math.min(a, b).toDouble();
double max(num a, num b) => math.max(a, b).toDouble();
double abs(num a) => a.abs().toDouble();
double sqrt(num a) => math.sqrt(a);
double exp(num a) => math.exp(a);
double sin(num a) => math.sin(a);
double cos(num a) => math.cos(a);
double ln(num a) => math.log(a);
double floor(num a) => a.floorToDouble();
double hypot(num a, num b) => math.sqrt(a * a + b * b);
double tanh(num x) {
  if (x > 20) return 1;
  if (x < -20) return -1;
  final e = math.exp(2 * x);
  return (e - 1) / (e + 1);
}

extension EsqPow on double {
  double pow(num e) => math.pow(this, e).toDouble();
}

/// A list of doubles indexed by doubles, as the transcription stores everything.
class Vs {
  Vs(this.v);
  final List<double> v;
  double operator [](num i) => v[i.toInt()];
  void operator []=(num i, double x) => v[i.toInt()] = x;
  double get length => v.length.toDouble();
  void add(double x) => v.add(x);
  void addAll(Vs o) => v.addAll(o.v);
  Vs copy() => Vs(List.of(v));
  double get last => v.last;
  double? safe(num i) {
    final k = i.toInt();
    return k >= 0 && k < v.length ? v[k] : null;
  }
}

class Vec2 {
  Vec2({required this.x, required this.y});
  double x, y;
}

class RopePoints {
  RopePoints({required this.x, required this.y});
  Vs x, y;
}

double nonzero(double a, double b) => a != 0.0 ? a : b;

abstract final class G {
  static const hubX = 201.0, hubY = 300.0, shoulderY = 343.0, beadY = 640.0, wordY = 239.0;
  static const fieldX = 201.0, fieldY = 400.0, corner = 10.0;
  static final bx = Vs([81.0, 201.0, 321.0]);
}

abstract final class SpringPop {
  static const d = 19.0, k = 195.0;
}

abstract final class SpringSnap {
  static const d = 30.5, k = 322.3;
}

abstract final class SpringCord {
  static const d = 9.0, k = 420.0;
}

abstract final class TR {
  static final st = Vs([0.0, 0.06, 0.12]);
  static const d = 14.0, k = 180.0, squash = 0.26, ring = 0.5, rel = 0.62, nx = 0.7, out = 1.2;
  static const settle = 2.05, end = 2.2, over = 0.6, mask = 273.0, roll = 64.0;
}

abstract final class ElasticStringQuizMotion {
static final LREST = Vs([hypot(120.0, 43.0) + 297.0, 340.0, hypot(120.0, 43.0) + 297.0]);
static const PULSE_SPEED = 1400.0;
static const double LOOP = 12.0;
static const double NEG = -1000000.0;
static const double POS = 1000000.0;
static const double MAXL = 10.0;
static const double PULL = 120.0;
static const double ARM = 44.0;
static double seg(double t, double a, double b) {
return min(max((((t - a)) / ((b - a))),0.0),1.0);
}
static double clamp01(double v) {
return min(max(v,0.0),1.0);
}
static double mix(double a, double b, double k) {
return (a + (((b - a)) * k));
}
static double easeOut(double k) {
return (1.0 - ((((1.0 - k)) * ((1.0 - k))) * ((1.0 - k))));
}
static double easeIn(double k) {
return ((k * k) * k);
}
static double easeInOut(double k) {
return (((k < 0.5)) ? (((4.0 * k) * k) * k) : (1.0 - ((((-2.0 * k) + 2.0)).pow(3.0) / 2.0)));
}
static double springAt(double t, double from, double to, double v0, double d, double k) {
if((t <= 0.0)) {
return from;
}
double x0 = (from - to);
double w0 = sqrt(k);
double z = (d / ((2.0 * w0)));
if((z < 1.0)) {
double wd = (w0 * sqrt((1.0 - (z * z))));
double e = exp(((-z * w0) * t));
return (to + (e * (((x0 * cos((wd * t))) + (((((v0 + ((z * w0) * x0))) / wd)) * sin((wd * t)))))));
}
double s = sqrt(max(((z * z) - 1.0),0.000001));
double r1 = (-w0 * ((z - s)));
double r2 = (-w0 * ((z + s)));
double c2 = (((v0 - (r1 * x0))) / ((r2 - r1)));
double c1 = (x0 - c2);
return ((to + (c1 * exp((r1 * t)))) + (c2 * exp((r2 * t))));
}
static final double CROSS = () {
double lo = 0.0;
double hi = 0.6;
{
double n = 0.0;
while((n < 40.0)) {
try {
double mid = (((lo + hi)) / 2.0);
if((springAt(mid,1.0,0.0,0.0,TR.d,TR.k) > 0.0)) {
lo = mid;
} else {
hi = mid;
}
} finally { n += 1.0; }
}
}
return hi;
}();
static final double U_SQ = (TR.st[2.0] + CROSS);
static double endAt(double u, double i, double recap) {
double q = (u - TR.st[i]);
if((u < TR.out)) {
if(((recap == 1.0) || (q >= CROSS))) {
return 0.0;
}
return (((q <= 0.0)) ? 1.0 : max(springAt(q,1.0,0.0,0.0,TR.d,TR.k),0.0));
}
double r = ((u - TR.out) - TR.st[i]);
return (((r <= 0.0)) ? 0.0 : springAt(r,0.0,1.0,0.0,TR.d,TR.k));
}
static double squashAt(double u) {
double q = (((u - U_SQ)) / TR.squash);
if(((q <= 0.0) || (q >= 1.0))) {
return 1.0;
}
if((q < 0.4)) {
return mix(1.0,1.18,easeOut((q / 0.4)));
}
if((q < 0.75)) {
return mix(1.18,0.92,easeInOut((((q - 0.4)) / 0.35)));
}
return mix(0.92,1.0,easeInOut((((q - 0.75)) / 0.25)));
}
static double elastic(double dy) {
if((dy >= 0.0)) {
return (dy / ((1.0 + (dy / 160.0))));
}
return (-8.0 * ((1.0 - exp((dy / 30.0)))));
}
static double elasticInv(double s) {
if((s >= 0.0)) {
return (((160.0 * min(s,150.0))) / ((160.0 - min(s,150.0))));
}
return (30.0 * ln(max((1.0 + (s / 8.0)),0.01)));
}
static double elasticSlope(double dy) {
if((dy < 0.0)) {
return 0.2;
}
double q = (1.0 + (dy / 160.0));
return (1.0 / ((q * q)));
}
static final double dg = hypot((G.bx[2.0] - G.hubX),(G.shoulderY - G.hubY));
static final Vs DIRX = Vs([(((G.bx[0.0] - G.hubX)) / dg),0.0,(((G.bx[2.0] - G.hubX)) / dg)]);
static final Vs DIRY = Vs([(((G.shoulderY - G.hubY)) / dg),1.0,(((G.shoulderY - G.hubY)) / dg)]);
static final double VERT = (G.beadY - G.shoulderY);
static Ev initEv(double score, [double rm = 0.0]) {
Vs n3(double v) { return Vs([v,v,v]); }
return Ev(rm: rm,held: n3(0.0),hs: n3(0.0),hb: n3(0.0),relT: n3(NEG),relS: n3(0.0),relV: n3(0.0),relB: n3(0.0),tapT: n3(NEG),tapS0: n3(0.0),haloOn: n3(POS),haloOff: n3(NEG),pulseT: n3(NEG),pulseK: n3(0.0),pend: n3(0.0),snapT: n3(POS),snapS: n3(0.0),snapB: n3(0.0),dimT: n3(NEG),pl: Vs([0.0,0.0,0.0,NEG,1.0,0.0,0.0,0.0,NEG,1.0,0.0,0.0,0.0,NEG,1.0,0.0,0.0,0.0,NEG,1.0,0.0,0.0,0.0,NEG,1.0,0.0,0.0,0.0,NEG,1.0,0.0,0.0,0.0,NEG,1.0,0.0,0.0,0.0,NEG,1.0,0.0,0.0,0.0,NEG,1.0]),pi: n3(0.0),pop: Vs([NEG,NEG,NEG,NEG]),popI: 0.0,rejT: NEG,wA: 0.0,swT: NEG,wB: 0.0,nxT: NEG,shownT: NEG,sF: score,sTo: score,sT0: NEG,sDur: 0.0,bonusT: NEG,transT: NEG,trRecap: 0.0,trAt: POS,recapT: POS,recapOffT: NEG);
}
static Ev cloneEv(Ev e) {
return Ev(rm: e.rm,held: e.held.copy(),hs: e.hs.copy(),hb: e.hb.copy(),relT: e.relT.copy(),relS: e.relS.copy(),relV: e.relV.copy(),relB: e.relB.copy(),tapT: e.tapT.copy(),tapS0: e.tapS0.copy(),haloOn: e.haloOn.copy(),haloOff: e.haloOff.copy(),pulseT: e.pulseT.copy(),pulseK: e.pulseK.copy(),pend: e.pend.copy(),snapT: e.snapT.copy(),snapS: e.snapS.copy(),snapB: e.snapB.copy(),dimT: e.dimT.copy(),pl: e.pl.copy(),pi: e.pi.copy(),pop: e.pop.copy(),popI: e.popI,rejT: e.rejT,wA: e.wA,swT: e.swT,wB: e.wB,nxT: e.nxT,shownT: e.shownT,sF: e.sF,sTo: e.sTo,sT0: e.sT0,sDur: e.sDur,bonusT: e.bonusT,transT: e.transT,trRecap: e.trRecap,trAt: e.trAt,recapT: e.recapT,recapOffT: e.recapOffT);
}
static double sAt(Ev e, double i, double t) {
if((e.held[i] == 1.0)) {
return e.hs[i];
}
if(((e.tapT[i] > (NEG / 2.0)) && (t >= e.tapT[i]))) {
return mix(e.tapS0[i],52.0,easeInOut(seg(t,e.tapT[i],(e.tapT[i] + 0.14))));
}
double q = (t - e.relT[i]);
if(((q < 0.0) || (q > 3.0))) {
return 0.0;
}
double raw = springAt(q,e.relS[i],0.0,e.relV[i],SpringCord.d,SpringCord.k);
return (((raw < 0.0)) ? (-18.0 * tanh((-raw / 18.0))) : raw);
}
static double bendAt(Ev e, double i, double t) {
if((e.held[i] == 1.0)) {
return e.hb[i];
}
double q = (t - e.relT[i]);
if(((q < 0.0) || (q > 3.0))) {
return 0.0;
}
return springAt(q,e.relB[i],0.0,0.0,SpringCord.d,SpringCord.k);
}
static double haloAt(Ev e, double i, double t) {
double on = (((t >= e.haloOn[i])) ? easeOut(seg(t,e.haloOn[i],(e.haloOn[i] + ((((e.rm == 1.0)) ? 0.2 : 0.1))))) : 0.0);
double off = ((((e.haloOff[i] > e.haloOn[i]) && (t >= e.haloOff[i]))) ? (1.0 - easeOut(seg(t,e.haloOff[i],(e.haloOff[i] + 0.3)))) : 1.0);
return (on * off);
}
static double haloLevel(Ev e, double i, double t) => haloAt(e, i, t);
static void addPluck(Ev e, double i, double a1, double a2, double a3, double t0, double tau) {
double slot = e.pi[i];
double b = ((((i * 3.0) + slot)) * 5.0);
e.pl[b] = a1;
e.pl[(b + 1.0)] = a2;
e.pl[(b + 2.0)] = a3;
e.pl[(b + 3.0)] = t0;
e.pl[(b + 4.0)] = tau;
e.pi[i] = (((slot + 1.0)) % 3.0);
}
static void releaseCord(Ev e, double i, double t, double s, double v, double b) {
e.held[i] = 0.0;
e.tapT[i] = NEG;
e.relT[i] = t;
e.relS[i] = s;
e.relV[i] = v;
e.relB[i] = b;
}
static void firePulse(Ev e, double i, double t, double kind) {
e.pulseT[i] = t;
e.pulseK[i] = kind;
e.pend[i] = (((kind == 1.0)) ? 1.0 : 0.0);
}
static void pushPop(Ev e, double t0, double t1) {
double s = e.popI;
e.pop[(s * 2.0)] = t0;
e.pop[((s * 2.0) + 1.0)] = t1;
e.popI = (1.0 - s);
}
static double wordAt(Ev e, double t) {
return (((t >= e.nxT)) ? e.wB : e.wA);
}
static void arrive(Ev e, double i, double ta, bool correct, Script sc, double mode) {
double cur = wordAt(e,ta);
e.pend[i] = 0.0;
bool rm = (e.rm == 1.0);
if(correct) {
bool last = ((mode == 1.0) || (cur >= (sc.n - 1.0)));
bool quick = ((ta - e.shownT) < 4.5);
e.wA = cur;
e.swT = (ta + (((rm) ? 0.0 : 0.07)));
e.sF = e.sTo;
e.sTo = ((e.sF + 250.0) + (((quick) ? 15.0 : 0.0)));
e.sT0 = (ta + 0.07);
e.sDur = ((rm) ? 0.0 : 0.6);
if(quick) {
e.bonusT = (ta + 0.17);
}
e.haloOff[i] = (ta + (((rm) ? 0.6 : 0.1)));
double t1 = (ta + 0.82);
if((mode == 1.0)) {
e.trAt = (ta + 0.53);
t1 = e.trAt;
e.nxT = POS;
} else {
if(last) {
e.recapT = (ta + 0.9);
e.nxT = POS;
} else {
e.wB = (cur + 1.0);
e.nxT = (ta + (((rm) ? 0.2 : 0.82)));
e.shownT = e.nxT;
}
}
if(!rm) {
pushPop(e,ta,t1);
}
} else {
if(rm) {
e.dimT[i] = ta;
e.haloOff[i] = (ta + 0.3);
} else {
e.rejT = ta;
double st = (ta + 0.05);
e.snapT[i] = st;
e.snapS[i] = sAt(e,i,st);
e.snapB[i] = bendAt(e,i,st);
e.haloOff[i] = ta;
{
double j = 0.0;
while((j < 3.0)) {
try {
if((j != i)) {
addPluck(e,j,3.0,0.0,-0.33,st,0.25);
}
} finally { j += 1.0; }
}
}
}
}
}
static void startTransition(Ev e, double T0, Script sc, double fromRecap) {
e.transT = T0;
e.trRecap = fromRecap;
e.trAt = POS;
if((e.rm != 1.0)) {
double li = ((e.popI.toInt() ^ 1).toDouble());
if(((e.pop[(li * 2.0)] > (NEG / 2.0)) && (abs((e.pop[((li * 2.0) + 1.0)] - T0)) < 1e-9))) {
e.pop[((li * 2.0) + 1.0)] = (T0 + TR.rel);
} else {
pushPop(e,T0,(T0 + TR.rel));
}
}
double cur = wordAt(e,T0);
e.wA = cur;
if(!(((e.swT >= e.shownT) && (e.swT <= (T0 + 0.01))))) {
e.swT = T0;
}
e.wB = 0.0;
e.nxT = (T0 + TR.nx);
e.shownT = e.nxT;
e.sF = e.sTo;
e.sTo = sc.score;
e.sT0 = (T0 + 0.3);
e.sDur = 0.0;
e.bonusT = NEG;
{
double i = 0.0;
while((i < 3.0)) {
try {
e.held[i] = 0.0;
e.tapT[i] = NEG;
if(((e.haloOn[i] < T0) && (e.haloOff[i] < e.haloOn[i]))) {
e.haloOff[i] = T0;
}
} finally { i += 1.0; }
}
}
}
static void pull(Ev e, double i, double t, double a, double b, double rel, double to) {
if(((t >= a) && (t < rel))) {
e.held[i] = 1.0;
e.hs[i] = (to * easeInOut(seg(t,a,b)));
}
if((t >= rel)) {
releaseCord(e,i,rel,to,0.0,0.0);
firePulse(e,i,rel,1.0);
}
}
static Ev autoEventsAt(double t, Script sc) {
Ev e = initEv(sc.score);
e.shownT = -1.1;
double A = sc.cA;
double B = sc.cB;
double Wc = sc.cW;
if((t >= 0.5)) {
e.haloOn[A] = 0.5;
}
pull(e,A,t,0.6,1.5,1.7,PULL);
double a1 = (1.7 + (LREST[A] / PULSE_SPEED));
if((t >= a1)) {
arrive(e,A,a1,true,sc,0.0);
}
if((t >= 3.8)) {
e.haloOn[Wc] = 3.8;
e.haloOff[Wc] = NEG;
}
pull(e,Wc,t,3.9,4.8,4.8,PULL);
double a2 = (4.8 + (LREST[Wc] / PULSE_SPEED));
if((t >= a2)) {
arrive(e,Wc,a2,false,sc,0.0);
}
if((t >= 6.8)) {
addPluck(e,0.0,7.0,2.5,1.0,6.8,0.9);
}
if((t >= 6.95)) {
addPluck(e,1.0,7.0,2.5,1.0,6.95,0.9);
}
if((t >= 7.1)) {
addPluck(e,2.0,7.0,2.5,1.0,7.1,0.9);
}
if((t >= 7.9)) {
e.haloOn[B] = 7.9;
e.haloOff[B] = NEG;
}
pull(e,B,t,8.0,8.7,8.7,PULL);
double a3 = (8.7 + (LREST[B] / PULSE_SPEED));
if((t >= a3)) {
arrive(e,B,a3,true,sc,1.0);
}
if((t >= e.trAt)) {
startTransition(e,e.trAt,sc,0.0);
}
return e;
}
static final double BIG_POP = 25.5;
static Frame compose(Ev e, double t, Script sc) {
bool rm = (e.rm == 1.0);
Vs s = Vs([0.0,0.0,0.0]);
Vs bend = Vs([0.0,0.0,0.0]);
{
double i = 0.0;
while((i < 3.0)) {
try {
s[i] = sAt(e,i,t);
bend[i] = bendAt(e,i,t);
} finally { i += 1.0; }
}
}
double hx = G.hubX;
double hy = G.hubY;
{
double i = 0.0;
while((i < 3.0)) {
try {
double p = (max(s[i],0.0) * 0.06);
hx += (p * DIRX[i]);
hy += (p * DIRY[i]);
} finally { i += 1.0; }
}
}
if(((t >= e.rejT) && (t < (e.rejT + 0.24)))) {
double k = (((t - e.rejT)) / 0.24);
hx += (((4.0 * sin((((2.0 * math.pi) * 25.0) * ((t - e.rejT))))) * ((1.0 - k))) * ((1.0 - k)));
}
Vs bx = Vs([0.0,0.0,0.0]);
Vs by = Vs([0.0,0.0,0.0]);
Vs beadSc = Vs([1.0,1.0,1.0]);
Vs beadA = Vs([1.0,1.0,1.0]);
Vs halo = Vs([0.0,0.0,0.0]);
Vs labelA = Vs([1.0,1.0,1.0]);
Vs labelSc = Vs([1.0,1.0,1.0]);
Vs labelDy = Vs([0.0,0.0,0.0]);
Vs labelBlur = Vs([0.0,0.0,0.0]);
Vs heat = Vs([0.0,0.0,0.0]);
Vs heatHot = Vs([0.0,0.0,0.0]);
Vs width = Vs([2.0,2.0,2.0]);
Vs pulseFrac = Vs([-1.0,-1.0,-1.0]);
Vs pulseAmp = Vs([0.0,0.0,0.0]);
Vs pulseK = Vs([0.0,0.0,0.0]);
Vs draw = Vs([1.0,1.0,1.0]);
Vs cordA = Vs([1.0,1.0,1.0]);
Vs bodyW = Vs([8.0,8.0,8.0]);
Vs ropeTau = Vs([-1.0,-1.0,-1.0]);
{
double i = 0.0;
while((i < 3.0)) {
try {
double slack = 0.0;
{
double j = 0.0;
while((j < 3.0)) {
try {
if((j != i)) {
slack += (0.02 * max(s[j],0.0));
}
} finally { j += 1.0; }
}
}
bx[i] = (G.bx[i] + bend[i]);
by[i] = ((G.beadY + s[i]) - slack);
halo[i] = haloAt(e,i,t);
if(((rm && (t >= e.dimT[i])) && (t < (e.dimT[i] + 0.7)))) {
beadA[i] = (1.0 - (0.6 * sin((math.pi * seg(t,e.dimT[i],(e.dimT[i] + 0.7))))));
}
double q = (t - e.relT[i]);
if(((e.held[i] == 1.0) || (((e.tapT[i] > (NEG / 2.0)) && (t >= e.tapT[i]))))) {
labelDy[i] = (0.85 * s[i]);
} else {
if(((q >= 0.0) && (q < 3.0))) {
labelDy[i] = (0.85 * springAt(q,e.relS[i],0.0,e.relV[i],SpringSnap.d,SpringSnap.k));
}
}
double sp = max(s[i],0.0);
heat[i] = clamp01((sp / PULL));
if(rm) {
heat[i] = max(heat[i],(0.55 * halo[i]));
}
{
double slot = 0.0;
while((slot < 3.0)) {
try {
double b = ((((i * 3.0) + slot)) * 5.0);
double q = (t - e.pl[(b + 3.0)]);
if(((q >= 0.0) && (q < 4.0))) {
heat[i] = max(heat[i],((0.7 * clamp01((abs(e.pl[b]) / 7.0))) * exp((-q / e.pl[(b + 4.0)]))));
}
} finally { slot += 1.0; }
}
}
heatHot[i] = heat[i];
width[i] = 2.0;
if(((e.pulseK[i] > 0.0) && (t >= e.pulseT[i]))) {
double dist = (((t - e.pulseT[i])) * PULSE_SPEED);
double hr = clamp01((e.relS[i] / PULL));
if(((e.pulseK[i] == 1.0) && (dist < LREST[i]))) {
pulseFrac[i] = (dist / LREST[i]);
pulseAmp[i] = seg(dist,0.0,18.0);
pulseK[i] = 1.0;
heatHot[i] = max(heat[i],(hr * ((1.0 - (0.25 * pulseFrac[i])))));
} else {
if((e.pulseK[i] == 2.0)) {
double lv = (((i == 1.0)) ? (0.55 * LREST[1.0]) : VERT);
if((dist < lv)) {
pulseFrac[i] = (dist / LREST[i]);
pulseAmp[i] = ((0.6 * ((1.0 - (dist / lv)))) * seg(dist,0.0,18.0));
pulseK[i] = 2.0;
heatHot[i] = max(heat[i],((hr * 0.5) * ((1.0 - (dist / lv)))));
}
}
}
}
if((t >= e.snapT[i])) {
double qs = (t - e.snapT[i]);
pulseFrac[i] = -1.0;
if((qs < 0.725)) {
ropeTau[i] = qs;
labelA[i] = (1.0 - seg(qs,0.0,0.42));
halo[i] = 0.0;
} else {
draw[i] = easeOut(seg(qs,0.72,1.07));
beadSc[i] = (((qs < 1.07)) ? 0.0 : max(0.0,springAt((qs - 1.07),0.0,1.0,0.0,SpringPop.d,SpringPop.k)));
labelA[i] = 1.0;
labelSc[i] = (((qs < 1.13)) ? 0.0 : max(0.0,springAt((qs - 1.13),0.0,1.0,0.0,SpringPop.d,SpringPop.k)));
labelDy[i] = 0.0;
}
}
} finally { i += 1.0; }
}
}
double fx = G.fieldX;
double fy = G.fieldY;
double gain = 1.0;
double best = -1.0;
double bs = 0.0;
{
double i = 0.0;
while((i < 3.0)) {
try {
if((s[i] > bs)) {
bs = s[i];
best = i;
}
} finally { i += 1.0; }
}
}
if((best >= 0.0)) {
double k = min((bs / PULL),1.0);
fx += ((0.45 * k) * ((bx[best] - G.fieldX)));
fy += ((0.45 * k) * ((by[best] - G.fieldY)));
gain += (0.35 * k);
}
double ballR = 2.5;
double arcA = 0.0;
double arcSweep = 0.0;
double arcRot = 0.0;
double latest = NEG;
double shockR = 0.0;
double shockA = 0.0;
{
double p = 0.0;
while((p < 2.0)) {
try {
double t0 = e.pop[(p * 2.0)];
double t1 = e.pop[((p * 2.0) + 1.0)];
if(((t0 < (NEG / 2.0)) || (t < t0))) {
continue;
}
double g = springAt((t - t0),0.0,1.0,0.0,SpringPop.d,SpringPop.k);
if((t >= t1)) {
g *= springAt((t - t1),1.0,0.0,0.0,SpringSnap.d,SpringSnap.k);
}
ballR += (BIG_POP * max(g,0.0));
gain += (0.2 * ((1.0 - easeOut(seg(t,t0,(t0 + 0.4))))));
if((t0 > latest)) {
latest = t0;
arcSweep = easeOut(seg(t,t0,(t0 + 0.2)));
arcA = (arcSweep * ((1.0 - seg(t,t1,(t1 + 0.2)))));
arcRot = (((t - t0)) * math.pi);
}
} finally { p += 1.0; }
}
}
double arrival = max(latest,e.rejT);
if(((!rm && (t >= arrival)) && (t < (arrival + 0.32)))) {
double q = seg(t,arrival,(arrival + 0.32));
shockR = (40.0 * easeOut(q));
shockA = ((0.85 * ((1.0 - q))) * ((1.0 - q)));
}
if(!rm) {
double life = (seg(t,0.0,0.25) * ((1.0 - seg(t,11.55,11.95))));
gain += ((0.025 * sin((((2.0 * math.pi) * t) / 3.0))) * life);
fy += ((3.0 * sin((((2.0 * math.pi) * t) / 4.0))) * life);
}
double cool = 0.0;
if((t >= e.rejT)) {
cool = (seg(t,e.rejT,(e.rejT + 0.12)) * ((1.0 - easeInOut(seg(t,(e.rejT + 0.77),(e.rejT + 1.27))))));
}
gain -= (0.15 * cool);
bool showB = (t >= e.nxT);
double w = ((showB) ? e.wB : e.wA);
double n = (sc.lens.safe(w) ?? 0.0);
double stg = (((n >= 6.0)) ? 0.06 : 0.07);
bool rollIn = (((!rm && showB) && (e.transT > (NEG / 2.0))) && (e.nxT == (e.transT + TR.nx)));
Vs lx = Vs([]);
Vs ly = Vs([]);
Vs ls = Vs([]);
Vs la = Vs([]);
{
double k = 0.0;
while((k < MAXL)) {
try {
double x = 0.0;
double y = 0.0;
double sc1 = 1.0;
double a = (((k < n)) ? 1.0 : 0.0);
double cx = (sc.cx.safe(((w * MAXL) + k)) ?? G.hubX);
if((((k < n) && !showB) && (t >= e.swT))) {
if(rm) {
a = (1.0 - seg(t,e.swT,(e.swT + 0.2)));
} else {
double land = (e.swT + (stg * k));
double p = easeIn(seg(t,land,(land + 0.26)));
y = (38.0 * p);
x = ((((G.hubX - cx)) * 0.55) * p);
sc1 = (1.0 - (0.7 * p));
a = (1.0 - seg(p,0.45,1.0));
if(((t >= (land + 0.26)) && (t < (land + 1.6)))) {
ballR += max(0.0,springAt(((t - land) - 0.26),0.0,0.0,52.0,SpringPop.d,SpringPop.k));
}
}
} else {
if((((k < n) && showB) && (t < (e.nxT + 2.0)))) {
if(rm) {
a = seg(t,e.nxT,(e.nxT + 0.2));
} else {
if(rollIn) {
double tk = ((t - e.nxT) - (0.05 * k));
double pr = (((tk <= 0.0)) ? 0.0 : (((tk > 0.9)) ? 1.0 : mix(springAt(tk,0.0,1.0,0.0,SpringPop.d,SpringPop.k),1.0,easeOut(seg(tk,0.6,0.9)))));
y = (TR.roll * ((1.0 - pr)));
} else {
double tk = ((t - e.nxT) - (0.05 * k));
double pr = (((tk <= 0.0)) ? 0.0 : (((tk > 0.72)) ? 1.0 : mix(springAt(tk,0.0,1.0,0.0,SpringPop.d,SpringPop.k),1.0,easeOut(seg(tk,0.5,0.72)))));
y = (((G.hubY - G.wordY)) * ((1.0 - pr)));
x = (((G.hubX - cx)) * ((1.0 - pr)));
sc1 = pr;
a = (((tk > 0.0)) ? 1.0 : 0.0);
}
}
}
}
lx.add(x);
ly.add(y);
ls.add(sc1);
la.add(a);
} finally { k += 1.0; }
}
}
double bonusA = (((t >= e.bonusT)) ? ((0.7 * seg(t,e.bonusT,(e.bonusT + 0.2))) * ((1.0 - seg(t,(e.bonusT + 1.0),(e.bonusT + 1.2))))) : 0.0);
double hudA = 1.0;
double recapA = (((t >= e.recapT)) ? easeOut(seg(t,e.recapT,(e.recapT + 0.3))) : 0.0);
if(((e.recapOffT > e.recapT) && (t >= e.recapOffT))) {
recapA *= (1.0 - seg(t,e.recapOffT,(e.recapOffT + 0.25)));
}
double treeA = (1.0 - recapA);
{
double i = 0.0;
while((i < 3.0)) {
try {
cordA[i] *= treeA;
beadA[i] *= treeA;
labelA[i] *= treeA;
} finally { i += 1.0; }
}
}
double mode = 0.0;
double tip = 0.0;
double waveFrom = NEG;
double u = (t - e.transT);
if((((u >= 0.0) && (u < TR.end)) && !rm)) {
mode = 6.0;
tip = 1.0;
waveFrom = ((e.transT + TR.out) - 0.1);
double rec = e.trRecap;
double fin = easeOut(seg(u,TR.settle,(TR.end - 0.05)));
{
double i = 0.0;
while((i < 3.0)) {
try {
double raw = mix(endAt(u,i,rec),1.0,fin);
double v = clamp01(((abs((mix(endAt((u + 0.01),i,rec),1.0,fin) - mix(endAt((u - 0.01),i,rec),1.0,fin))) / 0.02) / 7.0));
double over = (max((raw - 1.0),0.0) * TR.over);
double p = min(raw,1.0);
draw[i] = p;
by[i] += (over * LREST[i]);
beadSc[i] = (((p <= 0.0005)) ? 0.0 : mix(0.25,1.0,easeOut(seg(p,0.04,0.35))));
labelSc[i] = easeOut(seg(p,0.0,0.6));
labelA[i] = treeA;
labelDy[i] = 0.0;
labelBlur[i] = 0.0;
bodyW[i] = mix(8.0,3.5,easeOut(v));
heat[i] = max((heat[i] * ((1.0 - seg(u,0.0,0.2)))),(0.55 * v));
heatHot[i] = heat[i];
pulseFrac[i] = -1.0;
halo[i] *= (1.0 - seg(u,0.0,0.15));
} finally { i += 1.0; }
}
}
ballR *= squashAt(u);
double qr = seg(u,U_SQ,(U_SQ + TR.ring));
if(((u >= U_SQ) && (qr < 1.0))) {
shockR = mix(20.0,60.0,easeOut(qr));
shockA = (0.35 * ((1.0 - qr)));
gain += (0.14 * sin((math.pi * seg(u,U_SQ,(U_SQ + 0.5)))));
} else {
shockR = 0.0;
shockA = 0.0;
}
} else {
if(((e.transT > (NEG / 2.0)) && (u >= TR.end))) {
waveFrom = ((e.transT + TR.out) - 0.1);
}
}
double roll = ((((((!rm && showB) && (e.transT > (NEG / 2.0))) && (e.nxT == (e.transT + TR.nx))) && (t < (e.nxT + 1.3)))) ? 1.0 : 0.0);
return Frame(t: t,e: e,s: s,bend: bend,hx: hx,hy: hy,bx: bx,by: by,beadSc: beadSc,beadA: beadA,tip: tip,halo: halo,labelA: labelA,labelSc: labelSc,labelDy: labelDy,labelBlur: labelBlur,heat: heat,heatHot: heatHot,width: width,pulseFrac: pulseFrac,pulseAmp: pulseAmp,pulseK: pulseK,draw: draw,cordA: cordA,bodyW: bodyW,ropeTau: ropeTau,mode: mode,u: u,ballR: ballR,arcA: arcA,arcSweep: arcSweep,arcRot: arcRot,hubA: treeA,shockR: shockR,shockA: shockA,fx: fx,fy: fy,gain: gain,cool: cool,w: w,lx: lx,ly: ly,ls: ls,la: la,sF: e.sF,sTo: e.sTo,sT0: e.sT0,sDur: e.sDur,bonusA: (bonusA * hudA),hudA: hudA,scoreA: (hudA * ((1.0 - recapA))),roll: roll,recapA: recapA,waveFrom: waveFrom);
}
static Frame frameAt(double tIn, Script sc) {
double t = (((((tIn % LOOP)) + LOOP)) % LOOP);
return compose(autoEventsAt(t,sc),t,sc);
}
static double waveAt(Vs pl, double i, double u, double t, double from) {
double x = 0.0;
if((pl.length < 45.0)) {
return 0.0;
}
{
double slot = 0.0;
while((slot < 3.0)) {
try {
double b = ((((i * 3.0) + slot)) * 5.0);
double t0 = pl[(b + 3.0)];
if(((t0 < from) || (t < t0))) {
continue;
}
double q = (t - t0);
if((q > 6.0)) {
continue;
}
double env = exp((-q / pl[(b + 4.0)]));
double w = (((2.0 * math.pi) * 7.0) * q);
x += (env * (((((pl[b] * sin((math.pi * u))) * sin(w)) + ((pl[(b + 1.0)] * sin(((2.0 * math.pi) * u))) * sin((2.0 * w)))) + ((pl[(b + 2.0)] * sin(((3.0 * math.pi) * u))) * sin((3.0 * w))))));
} finally { slot += 1.0; }
}
}
return x;
}
static Pts cordPoints(double i, double hx, double hy, double beadY, double bend, Vs pl, double t, double from) {
Vs xs = Vs([]);
Vs ys = Vs([]);
double vx = G.bx[i];
double vTop = hy;
if((i != 1.0)) {
double dx = (vx - hx);
double dy = (G.shoulderY - hy);
double len = hypot(dx,dy);
double R = G.corner;
double cx0 = (vx - (((dx / len)) * R));
double cy0 = (G.shoulderY - (((dy / len)) * R));
double ND = 9.0;
{
double k = 0.0;
while((k < ND)) {
try {
double q = (k / ND);
xs.add((hx + (((cx0 - hx)) * q)));
ys.add((hy + (((cy0 - hy)) * q)));
} finally { k += 1.0; }
}
}
double NC = 6.0;
{
double k = 0.0;
while((k <= NC)) {
try {
double q = (k / NC);
double a = (((1.0 - q)) * ((1.0 - q)));
double b = ((2.0 * q) * ((1.0 - q)));
double c = (q * q);
xs.add((((a * cx0) + (b * vx)) + (c * vx)));
ys.add((((a * cy0) + (b * G.shoulderY)) + (c * ((G.shoulderY + R)))));
} finally { k += 1.0; }
}
}
vTop = (G.shoulderY + R);
} else {
xs.add(hx);
ys.add(hy);
}
double NV = (((i == 1.0)) ? 68.0 : 60.0);
double vlen = (beadY - vTop);
{
double k = 1.0;
while((k <= NV)) {
try {
double u = (k / NV);
double x = (((i == 1.0)) ? (hx + (((vx - hx)) * u)) : vx);
x += ((((bend * u) * u) * u) + waveAt(pl,i,u,t,from));
xs.add(x);
ys.add((vTop + (vlen * u)));
} finally { k += 1.0; }
}
}
Vs ss = Vs([0.0]);
{
double k = 1.0;
while((k < xs.length)) {
try {
ss.add((ss[(k - 1.0)] + hypot((xs[k] - xs[(k - 1.0)]),(ys[k] - ys[(k - 1.0)]))));
} finally { k += 1.0; }
}
}
return Pts(x: xs,y: ys,s: ss,total: ss[(ss.length - 1.0)]);
}
static void addBump(Pts p, double pos, double amp) {
if((amp <= 0.0)) {
return;
}
double n = p.x.length;
Vs nx = Vs([]);
Vs ny = Vs([]);
{
double k = 0.0;
while((k < n)) {
try {
double a = max((k - 1.0),0.0);
double b = min((k + 1.0),(n - 1.0));
double tx = (p.x[b] - p.x[a]);
double ty = (p.y[b] - p.y[a]);
double l = nonzero(hypot(tx,ty),1.0);
nx.add((-ty / l));
ny.add((tx / l));
} finally { k += 1.0; }
}
}
{
double k = 0.0;
while((k < n)) {
try {
double d = (((p.s[k] - pos)) / 12.0);
if(((d > 4.0) || (d < -4.0))) {
continue;
}
double g = ((exp((-d * d)) * 12.0) * amp);
p.x[k] += (nx[k] * g);
p.y[k] += (ny[k] * g);
} finally { k += 1.0; }
}
}
}
static Vec2 pointAt(Pts p, double a) {
double n = p.x.length;
if((a <= 0.0)) {
return Vec2(x: p.x[0.0],y: p.y[0.0]);
}
{
double k = 1.0;
while((k < n)) {
try {
if((p.s[k] >= a)) {
double q = (((a - p.s[(k - 1.0)])) / max((p.s[k] - p.s[(k - 1.0)]),0.000001));
return Vec2(x: mix(p.x[(k - 1.0)],p.x[k],q),y: mix(p.y[(k - 1.0)],p.y[k],q));
}
} finally { k += 1.0; }
}
}
return Vec2(x: p.x[(n - 1.0)],y: p.y[(n - 1.0)]);
}
static final double ROPE_N = 12.0;
static final double ROPE_STEPS = 87.0;
static final double GRAV = 2400.0;
static Vs bakeRope(double i) {
Pts p = cordPoints(i,G.hubX,G.hubY,G.beadY,0.0,Vs([]),0.0,POS);
Vs px = Vs([]);
Vs py = Vs([]);
{
double k = 0.0;
while((k < ROPE_N)) {
try {
Vec2 q = pointAt(p,(((p.total * k)) / ((ROPE_N - 1.0))));
px.add(q.x);
py.add(q.y);
} finally { k += 1.0; }
}
}
double rest = (p.total / ((ROPE_N - 1.0)));
double dt = (1.0 / 120.0);
Vs ox = Vs([]);
Vs oy = Vs([]);
{
double k = 0.0;
while((k < ROPE_N)) {
try {
double a = max((k - 1.0),0.0);
double b = min((k + 1.0),(ROPE_N - 1.0));
double tx = (px[b] - px[a]);
double ty = (py[b] - py[a]);
double l = nonzero(hypot(tx,ty),1.0);
double v = (760.0 * ((1.0 - (k / ((ROPE_N - 1.0))))));
ox.add((px[k] - ((((tx / l)) * v) * dt)));
oy.add((py[k] - ((((ty / l)) * v) * dt)));
} finally { k += 1.0; }
}
}
Vs out = Vs([]);
void save() {
{
double k = 0.0;
while((k < ROPE_N)) {
try {
out.addAll(Vs([px[k],py[k]]));
} finally { k += 1.0; }
}
}
}
save();
double bx0 = px[(ROPE_N - 1.0)];
double by0 = py[(ROPE_N - 1.0)];
{
double step = 1.0;
while((step <= ROPE_STEPS)) {
try {
double tt = (step * dt);
{
double k = 0.0;
while((k < (ROPE_N - 1.0))) {
try {
double vx = (((px[k] - ox[k])) * 0.996);
double vy = (((py[k] - oy[k])) * 0.996);
ox[k] = px[k];
oy[k] = py[k];
px[k] += vx;
py[k] += (vy + ((GRAV * dt) * dt));
} finally { k += 1.0; }
}
}
px[(ROPE_N - 1.0)] = bx0;
py[(ROPE_N - 1.0)] = (by0 + (((0.5 * GRAV) * tt) * tt));
ox[(ROPE_N - 1.0)] = px[(ROPE_N - 1.0)];
oy[(ROPE_N - 1.0)] = py[(ROPE_N - 1.0)];
{
double it = 0.0;
while((it < 4.0)) {
try {
{
double k = (ROPE_N - 2.0);
while((k >= 0.0)) {
try {
double dx = (px[(k + 1.0)] - px[k]);
double dy = (py[(k + 1.0)] - py[k]);
double d = nonzero(hypot(dx,dy),1.0);
double diff = (((d - rest)) / d);
if(((k + 1.0) == (ROPE_N - 1.0))) {
px[k] += (dx * diff);
py[k] += (dy * diff);
} else {
px[k] += ((dx * diff) * 0.5);
py[k] += ((dy * diff) * 0.5);
px[(k + 1.0)] -= ((dx * diff) * 0.5);
py[(k + 1.0)] -= ((dy * diff) * 0.5);
}
} finally { k -= 1.0; }
}
}
} finally { it += 1.0; }
}
}
save();
} finally { step += 1.0; }
}
}
return out;
}
static final List<Vs> ROPE = [bakeRope(0.0),bakeRope(1.0),bakeRope(2.0)];
static RopePoints ropeAt(Vs rope, double q, double s0, double b0) {
double fi = min(max((q * 120.0),0.0),ROPE_STEPS);
double f0 = floor(fi);
double f1 = min((f0 + 1.0),ROPE_STEPS);
double k = (fi - f0);
double w = (1.0 - easeOut(seg(q,0.0,0.15)));
Vs xs = Vs([]);
Vs ys = Vs([]);
{
double n = 0.0;
while((n < ROPE_N)) {
try {
double a = (((f0 * ROPE_N) * 2.0) + (n * 2.0));
double b = (((f1 * ROPE_N) * 2.0) + (n * 2.0));
double u = (n / ((ROPE_N - 1.0)));
xs.add((mix(rope[a],rope[b],k) + ((((b0 * u) * u) * u) * w)));
ys.add((mix(rope[(a + 1.0)],rope[(b + 1.0)],k) + ((s0 * u) * w)));
} finally { n += 1.0; }
}
}
return RopePoints(x: xs,y: ys);
}
}

class Script {
  Script({required this.n, required this.answers, required this.lens, required this.cx, required this.cA, required this.cB, required this.cW, required this.score, required this.top, required this.arm});
  double n;
  Vs answers;
  Vs lens;
  Vs cx;
  double cA;
  double cB;
  double cW;
  double score;
  double top;
  double arm;
}

class Ev {
  Ev({required this.rm, required this.held, required this.hs, required this.hb, required this.relT, required this.relS, required this.relV, required this.relB, required this.tapT, required this.tapS0, required this.haloOn, required this.haloOff, required this.pulseT, required this.pulseK, required this.pend, required this.snapT, required this.snapS, required this.snapB, required this.dimT, required this.pl, required this.pi, required this.pop, required this.popI, required this.rejT, required this.wA, required this.swT, required this.wB, required this.nxT, required this.shownT, required this.sF, required this.sTo, required this.sT0, required this.sDur, required this.bonusT, required this.transT, required this.trRecap, required this.trAt, required this.recapT, required this.recapOffT});
  double rm;
  Vs held;
  Vs hs;
  Vs hb;
  Vs relT;
  Vs relS;
  Vs relV;
  Vs relB;
  Vs tapT;
  Vs tapS0;
  Vs haloOn;
  Vs haloOff;
  Vs pulseT;
  Vs pulseK;
  Vs pend;
  Vs snapT;
  Vs snapS;
  Vs snapB;
  Vs dimT;
  Vs pl;
  Vs pi;
  Vs pop;
  double popI;
  double rejT;
  double wA;
  double swT;
  double wB;
  double nxT;
  double shownT;
  double sF;
  double sTo;
  double sT0;
  double sDur;
  double bonusT;
  double transT;
  double trRecap;
  double trAt;
  double recapT;
  double recapOffT;
}

class Frame {
  Frame({required this.t, required this.e, required this.s, required this.bend, required this.hx, required this.hy, required this.bx, required this.by, required this.beadSc, required this.beadA, required this.tip, required this.halo, required this.labelA, required this.labelSc, required this.labelDy, required this.labelBlur, required this.heat, required this.heatHot, required this.width, required this.pulseFrac, required this.pulseAmp, required this.pulseK, required this.draw, required this.cordA, required this.bodyW, required this.ropeTau, required this.mode, required this.u, required this.ballR, required this.arcA, required this.arcSweep, required this.arcRot, required this.hubA, required this.shockR, required this.shockA, required this.fx, required this.fy, required this.gain, required this.cool, required this.w, required this.lx, required this.ly, required this.ls, required this.la, required this.sF, required this.sTo, required this.sT0, required this.sDur, required this.bonusA, required this.hudA, required this.scoreA, required this.roll, required this.recapA, required this.waveFrom});
  double t;
  Ev e;
  Vs s;
  Vs bend;
  double hx;
  double hy;
  Vs bx;
  Vs by;
  Vs beadSc;
  Vs beadA;
  double tip;
  Vs halo;
  Vs labelA;
  Vs labelSc;
  Vs labelDy;
  Vs labelBlur;
  Vs heat;
  Vs heatHot;
  Vs width;
  Vs pulseFrac;
  Vs pulseAmp;
  Vs pulseK;
  Vs draw;
  Vs cordA;
  Vs bodyW;
  Vs ropeTau;
  double mode;
  double u;
  double ballR;
  double arcA;
  double arcSweep;
  double arcRot;
  double hubA;
  double shockR;
  double shockA;
  double fx;
  double fy;
  double gain;
  double cool;
  double w;
  Vs lx;
  Vs ly;
  Vs ls;
  Vs la;
  double sF;
  double sTo;
  double sT0;
  double sDur;
  double bonusA;
  double hudA;
  double scoreA;
  double roll;
  double recapA;
  double waveFrom;
}

class Pts {
  Pts({required this.x, required this.y, required this.s, required this.total});
  Vs x;
  Vs y;
  Vs s;
  double total;
}
