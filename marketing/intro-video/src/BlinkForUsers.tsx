import { TransitionSeries } from "@remotion/transitions";
import { useVideoConfig } from "remotion";
import { C } from "./theme";
import { Music } from "./Music";
import { Ask } from "./scenes/Ask";
import { Burst } from "./scenes/Burst";
import { Clipboard } from "./scenes/Clipboard";
import { Day } from "./scenes/Day";
import { End } from "./scenes/End";
import { Hook } from "./scenes/Hook";
import { Meet } from "./scenes/Meet";
import { NotchWake } from "./scenes/NotchWake";
import { Private } from "./scenes/Private";
import { Tagline } from "./scenes/Tagline";
import { Dictate } from "./scenes/users/Dictate";
import { HabitWeek } from "./scenes/users/HabitWeek";
import { Notes } from "./scenes/users/Notes";
import { Todo } from "./scenes/users/Todo";
import { Widgets } from "./scenes/users/Widgets";
import { Yours } from "./scenes/users/Yours";

// Blink for Users (the notch edition), 60 s on the same track and beat grid as BlinkIntro: 100 beats of 36 frames.
// Pocket's title still rides the breakdown (31.2 s) and ⌃⌥V lands on the drop; the end card on the final hit (57.6 s).
const SCENES: { name: string; frames: number; el: React.ReactNode }[] = [
  { name: "Notch wakes", frames: 144, el: <NotchWake /> },
  { name: "Hook", frames: 288, el: <Hook /> },
  { name: "Meet Blink", frames: 144, el: <Meet /> },
  { name: "Tagline", frames: 144, el: <Tagline sub="Your day, one glance up." /> },
  { name: "Ask", frames: 288, el: <Ask reply="Design review at 2 pm on Google Meet, gym at 6. Two to-dos left." /> },
  { name: "To-do", frames: 288, el: <Todo /> },
  { name: "Notes", frames: 288, el: <Notes /> },
  { name: "Dictation", frames: 288, el: <Dictate /> },
  { name: "Pocket", frames: 612, el: <Clipboard /> },
  { name: "Day", frames: 144, el: <Day /> },
  { name: "Habits", frames: 252, el: <HabitWeek /> },
  { name: "Widgets", frames: 180, el: <Widgets /> },
  { name: "Make it yours", frames: 144, el: <Yours /> },
  {
    name: "Much more",
    frames: 144,
    el: (
      <Burst
        words={[
          { word: "Reminders", color: C.orange },
          { word: "Focus timer", color: C.text },
          { word: "Google Meet", color: C.mint },
          { word: "Music", color: C.pink },
          { word: "Calendar", color: C.text },
          { word: "Pocket", color: C.blue },
        ]}
      />
    ),
  },
  { name: "Private", frames: 108, el: <Private title="Your Mac. Your apps." sub="No Blink server holding your day." /> },
  { name: "End card", frames: 144, el: <End status="Early access" /> },
];

export const BlinkForUsers = () => {
  const { fps } = useVideoConfig();
  return (
    <>
      <Music jumpAt={3168} />
      <TransitionSeries>
        {SCENES.map((s) => (
          <TransitionSeries.Sequence key={s.name} name={s.name} durationInFrames={s.frames} premountFor={fps}>
            {s.el}
          </TransitionSeries.Sequence>
        ))}
      </TransitionSeries>
    </>
  );
};

export const FOR_USERS_FRAMES = SCENES.reduce((n, s) => n + s.frames, 0);
