import { useCurrentFrame } from "remotion";
import { Caption, Icon, Notch, Scene, Screen, Sfx, Sub, TitleOut, Typed, Words } from "../../kinetic";
import { C, fontFamily, SPRING, useIn, useUnit } from "../../theme";
import { Tabs } from "./Todo";

const NOTE = "Lisbon: book the tram tour.";

// Notes: written in the notch, and the same note appears in Apple Notes, in the Blink folder.
export const Notes = () => {
  const u = useUnit();
  const frame = useCurrentFrame();
  const open = useIn(84, SPRING.open);
  const apple = useIn(196, SPRING.cardIn);
  return (
    <Scene>
      <TitleOut at={66}>
        <Words text="Notes that stay safe." />
        <Sub text="Even if you lose your Mac." />
      </TitleOut>
      {frame >= 72 && (
        <>
          <Screen delay={72} />
          <Notch open={open} width={880} height={300}>
            <Tabs active="Notes" />
            <div
              style={{
                padding: `${16 * u}px ${18 * u}px`,
                borderRadius: 16 * u,
                background: C.tile,
                fontSize: 28 * u,
                lineHeight: 1.4,
                minHeight: 110 * u,
              }}
            >
              <Typed text={NOTE} from={110} every={2} caret={frame < 190} />
            </div>
          </Notch>
          {/* Apple Notes: a light window, the way Notes looks, with the Blink folder selected. */}
          <div
            style={{
              position: "absolute",
              top: 430 * u,
              display: "flex",
              width: 820 * u,
              height: 230 * u,
              borderRadius: 22 * u,
              overflow: "hidden",
              background: "#FFFFFF",
              fontFamily,
              opacity: Math.min(1, apple * 1.4),
              translate: `0 ${(1 - apple) * 60 * u}px`,
              boxShadow: `0 ${30 * u}px ${80 * u}px rgba(0,0,0,0.5)`,
            }}
          >
            <div style={{ width: 230 * u, background: "#F2F2F7", padding: 20 * u, fontSize: 22 * u, color: "#3C3C43" }}>
              <div style={{ fontWeight: 600, color: "#8E8E93", fontSize: 18 * u, marginBottom: 12 * u }}>iCloud</div>
              <div style={{ display: "flex", alignItems: "center", gap: 10 * u, padding: `${8 * u}px ${12 * u}px`, borderRadius: 10 * u, background: "#FFD60A", color: "#000", fontWeight: 600 }}>
                <Icon name="note" size={24 * u} color="#000" /> Blink
              </div>
              <div style={{ padding: `${8 * u}px ${12 * u}px` }}>Notes</div>
            </div>
            <div style={{ flex: 1, padding: 26 * u, color: "#000" }}>
              <div style={{ fontSize: 30 * u, fontWeight: 700 }}>Lisbon</div>
              <div style={{ fontSize: 24 * u, color: "#3C3C43", marginTop: 8 * u }}>book the tram tour.</div>
              <div style={{ fontSize: 18 * u, color: "#8E8E93", marginTop: 16 * u }}>Just now · Synced with iCloud</div>
            </div>
          </div>
          <Caption text="Saved in Apple Notes." from={230} to={288} accent={{ Notes: C.yellow }} />
          <Sfx name="swoosh" at={0} volume={0.5} />
          <Sfx name="open" at={84} volume={0.55} />
          <Sfx name="whoosh" at={192} volume={0.4} />
          <Sfx name="chime" at={210} volume={0.4} />
        </>
      )}
    </Scene>
  );
};
