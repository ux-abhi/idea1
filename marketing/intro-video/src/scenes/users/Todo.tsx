import { interpolate, useCurrentFrame } from "remotion";
import { Caption, Icon, Notch, Scene, Screen, Sfx, Sub, TitleOut, Typed, Words } from "../../kinetic";
import { C, SPRING, useIn, useUnit } from "../../theme";

const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;

// To-do: one list for tasks and reminders. A row ticks off; a new one typed with a time gets a bell.
export const Todo = () => {
  const u = useUnit();
  const frame = useCurrentFrame();
  const open = useIn(84, SPRING.open);
  const tick = useIn(150, SPRING.content);
  const added = useIn(214, SPRING.cardIn);
  return (
    <Scene>
      <TitleOut at={66}>
        <Words text="One to-do list." />
        <Sub text="Give it a time, and it reminds you." />
      </TitleOut>
      {frame >= 72 && (
        <>
          <Screen delay={72} />
          <Notch open={open} width={880} height={430}>
            <Tabs active="To-do" />
            <Row title="Design review" meta="14:00 · Google Meet" dot={C.blue} />
            <Row title="Send the deck to Sam" meta="Today" done={tick} />
            <Row title="Buy oat milk" meta="Tomorrow" />
            <div style={{ opacity: added, translate: `0 ${(1 - added) * 16 * u}px` }}>
              <Row
                title={frame < 214 ? "" : "Call the landlord"}
                meta="15:00"
                bell
              />
            </div>
            <div
              style={{
                marginTop: 12 * u,
                padding: `${10 * u}px ${16 * u}px`,
                borderRadius: 14 * u,
                background: C.tile,
                fontSize: 24 * u,
                color: frame < 176 ? C.gray : C.text,
                opacity: interpolate(frame, [176, 180, 210, 214], [0.6, 1, 1, 0], clamp),
              }}
            >
              {frame < 176 ? "Add a to-do" : <Typed text="Call the landlord at 3" from={176} every={2} caret />}
            </div>
          </Notch>
          <Caption text="Saved in Apple Reminders." from={226} to={288} accent={{ Reminders: C.orange }} />
          <Sfx name="swoosh" at={0} volume={0.5} />
          <Sfx name="open" at={84} volume={0.55} />
          <Sfx name="chime" at={150} volume={0.45} />
          <Sfx name="pop" at={214} volume={0.5} />
        </>
      )}
    </Scene>
  );
};

/** The notch's tab row, the active tab in a glass pill. Nothing sits in the camera's spot: tabs start below it. */
export const Tabs: React.FC<{ active: string }> = ({ active }) => {
  const u = useUnit();
  return (
    <div style={{ display: "flex", gap: 8 * u, marginTop: 30 * u, marginBottom: 14 * u, fontSize: 21 * u }}>
      {["Today", "To-do", "Notes", "Habits", "Timer", "Pocket"].map((t) => (
        <div
          key={t}
          style={{
            padding: `${6 * u}px ${14 * u}px`,
            borderRadius: 999,
            background: t === active ? "rgba(255,255,255,0.14)" : "transparent",
            color: t === active ? C.text : C.gray,
            fontWeight: 500,
          }}
        >
          {t}
        </div>
      ))}
    </div>
  );
};

const Row: React.FC<{ title: string; meta: string; dot?: string; done?: number; bell?: boolean }> = ({
  title,
  meta,
  dot,
  done = 0,
  bell = false,
}) => {
  const u = useUnit();
  return (
    <div
      style={{
        display: "flex",
        alignItems: "center",
        gap: 16 * u,
        padding: `${10 * u}px ${14 * u}px`,
        marginTop: 8 * u,
        borderRadius: 14 * u,
        background: C.tile,
        opacity: 1 - done * 0.45,
      }}
    >
      {dot ? (
        <div style={{ width: 14 * u, height: 14 * u, margin: 5 * u, borderRadius: 99, background: dot }} />
      ) : (
        <div
          style={{
            width: 24 * u,
            height: 24 * u,
            borderRadius: 99,
            boxShadow: `inset 0 0 0 ${2 * u}px ${C.gray}`,
            background: done > 0.5 ? C.green : "transparent",
            scale: String(1 + Math.sin(done * Math.PI) * 0.25),
          }}
        />
      )}
      <div style={{ flex: 1, fontSize: 26 * u, fontWeight: 500, textDecoration: done > 0.5 ? "line-through" : undefined }}>
        {title}
      </div>
      <div style={{ display: "flex", alignItems: "center", gap: 6 * u, fontSize: 22 * u, color: bell ? C.orange : C.gray, fontWeight: bell ? 600 : 400 }}>
        {bell && <Icon name="bell" size={22 * u} color={C.orange} />}
        {meta}
      </div>
    </div>
  );
};
