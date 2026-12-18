import { useCurrentFrame } from "remotion";
import { Caption, Scene, Sfx, Words } from "../../kinetic";
import { C, fontFamily, SPRING, useIn, useUnit } from "../../theme";

// The app's habit grid: one row per habit, a box per day; a kept day fills in its colour, days in a row join up.
// 1 kept, 0 open, -1 skipped (skips never break anything). Thursday is today; the weekend is still to come.
const HABITS = [
  { name: "Read 20 minutes", color: C.orange, week: [1, 1, 0, 1] },
  { name: "Drink water", color: C.blue, week: [1, 1, 1, 1] },
  { name: "Gym", color: C.green, week: [1, -1, 1, 1] },
];
const DAYS = ["M", "T", "W", "T", "F", "S", "S"];
const EVERY = 6; // frames between boxes filling, row by row

export const HabitWeek = () => {
  const u = useUnit();
  const cell = 62 * u;
  let n = 0;
  return (
    <Scene>
      <Words text="Habits, one box a day." size={110} />
      <div style={{ marginTop: 56 * u, fontFamily, color: C.text }}>
        <div style={{ display: "grid", gridTemplateColumns: `${330 * u}px repeat(7, ${cell}px)`, gap: `0 ${18 * u}px`, color: C.gray, fontSize: 24 * u, textAlign: "center", marginBottom: 14 * u }}>
          <span />
          {DAYS.map((d, i) => (
            <span key={i} style={{ color: i === 3 ? C.text : C.gray, fontWeight: i === 3 ? 600 : 400 }}>{d}</span>
          ))}
        </div>
        {HABITS.map((h) => (
          <div key={h.name} style={{ display: "grid", gridTemplateColumns: `${330 * u}px repeat(7, ${cell}px)`, gap: `0 ${18 * u}px`, alignItems: "center", marginTop: 20 * u }}>
            <div style={{ display: "flex", alignItems: "center", gap: 16 * u, fontSize: 32 * u, fontWeight: 600 }}>
              <div style={{ width: 52 * u, height: 52 * u, borderRadius: 14 * u, display: "grid", placeItems: "center", color: h.color, background: `${h.color}29`, fontSize: 26 * u, fontWeight: 700 }}>
                {h.name[0]}
              </div>
              {h.name}
            </div>
            {DAYS.map((_, d) => {
              const v = h.week[d] ?? 2; // 2: later this week
              const at = v === 1 ? 30 + n++ * EVERY : 0;
              return <Box key={d} color={h.color} kept={v === 1} skipped={v === -1} later={v === 2} at={at} joined={d > 0 && v === 1 && h.week[d - 1] === 1} cell={cell} />;
            })}
          </div>
        ))}
      </div>
      <Caption text="Miss a day? Nothing breaks." from={170} to={252} />
      <Sfx name="swoosh" at={0} volume={0.5} />
      {Array.from({ length: n }, (_, i) => (
        <Sfx key={i} name="pop" at={30 + i * EVERY} volume={0.22} />
      ))}
      <Sfx name="chime" at={30 + n * EVERY} volume={0.4} />
    </Scene>
  );
};

const Box: React.FC<{ color: string; kept: boolean; skipped: boolean; later: boolean; at: number; joined: boolean; cell: number }> = ({
  color,
  kept,
  skipped,
  later,
  at,
  joined,
  cell,
}) => {
  const u = useUnit();
  const frame = useCurrentFrame();
  const fill = useIn(at, SPRING.content);
  const on = kept && frame >= at;
  const size = 44 * u;
  return (
    <div style={{ position: "relative", width: cell, height: cell, display: "grid", placeItems: "center" }}>
      {joined && on && (
        <div style={{ position: "absolute", right: cell / 2 + size / 2, width: cell - size + 18 * u, height: 4 * u, background: color, opacity: fill }} />
      )}
      <div
        style={{
          width: size,
          height: size,
          borderRadius: 13 * u,
          background: on ? color : `${color}2E`,
          opacity: later ? 0.45 : 1,
          scale: on ? String(0.7 + 0.3 * fill) : "1",
          boxShadow: on ? `0 0 ${24 * u}px ${color}88` : undefined,
          display: "grid",
          placeItems: "center",
        }}
      >
        {skipped && <div style={{ width: 18 * u, height: 4 * u, borderRadius: 2 * u, background: C.gray }} />}
      </div>
    </div>
  );
};
