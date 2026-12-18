import { Notch, Scene, Screen, Sfx, Words } from "../../kinetic";
import { C, SPRING, useIn, useUnit } from "../../theme";
import { Tabs } from "./Todo";

// Today: the widgets the user picked, in a bento.
export const Widgets = () => {
  const u = useUnit();
  const open = useIn(40, SPRING.open);
  return (
    <Scene>
      <Screen />
      <Notch open={open} width={900} height={520}>
        <Tabs active="Today" />
        <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 14 * u }}>
          <Card at={60} wide>
            <Small>Next up · in 25 min</Small>
            <div style={{ display: "flex", alignItems: "center" }}>
              <Big>Design review</Big>
              <div style={{ marginLeft: "auto", padding: `${8 * u}px ${20 * u}px`, borderRadius: 99, background: C.blue, fontSize: 22 * u, fontWeight: 600 }}>Join</div>
            </div>
          </Card>
          <Card at={68}>
            <Small>Playing</Small>
            <Big>Nothing playing</Big>
            <Small>Music and Spotify show here</Small>
          </Card>
          <Card at={76}>
            <Small color={C.orange}>Remind · in 40 min</Small>
            <Big>Call the landlord</Big>
            <Small>15:00</Small>
          </Card>
          <Card at={84} wide>
            <div style={{ display: "flex", justifyContent: "space-around" }}>
              <Gauge label="Battery" value={0.82} color={C.green} at={90} />
              <Gauge label="Memory" value={0.61} color={C.blue} at={96} />
              <Gauge label="CPU" value={0.18} color={C.orange} at={102} />
            </div>
          </Card>
        </div>
      </Notch>
      <div style={{ position: "absolute", bottom: 90 * u }}>
        <Words text="Your notch, your widgets." size={76} delay={110} />
      </div>
      <Sfx name="open" at={40} volume={0.55} />
      {[60, 68, 76, 84].map((at) => (
        <Sfx key={at} name="pop" at={at} volume={0.3} />
      ))}
      <Sfx name="swoosh" at={110} volume={0.35} />
    </Scene>
  );
};

const Card: React.FC<{ at: number; wide?: boolean; children: React.ReactNode }> = ({ at, wide, children }) => {
  const u = useUnit();
  const p = useIn(at, SPRING.cardIn);
  return (
    <div
      style={{
        gridColumn: wide ? "1 / -1" : undefined,
        display: "grid",
        gap: 4 * u,
        padding: `${16 * u}px ${20 * u}px`,
        borderRadius: 20 * u,
        background: `linear-gradient(${C.tileEdge}, ${C.tile})`,
        opacity: Math.min(1, p * 1.4),
        scale: String(0.9 + 0.1 * p),
      }}
    >
      {children}
    </div>
  );
};
const Small: React.FC<{ color?: string; children: React.ReactNode }> = ({ color = C.gray, children }) => {
  const u = useUnit();
  return <div style={{ fontSize: 20 * u, color, fontWeight: 500 }}>{children}</div>;
};
const Big: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const u = useUnit();
  return <div style={{ fontSize: 30 * u, fontWeight: 600 }}>{children}</div>;
};
const Gauge: React.FC<{ label: string; value: number; color: string; at: number }> = ({ label, value, color, at }) => {
  const u = useUnit();
  const p = useIn(at);
  const r = 40;
  return (
    <div style={{ display: "flex", alignItems: "center", gap: 14 * u }}>
      <svg width={54 * u} height={54 * u} viewBox="-50 -50 100 100">
        <circle r={r} fill="none" stroke={C.line} strokeWidth={12} />
        <circle r={r} fill="none" stroke={color} strokeWidth={12} strokeLinecap="round" strokeDasharray={2 * Math.PI * r} strokeDashoffset={2 * Math.PI * r * (1 - value * p)} transform="rotate(-90)" />
      </svg>
      <div>
        <div style={{ fontSize: 26 * u, fontWeight: 600 }}>{Math.round(value * 100 * p)}%</div>
        <div style={{ fontSize: 18 * u, color: C.gray }}>{label}</div>
      </div>
    </div>
  );
};
