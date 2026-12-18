// The Daylight film's scenes, in order. Frame numbers are local to each scene's Sequence.
import React from "react";
import { interpolate, Sequence, useCurrentFrame } from "remotion";
import { Sfx } from "../kinetic";
import { SPRING, useIn, useUnit } from "../theme";
import { SvgEyes, SHAPES, type Colour, type Shape } from "./Eyes";
import { Label, Mac, MINE, Pill, Tile, Today } from "./Mac";
import { body, Card, Cap, Head, L, latest, Line, Pointer, Stage, WALL } from "./look";

const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;

/** The notch alone on the light stage, big. */
const BigNotch: React.FC<{ shape: Shape; colour: Colour; drop?: number; blinks?: number[]; look?: number }> = ({ shape, colour, drop = 1, blinks, look = 0 }) => {
  const u = useUnit();
  return (
    <div style={{ position: "absolute", top: 0, left: "50%", translate: `-50% ${(drop - 1) * 140 * u}px`, width: 620 * u, height: 120 * u, background: L.notch, borderRadius: `0 0 ${46 * u}px ${46 * u}px`, display: "grid", placeItems: "center" }}>
      <div style={{ translate: `${look * 18 * u}px 0` }}>
        <SvgEyes shape={shape} colour={colour} height={56 * u} gap={230 * u} blinks={blinks} />
      </div>
    </div>
  );
};

// 1. Meet Blink (288)
export const Open: React.FC = () => {
  const frame = useCurrentFrame();
  const drop = useIn(0, SPRING.open);
  const look = interpolate(frame, [144, 156, 180, 192, 216, 228], [0, -1, -1, 1, 1, 0], clamp);
  return (
    <Stage>
      <BigNotch shape="pill" colour="white" drop={drop} blinks={[108, 252]} look={look} />
      <Sfx name="open" at={0} />
      <Sfx name="swoosh" at={36} volume={0.35} />
      <Sfx name="tick" at={144} volume={0.4} />
      <Sfx name="tick" at={180} volume={0.4} />
      <Sfx name="tick" at={216} volume={0.4} />
      <div style={{ marginTop: 160 }}>
        <Head text="Meet Blink." delay={36} />
        <Line text="A little helper that lives in your Mac's notch." delay={72} />
      </div>
    </Stage>
  );
};

// 2. Make it yours (144): the eyes change shape on every beat.
export const Yours: React.FC = () => {
  const frame = useCurrentFrame();
  const order: [Shape, Colour][] = [["round", "white"], ["heart", "pink"], ["star", "orange"], ["cat", "green"]];
  const [shape, colour] = latest(frame, ["pill", "white"] as [Shape, Colour], order.map((o, i) => [i * 36, o]));
  return (
    <Stage>
      <BigNotch shape={shape} colour={colour} />
      {order.map((_, i) => <Sfx key={i} name="pop" at={i * 36} volume={0.45} />)}
      <div style={{ marginTop: 160 }}>
        <Head text="Make it yours." size={150} />
      </div>
    </Stage>
  );
};

// 3. Pick their eyes (576): Settings › Blink's Eyes, clicked through on the beat.
const CARD = { x: 260, y: 250 };
const shapeAt = (i: number) => ({ x: 1030 + (i % 4) * 160, y: 380 + Math.floor(i / 4) * 130 });
const COLOUR_ORDER: Colour[] = ["mood", "white", "blue", "green", "pink", "orange"];
const swatchAt = (j: number) => ({ x: 988 + j * 80, y: 688 });
const sizeAt = (k: number) => ({ x: 1060 + k * 200, y: 798 });
const SIZES = [{ t: "Small", h: 30 }, { t: "Medium", h: 40 }, { t: "Large", h: 52 }];

export const EyesSettings: React.FC = () => {
  const u = useUnit();
  const frame = useCurrentFrame();
  const shapeClicks: [number, Shape][] = [[72, "round"], [108, "cat"], [144, "diamond"], [180, "star"], [216, "heart"]];
  const colourClicks: [number, Colour][] = [[288, "blue"], [324, "green"], [360, "pink"]];
  const sizeClicks: [number, number][] = [[432, 2]];
  const shape = latest(frame, "pill" as Shape, shapeClicks);
  const colour = latest(frame, "white" as Colour, colourClicks);
  const size = latest(frame, 1, sizeClicks);
  const stops = [
    { at: 36, x: 900, y: 900 },
    ...shapeClicks.map(([at, s]) => ({ at, ...shapeAt(SHAPES.indexOf(s)), click: true })),
    ...colourClicks.map(([at, c]) => ({ at, ...swatchAt(COLOUR_ORDER.indexOf(c)), click: true })),
    ...sizeClicks.map(([at, k]) => ({ at, ...sizeAt(k), click: true })),
    { at: 504, x: 1500, y: 960 },
  ];
  const label = (t: string, y: number) => <div style={{ position: "absolute", left: 700 * u, top: y * u, fontSize: 24 * u, fontWeight: 600, color: L.muted }}>{t}</div>;
  return (
    <Stage push={0.02}>
      <div style={{ position: "absolute", top: 70 * u, width: "100%" }}>
        <Sequence durationInFrames={252} layout="none"><Head text="Pick their shape." size={96} /></Sequence>
        <Sfx name="swoosh" at={252} volume={0.3} /><Sfx name="swoosh" at={396} volume={0.3} />
        <Sequence from={252} durationInFrames={144} layout="none"><Head text="And their colour." size={96} /></Sequence>
        <Sequence from={396} layout="none"><Head text="Even how big they are." size={96} /></Sequence>
      </div>
      <Card delay={4} style={{ left: CARD.x * u, top: CARD.y * u, width: 1400 * u, height: 700 * u }}>
        <div style={{ position: "absolute", left: 40 * u, top: 40 * u, width: 600 * u, height: 620 * u, borderRadius: 24 * u, background: WALL.noon, overflow: "hidden" }}>
          <div style={{ position: "absolute", top: 0, left: "50%", translate: "-50% 0", width: 460 * u, height: 92 * u, background: L.notch, borderRadius: `0 0 ${34 * u}px ${34 * u}px`, display: "grid", placeItems: "center" }}>
            <SvgEyes shape={shape} colour={colour} height={SIZES[size].h * u} gap={180 * u} blinks={[468]} />
          </div>
          <div style={{ position: "absolute", bottom: 28 * u, width: "100%", textAlign: "center", fontSize: 22 * u, color: "rgba(0,0,0,0.55)" }}>Preview</div>
        </div>
        {label("Shape", 50)}
        {SHAPES.map((s, i) => {
          const p = shapeAt(i), on = s === shape;
          return (
            <div key={s} style={{ position: "absolute", left: (p.x - 70 - CARD.x) * u, top: (p.y - 40 - CARD.y) * u, width: 140 * u, textAlign: "center" }}>
              <div style={{ height: 80 * u, borderRadius: 16 * u, background: L.notch, display: "grid", placeItems: "center", boxShadow: on ? `0 0 0 ${3 * u}px ${L.blue}` : undefined }}>
                <SvgEyes shape={s} colour="white" height={26 * u} gap={22 * u} />
              </div>
              <div style={{ fontSize: 19 * u, marginTop: 6 * u, color: on ? L.ink : L.muted, fontWeight: on ? 600 : 500, textTransform: "capitalize" }}>{s}</div>
            </div>
          );
        })}
        {label("Colour", 370)}
        {COLOUR_ORDER.map((c, j) => {
          const p = swatchAt(j), on = c === colour;
          const fill = c === "mood" ? "conic-gradient(#0A84FF, #30D158, #FFD60A, #FF9F0A, #FF375F, #0A84FF)" : c === "white" ? "#fff" : { blue: L.blue, green: L.green, pink: L.pink, orange: L.orange }[c];
          return <div key={c} style={{ position: "absolute", left: (p.x - 28 - CARD.x) * u, top: (p.y - 28 - CARD.y) * u, width: 56 * u, height: 56 * u, borderRadius: 99, background: fill, boxShadow: `0 0 0 ${1 * u}px ${L.line}${on ? `, 0 0 0 ${4 * u}px #fff, 0 0 0 ${7 * u}px ${L.ink}` : ""}` }} />;
        })}
        {label("Size", 480)}
        <div style={{ position: "absolute", left: 700 * u, top: 520 * u, width: 600 * u, height: 56 * u, borderRadius: 14 * u, background: "rgba(0,0,0,0.06)", display: "flex", padding: 4 * u }}>
          {SIZES.map((z, k) => (
            <div key={z.t} style={{ flex: 1, borderRadius: 11 * u, display: "grid", placeItems: "center", fontSize: 21 * u, fontWeight: 600, background: k === size ? "#fff" : undefined, boxShadow: k === size ? "0 1px 3px rgba(0,0,0,0.15)" : undefined, color: k === size ? L.ink : L.muted }}>{z.t}</div>
          ))}
        </div>
      </Card>
      <Pointer stops={stops} />
      {[...shapeClicks, ...colourClicks, ...sizeClicks].map(([at], i) => <Sfx key={i} name="tap" at={at} volume={0.5} />)}
    </Stage>
  );
};

// 4. Choose what it shows (432): Settings › Notch, widgets switched on and the open notch filling in.
const WIDGETS = [
  { key: "meeting", name: "Next meeting", icon: "▶", tint: L.green },
  { key: "music", name: "Music", icon: "♪", tint: L.pink },
  { key: "reminder", name: "Next reminder", icon: "!", tint: L.orange },
  { key: "todo", name: "Next to-do", icon: "✓", tint: L.yellow },
  { key: "mac", name: "This Mac", icon: "◎", tint: L.blue },
];
const toggleAt = (k: number) => ({ x: 800, y: 345 + k * 110 });

const MiniWidget: React.FC<{ k: string; at: number }> = ({ k, at }) => {
  const u = useUnit();
  const w = WIDGETS.find((x) => x.key === k)!;
  const big = (t: string) => <div style={{ fontSize: 30 * u, fontWeight: 700, marginTop: 10 * u }}>{t}</div>;
  const small = (t: string) => <div style={{ fontSize: 19 * u, color: "rgba(255,255,255,0.55)", marginTop: 4 * u }}>{t}</div>;
  return (
    <Tile at={at} style={{ height: 150 * u, boxSizing: "border-box" }}>
      <Label icon={w.icon} tint={w.tint}>{w.name}</Label>
      {k === "meeting" && <>{big("Design review")}{small("in 25 min · Sara, Max and you")}</>}
      {k === "music" && <>{big("Weightless")}{small("Marconi Union")}</>}
      {k === "reminder" && <>{big("Call the landlord")}{small("at 15:00")}</>}
      {k === "mac" && <>{big("Memory 57%")}{small("CPU 38% · all good")}</>}
    </Tile>
  );
};

export const WidgetSettings: React.FC = () => {
  const u = useUnit();
  const frame = useCurrentFrame();
  const clicks: [number, string][] = [[108, "music"], [180, "reminder"], [252, "mac"]];
  const onAt = (key: string) => (key === "meeting" ? -100 : clicks.find(([, k]) => k === key)?.[0] ?? 99999);
  const shown = WIDGETS.filter((w) => frame >= onAt(w.key));
  const stops = [{ at: 72, x: 700, y: 900 }, ...clicks.map(([at, k]) => ({ at, ...toggleAt(WIDGETS.findIndex((w) => w.key === k)), click: true })), { at: 324, x: 860, y: 960 }];
  return (
    <Stage push={0.02}>
      <div style={{ position: "absolute", top: 70 * u, width: "100%" }}>
        <Head text="Choose what it shows." size={96} />
      </div>
      <Card delay={4} style={{ left: 200 * u, top: 260 * u, width: 700 * u, height: 600 * u }}>
        {WIDGETS.map((w, k) => {
          const on = frame >= onAt(w.key);
          const t = interpolate(frame, [onAt(w.key), onAt(w.key) + 6], [0, 1], clamp);
          return (
            <div key={w.key} style={{ position: "absolute", left: 40 * u, right: 40 * u, top: (40 + k * 110) * u, height: 90 * u, display: "flex", alignItems: "center", gap: 18 * u, borderBottom: k < 4 ? `1px solid ${L.line}` : undefined }}>
              <span style={{ width: 40 * u, height: 40 * u, borderRadius: 11 * u, background: w.tint, color: "#fff", display: "grid", placeItems: "center", fontSize: 20 * u }}>{w.icon}</span>
              <span style={{ fontSize: 28 * u, fontWeight: 500 }}>{w.name}</span>
              <span style={{ marginLeft: "auto", width: 80 * u, height: 44 * u, borderRadius: 99, background: on ? L.green : "rgba(0,0,0,0.12)", position: "relative" }}>
                <span style={{ position: "absolute", top: 4 * u, left: (4 + t * 36) * u, width: 36 * u, height: 36 * u, borderRadius: 99, background: "#fff", boxShadow: "0 1px 3px rgba(0,0,0,0.3)" }} />
              </span>
            </div>
          );
        })}
      </Card>
      <div style={{ position: "absolute", left: 1000 * u, top: 230 * u, width: 760 * u, height: 450 * u, borderRadius: `0 0 ${44 * u}px ${44 * u}px`, background: L.notch, boxShadow: `0 ${30 * u}px ${80 * u}px -${20 * u}px rgba(0,0,0,0.4)`, color: "#fff", fontFamily: body, padding: `${70 * u}px ${24 * u}px ${24 * u}px`, boxSizing: "border-box" }}>
        <div style={{ position: "absolute", top: 14 * u, left: "50%", translate: "-50% 0" }}>
          <SvgEyes {...MINE} height={MINE.size * u} gap={150 * u} blinks={[360]} />
        </div>
        <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 14 * u }}>
          {shown.map((w) => <MiniWidget key={w.key} k={w.key} at={Math.max(0, onAt(w.key))} />)}
        </div>
      </div>
      <Pointer stops={stops} />
      {clicks.map(([at], i) => <React.Fragment key={i}><Sfx name="tap" at={at} volume={0.5} /><Sfx name="pop" at={at} volume={0.4} /></React.Fragment>)}
    </Stage>
  );
};

// 5. A day with it (5 × 288), on a Mac whose wallpaper follows the time.
const useOpen = (at = 0) => useIn(at, SPRING.open);

export const Morning: React.FC = () => {
  const open = useOpen();
  return (
    <Stage push={0.03}>
      <Mac wall="sunrise" time="08:00" open={open} panel={{ width: 820, height: 380 }} blinks={[216]}>
        <Today at={36} until="1 h" />
      </Mac>
      <Sfx name="open" at={0} />
      {[36, 54, 72].map((at) => <Sfx key={at} name="pop" at={at} volume={0.4} />)}
      <Cap time="08:00" text="Your day, at a glance." from={36} to={288} />
    </Stage>
  );
};

export const MeetingTime: React.FC = () => {
  const u = useUnit();
  const frame = useCurrentFrame();
  const open = useOpen();
  const until = latest(frame, "2 min", [[72, "1 min"], [144, "Now"]]);
  const joined = frame >= 216;
  return (
    <Stage push={0.03}>
      <Mac wall="noon" time={frame >= 144 ? "09:00" : frame >= 72 ? "08:59" : "08:58"} open={open} panel={{ width: 820, height: 300 }}>
        <Tile style={{ marginTop: 8 * u }}>
          <Label icon="▶" tint={L.green} right={<Pill bg={joined ? L.green : L.blue}>{joined ? "Joining…" : "Join"}</Pill>}>Google Meet · 09:00 – 09:30</Label>
          <div style={{ fontSize: 40 * u, fontWeight: 700, marginTop: 10 * u }}>Design review</div>
          <div style={{ display: "flex", alignItems: "center", gap: 12 * u, marginTop: 10 * u }}>
            <span style={{ background: "#fff", color: "#000", borderRadius: 10 * u, padding: `${3 * u}px ${12 * u}px`, fontSize: 28 * u, fontWeight: 700 }}>{until}</span>
            <span style={{ fontSize: 19 * u, color: "rgba(255,255,255,0.6)" }}>Sara, Max and you</span>
          </div>
          <div style={{ display: "flex", gap: 6 * u, marginTop: 18 * u }}>
            {[1, 2 / 3, interpolate(frame, [0, 144], [0.94, 1], clamp)].map((f, i) => (
              <div key={i} style={{ flex: 1, height: 6 * u, borderRadius: 99, background: "rgba(255,255,255,0.15)", overflow: "hidden" }}><div style={{ width: `${f * 100}%`, height: "100%", background: L.green }} /></div>
            ))}
          </div>
        </Tile>
      </Mac>
      <Pointer stops={[{ at: 162, x: 1300, y: 520 }, { at: 216, x: 1286, y: 130, click: true }]} />
      <Sfx name="open" at={0} />
      <Sfx name="tick" at={72} />
      <Sfx name="sparkle" at={144} volume={0.5} />
      <Sfx name="tap" at={216} />
      <Sfx name="chime" at={216} />
      <Cap time="08:58" text="Join from the notch." from={36} to={288} />
    </Stage>
  );
};

const SAID = "Remind me to send Sara the slides after lunch.";
export const Dictation: React.FC = () => {
  const u = useUnit();
  const frame = useCurrentFrame();
  const open = interpolate(frame, [36, 46, 216, 226], [0, 1, 1, 0], clamp);
  const words = SAID.split(" ");
  const typed = words.slice(0, Math.max(0, Math.floor((frame - 72) / 14) + 1)).join(" ").slice(0, frame < 72 ? 0 : undefined);
  const card = useIn(0, SPRING.cardIn);
  const keys = ["⌃", "⌥", "D"];
  const note = (
    <div style={{ position: "absolute", left: 360 * u, top: 300 * u, width: 900 * u, height: 420 * u, borderRadius: 22 * u, background: "rgba(255,255,255,0.92)", boxShadow: `0 ${20 * u}px ${60 * u}px -${20 * u}px rgba(0,0,0,0.35)`, opacity: card, translate: `0 ${(1 - card) * 30 * u}px`, fontFamily: body, color: L.ink, padding: `${60 * u}px ${44 * u}px`, boxSizing: "border-box" }}>
      <div style={{ position: "absolute", top: 18 * u, left: 20 * u, display: "flex", gap: 8 * u }}>{["#FF5F57", "#FEBC2E", "#28C840"].map((c) => <span key={c} style={{ width: 14 * u, height: 14 * u, borderRadius: 99, background: c }} />)}</div>
      <div style={{ fontSize: 22 * u, color: L.muted }}>Messages · Sara</div>
      <div style={{ fontSize: 40 * u, fontWeight: 500, marginTop: 24 * u, lineHeight: 1.3 }}>{typed}<span style={{ opacity: frame % 30 < 15 ? 1 : 0, color: L.blue }}>|</span></div>
    </div>
  );
  return (
    <Stage push={0.03}>
      <Mac wall="noon" time="11:30" open={open * 0.999} panel={{ width: 520, height: 110 }} overlay={note}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "center", gap: 5 * u, height: 40 * u }}>
          {Array.from({ length: 24 }, (_, i) => <span key={i} style={{ width: 6 * u, borderRadius: 99, background: L.mint, height: (8 + Math.abs(Math.sin(frame / 4 + i * 0.7)) * 28 * (frame > 46 && frame < 216 ? 1 : 0.15)) * u }} />)}
        </div>
      </Mac>
      <div style={{ position: "absolute", right: 200 * u, top: 800 * u, display: "flex", gap: 12 * u }}>
        {keys.map((k, i) => {
          const press = interpolate(frame, [36 + i * 3, 38 + i * 3, 66, 72], [0, 1, 1, 0], clamp);
          return <span key={k} style={{ minWidth: 72 * u, height: 72 * u, borderRadius: 16 * u, display: "grid", placeItems: "center", background: "#fff", color: L.ink, fontFamily: body, fontSize: 34 * u, fontWeight: 600, boxShadow: `0 ${(5 - press * 4) * u}px 0 rgba(0,0,0,0.18), 0 0 0 1px ${L.line}`, translate: `0 ${press * 4 * u}px`, opacity: interpolate(frame, [18, 30], [0, 1], clamp) }}>{k}</span>;
        })}
      </div>
      {keys.map((_, i) => <Sfx key={i} name={(["key1", "key2", "key3"] as const)[i]} at={36 + i * 3} volume={0.5} />)}
      <Sfx name="rise" at={36} volume={0.35} />
      {words.map((_, i) => <Sfx key={i} name="tick" at={72 + i * 14} volume={0.25} />)}
      <Sfx name="chime" at={216} />
      <Cap time="11:30" text="Talk. It types, in any app." from={36} to={288} />
    </Stage>
  );
};

const ASKED = "What's left today?";
export const Ask: React.FC = () => {
  const u = useUnit();
  const frame = useCurrentFrame();
  const open = useOpen();
  const typed = ASKED.slice(0, Math.max(0, Math.floor((frame - 36) / 3) + 1)).slice(0, frame < 36 ? 0 : undefined);
  return (
    <Stage push={0.03}>
      <Mac wall="afternoon" time="16:00" open={open} panel={{ width: 820, height: 300 }}>
        <div style={{ marginTop: 8 * u, borderRadius: 99, background: "rgba(255,255,255,0.1)", padding: `${14 * u}px ${24 * u}px`, fontSize: 26 * u }}>
          {typed || <span style={{ color: "rgba(255,255,255,0.4)" }}>Ask Blink…</span>}
        </div>
        <Sequence from={108} layout="none">
          <Tile style={{ marginTop: 14 * u }}>
            <Label icon="✦" tint={L.blue}>Blink</Label>
            <div style={{ fontSize: 28 * u, lineHeight: 1.35, marginTop: 10 * u }}>Two things: pay the electricity bill, and book the Lisbon tram tour from your notes.</div>
          </Tile>
        </Sequence>
      </Mac>
      <Sfx name="open" at={0} />
      {Array.from({ length: Math.ceil(ASKED.length / 2) }, (_, i) => <Sfx key={i} name={(["key1", "key2", "key3", "key4"] as const)[i % 4]} at={36 + i * 6} volume={0.45} />)}
      <Sfx name="sparkle" at={108} volume={0.5} />
      <Cap time="16:00" text="Ask what's next." from={36} to={288} />
    </Stage>
  );
};

const HABITS = [
  { name: "Read", week: [1, 1, 0, 1, 1, 0, -1] },
  { name: "Walk", week: [1, 0, 1, 1, 0, 1, 1] },
  { name: "Water", week: [1, 1, 1, 0, 1, 1, 1] },
];
export const Evening: React.FC = () => {
  const u = useUnit();
  const frame = useCurrentFrame();
  const open = useOpen();
  const ticked = frame >= 144;
  return (
    <Stage push={0.03}>
      <Mac wall="evening" time="21:30" open={open} panel={{ width: 820, height: 380 }}>
        <Tile style={{ marginTop: 8 * u }}>
          <Label icon="✓" tint={L.green} right={<span>{ticked ? "3 of 3 today" : "2 of 3 today"}</span>}>Habits this week</Label>
          {HABITS.map((h, r) => (
            <div key={h.name} style={{ display: "flex", alignItems: "center", gap: 10 * u, marginTop: 14 * u }}>
              <span style={{ width: 120 * u, fontSize: 24 * u, fontWeight: 600 }}>{h.name}</span>
              {h.week.map((v0, d) => {
                const v = r === 0 && d === 6 && ticked ? 1 : v0;
                const pop = r === 0 && d === 6 ? interpolate(frame, [144, 150, 160], [1, 1.25, 1], clamp) : 1;
                return <span key={d} style={{ width: 44 * u, height: 44 * u, borderRadius: 12 * u, scale: String(pop), background: v === 1 ? L.green : "rgba(255,255,255,0.08)", border: v === -1 ? `${2 * u}px dashed rgba(255,255,255,0.35)` : undefined, boxSizing: "border-box" }} />;
              })}
            </div>
          ))}
          <div style={{ fontSize: 19 * u, color: "rgba(255,255,255,0.55)", marginTop: 14 * u }}>Missed a day? It doesn't reset your week.</div>
        </Tile>
      </Mac>
      <Pointer stops={[{ at: 90, x: 1200, y: 600 }, { at: 144, x: 1062, y: 180, click: true }]} />
      <Sfx name="open" at={0} />
      <Sfx name="tap" at={144} />
      <Sfx name="chime" at={144} />
      <Cap time="21:30" text="Habits, without the guilt." from={36} to={288} />
    </Stage>
  );
};

// 6. Private (288)
export const Private: React.FC = () => {
  const u = useUnit();
  const rows = [["Notes", "Apple Notes"], ["Events", "Your calendar"], ["To-dos", "Reminders"], ["Your keys", "This Mac's Keychain"]];
  return (
    <Stage>
      <Head text="Your stuff stays yours." size={110} />
      <Line text="Kept on your Mac and in your own Apple apps. Not on our servers." delay={36} size={40} />
      <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 18 * u, marginTop: 60 * u }}>
        {rows.map(([a, b], i) => {
          const p = useIn(72 + i * 18, SPRING.cardIn);
          return (
            <div key={a} style={{ width: 520 * u, display: "flex", justifyContent: "space-between", padding: `${22 * u}px ${30 * u}px`, borderRadius: 22 * u, background: "#fff", boxShadow: `0 0 0 1px ${L.line}`, fontFamily: body, fontSize: 30 * u, opacity: p, translate: `0 ${(1 - p) * 20 * u}px` }}>
              <span style={{ color: L.muted }}>{a}</span><b style={{ color: L.ink }}>{b}</b>
            </div>
          );
        })}
      </div>
      {[0, 1, 2, 3].map((i) => <Sfx key={i} name="pop" at={72 + i * 18} volume={0.4} />)}
    </Stage>
  );
};

// 7. Everyone's looks different (288): eight notches, eight looks, landing on the beat.
const LOOKS: [Shape, Colour, keyof typeof WALL][] = [
  ["pill", "white", "noon"], ["heart", "pink", "sunrise"], ["star", "orange", "evening"], ["cat", "green", "afternoon"],
  ["round", "blue", "afternoon"], ["diamond", "white", "evening"], ["square", "orange", "noon"], ["wide", "pink", "sunrise"],
];
export const Everyone: React.FC = () => {
  const u = useUnit();
  return (
    <Stage push={0.05}>
      <div style={{ display: "grid", gridTemplateColumns: "repeat(4, 1fr)", gap: 22 * u, width: 1640 * u }}>
        {LOOKS.map(([shape, colour, wall], i) => {
          const p = useIn(i * 18, SPRING.cardIn);
          return (
            <div key={i} style={{ height: 250 * u, borderRadius: 28 * u, background: WALL[wall], position: "relative", overflow: "hidden", opacity: Math.min(1, p * 1.4), scale: String(0.9 + 0.1 * p) }}>
              <div style={{ position: "absolute", top: 0, left: "50%", translate: "-50% 0", width: 250 * u, height: 54 * u, background: L.notch, borderRadius: `0 0 ${22 * u}px ${22 * u}px`, display: "grid", placeItems: "center" }}>
                <SvgEyes shape={shape} colour={colour} height={26 * u} gap={96 * u} blinks={[180 + (i % 4) * 18]} />
              </div>
            </div>
          );
        })}
      </div>
      <div style={{ marginTop: 60 * u }}>
        <Head text="Everyone's Blink looks different." size={84} delay={144} />
      </div>
      {LOOKS.map((_, i) => <Sfx key={i} name="pop" at={i * 18} volume={0.4} />)}
      <Sfx name="swoosh" at={144} volume={0.35} />
    </Stage>
  );
};

// 8. End (144)
export const End: React.FC = () => {
  const u = useUnit();
  return (
    <Stage push={0}>
      <BigNotch shape={MINE.shape} colour={MINE.colour} blinks={[72]} />
      <div style={{ marginTop: 120 * u, textAlign: "center" }}>
        <Head text="Blink" size={200} />
        <Line text="For your Mac's notch. Early access at blinkk.app" delay={36} size={40} />
      </div>
      <Sfx name="sparkle" at={0} volume={0.5} />
    </Stage>
  );
};

