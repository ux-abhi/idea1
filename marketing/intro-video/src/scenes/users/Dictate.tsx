import { interpolate, useCurrentFrame } from "remotion";
import { Caption, Eyes, Keys, Notch, Scene, Screen, Sfx, Sub, TitleOut, Words } from "../../kinetic";
import { C, fontFamily, SPRING, useIn, useUnit } from "../../theme";

const SAID = "Haan, kal ki meeting ke baad main deck bhej dunga. Let's finalise the plan, theek hai?";

// Dictation: ⌃⌥D in any app, Blink listens in the notch, and the words land where the cursor was, already tidied.
export const Dictate = () => {
  const u = useUnit();
  const frame = useCurrentFrame();
  const listen = useIn(112, SPRING.open);
  const done = frame >= 190;
  const win = useIn(72, SPRING.cardIn);
  const shown = Math.max(0, Math.min(SAID.length, Math.floor((frame - 192) * 2.4)));
  return (
    <Scene>
      <TitleOut at={66}>
        <Words text="Say it. Blink types it." />
        <Sub text="In any app." />
      </TitleOut>
      {frame >= 72 && (
        <>
          <Screen delay={72} />
          <Notch open={done ? 0 : listen} width={420} height={120}>
            <div style={{ display: "flex", alignItems: "center", gap: 18 * u, marginTop: 26 * u }}>
              <Eyes width={70 * u} mood="headsup" />
              <Wave />
              <div style={{ fontSize: 22 * u, color: C.mint }}>Listening</div>
            </div>
          </Notch>
          {/* A message window in some app: the text arrives where the cursor is. */}
          <div
            style={{
              width: 900 * u,
              padding: `${24 * u}px ${30 * u}px`,
              borderRadius: 22 * u,
              background: `linear-gradient(${C.tileEdge}, ${C.tile})`,
              fontFamily,
              color: C.text,
              opacity: win,
              translate: `0 ${(1 - win) * 30 * u + 60 * u}px`,
            }}
          >
            <div style={{ fontSize: 22 * u, color: C.gray }}>To: Sam</div>
            <div style={{ fontSize: 32 * u, lineHeight: 1.4, marginTop: 10 * u, minHeight: 92 * u }}>
              {SAID.slice(0, shown)}
              <span style={{ color: C.mint, opacity: frame % 30 < 16 ? 1 : 0 }}>|</span>
            </div>
          </div>
          <Keys
            keys={["⌃", "⌥", "D"]}
            delay={80}
            press={108}
            style={{
              position: "absolute",
              bottom: 120 * u,
              opacity: interpolate(frame, [80, 92, 124, 140], [0, 1, 1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" }),
            }}
          />
          <Caption text="English, Hindi, or both." from={232} to={288} accent={{ "both.": C.mint }} />
          <Sfx name="swoosh" at={0} volume={0.5} />
          <Sfx name="tap" at={108} volume={0.7} />
          <Sfx name="rise" at={112} volume={0.35} />
          <Sfx name="pop" at={192} volume={0.5} />
        </>
      )}
    </Scene>
  );
};

/** A voice level: bars that move like someone talking. */
const Wave = () => {
  const u = useUnit();
  const frame = useCurrentFrame();
  return (
    <div style={{ display: "flex", alignItems: "center", gap: 5 * u, height: 40 * u }}>
      {Array.from({ length: 12 }, (_, i) => (
        <div
          key={i}
          style={{
            width: 5 * u,
            borderRadius: 3 * u,
            background: C.mint,
            height: (8 + 28 * Math.abs(Math.sin(frame / 5 + i * 0.9) * Math.cos(frame / 11 + i))) * u,
          }}
        />
      ))}
    </div>
  );
};
