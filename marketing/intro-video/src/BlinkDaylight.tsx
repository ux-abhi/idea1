// "Daylight": the Blink for Users film in a light theme, 16:9, 60 s. The story is making Blink yours (eyes, widgets),
// then a day with it from sunrise to evening. Same track and beat grid as the other films (36-frame beats).
import { AbsoluteFill, Series } from "remotion";
import { Sfx } from "./kinetic";
import { Music } from "./Music";
import * as S from "./daylight/Scenes";

const SCENES: [React.FC, number][] = [
  [S.Open, 288], [S.Yours, 144], [S.EyesSettings, 576], [S.WidgetSettings, 432],
  [S.Morning, 288], [S.MeetingTime, 288], [S.Dictation, 288], [S.Ask, 288], [S.Evening, 288],
  [S.Private, 288], [S.Everyone, 288], [S.End, 144],
];
export const DAYLIGHT_FRAMES = SCENES.reduce((n, [, d]) => n + d, 0); // 3600

export const BlinkDaylight: React.FC = () => (
  <AbsoluteFill style={{ backgroundColor: "#F5F5F7" }}>
    <Series>
      {SCENES.map(([Scene, d], i) => (
        <Series.Sequence key={i} durationInFrames={d} premountFor={30}>
          <Scene />
        </Series.Sequence>
      ))}
    </Series>
    {SCENES.slice(1, -1).map((_, i) => {
      const at = SCENES.slice(0, i + 1).reduce((n, [, d]) => n + d, 0);
      return <Sfx key={i} name="whoosh" at={at - 6} volume={0.3} />;
    })}
    <Music jumpAt={3168} />
  </AbsoluteFill>
);
