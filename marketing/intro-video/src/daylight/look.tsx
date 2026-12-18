// Daylight: the Blink film in a light theme. Apple-grey stage, ink type in Bricolage Grotesque (the site's headline
// face), the Mac's wallpaper following the time of day. The notch stays black, so it reads on every wallpaper.
import { loadFont } from "@remotion/google-fonts/BricolageGrotesque";
import React from "react";
import { AbsoluteFill, Easing, interpolate, useCurrentFrame, useVideoConfig } from "remotion";
import { Words } from "../kinetic";
import { fontFamily, SPRING, useIn, useUnit } from "../theme";

export const { fontFamily: display } = loadFont("normal", { weights: ["600", "700"], subsets: ["latin"] });
export { fontFamily as body };

export const L = {
  stage: "#F5F5F7",
  ink: "#1D1D1F",
  muted: "#6E6E73",
  card: "rgba(255,255,255,0.82)",
  line: "rgba(0,0,0,0.08)",
  notch: "#000000",
  tile: "#1C1C1E",
  tileEdge: "#2C2C2E",
  gray: "#8E8E93",
  blue: "#0A84FF",
  green: "#30D158",
  pink: "#FF375F",
  orange: "#FF9F0A",
  mint: "#63E6E2",
  yellow: "#FFD60A",
};

// The wallpaper for each time of day (no purple).
export const WALL = {
  sunrise: "radial-gradient(70% 80% at 15% 100%, #FFB27A 0%, transparent 65%), radial-gradient(80% 70% at 90% 0%, #8EC5FF 0%, transparent 70%), linear-gradient(#CFE3FF, #FFE1C7)",
  noon: "radial-gradient(80% 80% at 20% 0%, #5AB0FF 0%, transparent 70%), radial-gradient(70% 70% at 90% 100%, #BDF3EE 0%, transparent 70%), linear-gradient(#9FD0FF, #E3F4FF)",
  afternoon: "radial-gradient(70% 80% at 80% 10%, #FFE08A 0%, transparent 60%), radial-gradient(80% 70% at 10% 100%, #63E6E2 0%, transparent 70%), linear-gradient(#BFE9FF, #FFF3CF)",
  evening: "radial-gradient(70% 70% at 80% 100%, #FF8A5B 0%, transparent 65%), radial-gradient(60% 60% at 20% 90%, #FF5E7E 0%, transparent 65%), linear-gradient(#1B3A6B, #4A5F9E)",
};
export type Wall = keyof typeof WALL;

const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;

/** The light stage every scene sits on: a slow push-in, and a soft settle out, like the dark film. */
export const Stage: React.FC<{ children: React.ReactNode; push?: number }> = ({ children, push = 0.04 }) => {
  const frame = useCurrentFrame();
  const { durationInFrames } = useVideoConfig();
  const out = interpolate(frame, [durationInFrames - 10, durationInFrames], [0, 1], { ...clamp, easing: Easing.in(Easing.cubic) });
  return (
    <AbsoluteFill
      style={{
        backgroundColor: L.stage,
        alignItems: "center",
        justifyContent: "center",
        flexDirection: "column",
        opacity: 1 - out,
        filter: out > 0 ? `blur(${out * 6}px)` : undefined,
        scale: String((1 + (frame / durationInFrames) * push) * (1 - out * 0.03)),
      }}
    >
      {children}
    </AbsoluteFill>
  );
};

/** A headline in ink, set in Bricolage. */
export const Head: React.FC<{ text: string; size?: number; delay?: number; color?: string; style?: React.CSSProperties }> = ({
  text,
  size = 130,
  delay = 0,
  color = L.ink,
  style,
}) => <Words text={text} size={size} delay={delay} weight={700} color={color} style={{ fontFamily: display, letterSpacing: "-0.04em", ...style }} />;

export const Line: React.FC<{ text: string; delay?: number; size?: number }> = ({ text, delay = 12, size = 48 }) => (
  <Words text={text} size={size} delay={delay} stagger={2} weight={500} color={L.muted} style={{ marginTop: 20 }} />
);

/** A caption under the Mac: an optional time pill, then the line. */
export const Cap: React.FC<{ text: string; time?: string; from: number; to: number }> = ({ text, time, from, to }) => {
  const u = useUnit();
  const frame = useCurrentFrame();
  const o = interpolate(frame, [from, from + 12, to - 10, to], [0, 1, 1, 0], clamp);
  const p = useIn(from, SPRING.content);
  return (
    <div style={{ position: "absolute", bottom: 46 * u, display: "flex", alignItems: "center", gap: 18 * u, opacity: o, translate: `0 ${(1 - p) * 14 * u}px` }}>
      {time && (
        <div style={{ fontFamily, fontVariantNumeric: "tabular-nums", fontSize: 30 * u, fontWeight: 600, color: "#fff", background: L.ink, borderRadius: 99, padding: `${6 * u}px ${18 * u}px` }}>{time}</div>
      )}
      <div style={{ fontFamily: display, fontWeight: 700, fontSize: 52 * u, letterSpacing: "-0.03em", color: L.ink }}>{text}</div>
    </div>
  );
};

/** A white glass card like macOS Settings. */
export const Card: React.FC<{ style?: React.CSSProperties; children: React.ReactNode; delay?: number }> = ({ style, children, delay = 0 }) => {
  const u = useUnit();
  const p = useIn(delay, SPRING.cardIn);
  return (
    <div
      style={{
        position: "absolute",
        background: L.card,
        backdropFilter: "blur(30px)",
        borderRadius: 32 * u,
        boxShadow: `0 0 0 ${1 * u}px ${L.line}, 0 ${30 * u}px ${80 * u}px -${20 * u}px rgba(0,0,0,0.25)`,
        fontFamily,
        color: L.ink,
        opacity: Math.min(1, p * 1.4),
        translate: `0 ${(1 - p) * 40 * u}px`,
        ...style,
      }}
    >
      {children}
    </div>
  );
};

/** The pointer: glides between stops and presses at each one that clicks. */
export type Stop = { at: number; x: number; y: number; click?: boolean };
export const Pointer: React.FC<{ stops: Stop[] }> = ({ stops }) => {
  const u = useUnit();
  const frame = useCurrentFrame();
  const moveFor = 16;
  let x = stops[0].x, y = stops[0].y;
  for (let i = 1; i < stops.length; i++) {
    const a = stops[i - 1], b = stops[i];
    const t = interpolate(frame, [b.at - moveFor, b.at], [0, 1], { ...clamp, easing: Easing.inOut(Easing.cubic) });
    if (frame >= b.at - moveFor) { x = a.x + (b.x - a.x) * t; y = a.y + (b.y - a.y) * t; }
  }
  const press = stops.reduce((m, s) => (s.click ? Math.max(m, interpolate(frame, [s.at, s.at + 3, s.at + 10], [0, 1, 0], clamp)) : m), 0);
  const show = interpolate(frame, [stops[0].at - 10, stops[0].at], [0, 1], clamp);
  return (
    <svg
      width={34 * u}
      height={34 * u}
      viewBox="0 0 24 24"
      style={{ position: "absolute", left: x * u, top: y * u, opacity: show, scale: String(1 - press * 0.18), transformOrigin: "top left", filter: `drop-shadow(0 ${2 * u}px ${4 * u}px rgba(0,0,0,0.35))`, zIndex: 50 }}
    >
      <path d="M4 2 L4 19 L8.5 14.8 L11.6 21.5 L14.4 20.3 L11.4 13.7 L17.5 13.7 Z" fill="#000" stroke="#fff" strokeWidth={1.4} strokeLinejoin="round" />
    </svg>
  );
};

/** The last value whose time has come: for settings that change on clicks. */
export const latest = <T,>(frame: number, start: T, changes: [number, T][]) =>
  changes.reduce((v, [at, next]) => (frame >= at ? next : v), start);
