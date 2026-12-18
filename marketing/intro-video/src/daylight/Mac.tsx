import React from "react";
import { interpolate } from "remotion";
import { SPRING, useIn, useUnit } from "../theme";
import { body, L, WALL, type Wall } from "./look";
import { SvgEyes, type Colour, type Shape } from "./Eyes";

export type Look = { shape: Shape; colour: Colour; size: number }; // size: one eye's height in design px
export const MINE: Look = { shape: "heart", colour: "pink", size: 22 }; // what the viewer picks in the eyes scene

/** A MacBook screen: wallpaper for the time of day, a menu bar with the clock, the black notch with the eyes either
 *  side of the camera. `open` 0→1 grows the notch into a panel holding `children`. */
export const Mac: React.FC<{
  wall: Wall;
  time: string;
  look?: Look;
  open?: number;
  panel?: { width: number; height: number };
  blinks?: number[];
  children?: React.ReactNode;
  overlay?: React.ReactNode;
  box?: { x: number; y: number; w: number; h: number };
}> = ({ wall, time, look = MINE, open = 0, panel = { width: 760, height: 360 }, blinks = [], children, overlay, box = { x: 150, y: 40, w: 1620, h: 900 } }) => {
  const u = useUnit();
  const restW = 300, restH = 46;
  const w = restW + (panel.width - restW) * open;
  const h = restH + (panel.height - restH) * open;
  return (
    <div style={{ position: "absolute", left: box.x * u, top: box.y * u, width: box.w * u, height: box.h * u, borderRadius: 40 * u, background: "#0B0B0C", padding: 14 * u, boxShadow: `0 ${40 * u}px ${90 * u}px -${30 * u}px rgba(0,0,0,0.35)` }}>
      <div style={{ position: "relative", width: "100%", height: "100%", borderRadius: 28 * u, overflow: "hidden", background: WALL[wall] }}>
        <div style={{ position: "absolute", inset: `0 0 auto 0`, height: 34 * u, display: "flex", alignItems: "center", justifyContent: "space-between", padding: `0 ${22 * u}px`, fontFamily: body, fontSize: 17 * u, fontWeight: 500, color: wall === "evening" ? "#fff" : "#111", background: wall === "evening" ? "rgba(0,0,0,0.15)" : "rgba(255,255,255,0.35)", backdropFilter: "blur(20px)" }}>
          <span style={{ display: "flex", gap: 22 * u }}><b>Finder</b><span>File</span><span>Edit</span><span>View</span><span>Window</span></span>
          <span style={{ fontVariantNumeric: "tabular-nums" }}>Thu 18 Dec&nbsp;&nbsp;{time}</span>
        </div>
        {overlay}
        <div style={{ position: "absolute", top: 0, left: "50%", translate: "-50% 0", width: w * u, height: h * u, background: L.notch, borderRadius: `0 0 ${(16 + 22 * open) * u}px ${(16 + 22 * open) * u}px`, boxShadow: `0 ${24 * u}px ${60 * u}px rgba(0,0,0,${0.45 * open})`, overflow: "hidden", color: "#fff", fontFamily: body }}>
          {/* The eyes sit left and right of the camera; nothing is drawn behind it. */}
          <div style={{ position: "absolute", top: (restH / 2 - look.size / 2) * u, left: "50%", translate: "-50% 0" }}>
            <SvgEyes shape={look.shape} colour={look.colour} height={look.size * u} gap={150 * u} blinks={blinks} />
          </div>
          <div style={{ position: "absolute", top: (restH + 8) * u, left: 0, width: panel.width * u, padding: `0 ${24 * u}px`, opacity: interpolate(open, [0.6, 1], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" }) }}>
            {children}
          </div>
        </div>
      </div>
    </div>
  );
};

/** A dark tile inside the open notch, in the widget family's style. */
export const Tile: React.FC<{ at?: number; style?: React.CSSProperties; children: React.ReactNode }> = ({ at = 0, style, children }) => {
  const u = useUnit();
  const p = useIn(at, SPRING.cardIn);
  return (
    <div style={{ borderRadius: 22 * u, padding: `${16 * u}px ${20 * u}px`, background: `linear-gradient(${L.tileEdge}, ${L.tile})`, opacity: Math.min(1, p * 1.4), scale: String(0.92 + 0.08 * p), ...style }}>
      {children}
    </div>
  );
};

export const Label: React.FC<{ icon: string; tint: string; children: React.ReactNode; right?: React.ReactNode }> = ({ icon, tint, children, right }) => {
  const u = useUnit();
  return (
    <div style={{ display: "flex", alignItems: "center", gap: 10 * u, fontSize: 19 * u, fontWeight: 600, color: "rgba(255,255,255,0.7)" }}>
      <span style={{ width: 24 * u, height: 24 * u, borderRadius: 7 * u, background: tint, display: "grid", placeItems: "center", color: "#fff", fontSize: 14 * u }}>{icon}</span>
      {children}
      {right && <span style={{ marginLeft: "auto" }}>{right}</span>}
    </div>
  );
};

export const Pill: React.FC<{ children: React.ReactNode; bg?: string; color?: string }> = ({ children, bg = L.blue, color = "#fff" }) => {
  const u = useUnit();
  return <span style={{ padding: `${7 * u}px ${18 * u}px`, borderRadius: 99, background: bg, color, fontSize: 19 * u, fontWeight: 600 }}>{children}</span>;
};

/** Today's widgets, as the viewer set them up: the meeting card from the widget board, then music and a reminder. */
export const Today: React.FC<{ at?: number; until?: string; slot?: string }> = ({ at = 0, until = "25 min", slot = "09:00 – 09:30" }) => {
  const u = useUnit();
  return (
    <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 12 * u, marginTop: 8 * u }}>
      <Tile at={at} style={{ gridColumn: "1 / -1" }}>
        <Label icon="▶" tint={L.green} right={<Pill>Join</Pill>}>Google Meet · {slot}</Label>
        <div style={{ fontSize: 34 * u, fontWeight: 700, marginTop: 8 * u, fontFamily: body }}>Design review</div>
        <div style={{ display: "flex", alignItems: "center", gap: 12 * u, marginTop: 8 * u }}>
          <span style={{ background: "#fff", color: "#000", borderRadius: 10 * u, padding: `${3 * u}px ${12 * u}px`, fontSize: 26 * u, fontWeight: 700 }}>{until}</span>
          <span style={{ display: "flex" }}>
            {[["S", L.orange], ["M", L.blue]].map(([t, c], i) => (
              <span key={t} style={{ width: 30 * u, height: 30 * u, borderRadius: 99, background: c, border: `${2 * u}px solid #000`, marginLeft: i ? -8 * u : 0, display: "grid", placeItems: "center", fontSize: 15 * u, fontWeight: 700 }}>{t}</span>
            ))}
          </span>
          <span style={{ fontSize: 18 * u, color: "rgba(255,255,255,0.6)" }}>Sara, Max and you</span>
        </div>
      </Tile>
      <Tile at={at + 18}>
        <Label icon="♪" tint={L.pink}>Music</Label>
        <div style={{ fontSize: 26 * u, fontWeight: 700, marginTop: 8 * u }}>Nothing playing</div>
        <div style={{ fontSize: 17 * u, color: "rgba(255,255,255,0.55)", marginTop: 2 * u }}>Play in Music or Spotify</div>
      </Tile>
      <Tile at={at + 36}>
        <Label icon="!" tint={L.orange}>Remind · at 15:00</Label>
        <div style={{ fontSize: 26 * u, fontWeight: 700, marginTop: 8 * u }}>Call the landlord</div>
        <div style={{ fontSize: 17 * u, color: "rgba(255,255,255,0.55)", marginTop: 2 * u }}>Saved in Reminders</div>
      </Tile>
    </div>
  );
};
