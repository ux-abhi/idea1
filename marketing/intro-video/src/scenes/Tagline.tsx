import { Scene, Sfx, Sub, Words } from "../kinetic";
import { C } from "../theme";

// 9.6–12s: what it is, in one line.
export const Tagline: React.FC<{ sub?: string }> = ({
  sub = "Powered by Claude.",
}) => (
  <Scene>
    <Words text="A personal assistant" size={110} />
    <Words
      text="that lives in your notch."
      size={110}
      delay={10}
      accent={{ "notch.": C.blue }}
    />
    <Sub text={sub} delay={40} />
    <Sfx name="swoosh" at={0} volume={0.5} />
    <Sfx name="tick" at={40} volume={0.35} />
  </Scene>
);
