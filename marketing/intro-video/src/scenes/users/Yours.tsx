import { Eyes, Scene, Sfx, Sub, Words } from "../../kinetic";
import { SPRING, useIn, useUnit } from "../../theme";

const MOODS = ["idle", "headsup", "done", "important"] as const;

// Make it yours: the eyes in each of their moods, one after another.
export const Yours = () => {
  const u = useUnit();
  return (
    <Scene>
      <Words text="Make it yours." size={120} />
      <div style={{ display: "flex", gap: 60 * u, marginTop: 50 * u }}>
        {MOODS.map((m, i) => (
          <Pop key={m} at={24 + i * 9}>
            <Eyes mood={m} width={150 * u} blinks={[90 + i * 6]} />
          </Pop>
        ))}
      </div>
      <Sub text="Eyes, widgets and shortcuts." delay={60} />
      {MOODS.map((m, i) => (
        <Sfx key={m} name="pop" at={24 + i * 9} volume={0.3} />
      ))}
    </Scene>
  );
};

const Pop: React.FC<{ at: number; children: React.ReactNode }> = ({ at, children }) => {
  const p = useIn(at, SPRING.cardIn);
  return <div style={{ opacity: Math.min(1, p * 1.5), scale: String(0.6 + 0.4 * p) }}>{children}</div>;
};
