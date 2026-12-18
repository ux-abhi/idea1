import { Icon, Scene, Sfx, Sub, Words } from "../kinetic";
import { BEAT, C, useIn, useUnit } from "../theme";

// 55.8–57.6s: the trust promise.
export const Private: React.FC<{ title?: string; sub?: string }> = ({
  title = "Your server. Your keys.",
  sub = "Nothing is sent without your OK.",
}) => {
  const u = useUnit();
  const lock = useIn(0);
  return (
    <Scene>
      <div style={{ opacity: lock, marginBottom: 24 * u }}>
        <Icon name="lock" size={90 * u} color={C.green} />
      </div>
      <Words text={title} size={110} />
      <Sub text={sub} delay={BEAT} />
      <Sfx name="clunk" at={4} volume={0.7} />
      <Sfx name="swoosh" at={BEAT} volume={0.35} />
    </Scene>
  );
};
