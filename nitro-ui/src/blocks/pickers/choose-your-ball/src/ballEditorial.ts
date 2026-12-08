import type { BallSpec } from "./ballCatalog";
import { BALL_CATALOG } from "./ballCatalog";

export function wordmark(label: string): [string, string] {
  const parts = label.trim().split(/\s+/);
  if (parts.length < 2) return [label.toUpperCase(), ""];
  return [parts.slice(0, -1).join(" ").toUpperCase(), parts[parts.length - 1].toUpperCase()];
}

export const WORDMARK_HEROES: readonly string[] = Object.values(BALL_CATALOG).map(
  (ball) => wordmark(ball.label)[0]
);

export function tierLabel(tier: BallSpec["tier"]): string {
  if (tier === 1) return "STANDARD";
  if (tier === 2) return "SITUATIONAL";
  if (tier === 3) return "RARE";
  return "CHERISH";
}

export function groundFromBall(hex: string): string {
  const value = parseInt(hex.replace("#", ""), 16);
  const r = (value >> 16) & 255;
  const g = (value >> 8) & 255;
  const b = value & 255;
  
  const luma = (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255;
  const reach = 0.3 * (1 - luma * 0.55);
  const mix = (channel: number, ink: number): number =>
    Math.round(Math.min(255, ink + (channel - ink) * reach));
  const out = [mix(r, 6), mix(g, 8), mix(b, 12)];
  return `#${out.map((c) => c.toString(16).padStart(2, "0")).join("")}`;
}

export function ballFacts(ball: BallSpec, blurb: string): string[] {
  return [`×${ball.catchMod} CATCH`, tierLabel(ball.tier), keyword(blurb)];
}

function keyword(blurb: string): string {
  const known = [
    "night",
    "cave",
    "water",
    "surfing",
    "fishing",
    "turn",
    "first",
    "friend",
    "gift",
    "speed",
    "heavy",
    "light",
    "fast",
    "slow",
    "moon",
    "sun",
    "bug",
    "dark",
  ];
  const lower = blurb.toLowerCase();
  const hit = known.find((word) => lower.includes(word));
  return (hit ?? "field").toUpperCase();
}
