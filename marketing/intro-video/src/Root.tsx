import { BlinkDaylight, DAYLIGHT_FRAMES } from "./BlinkDaylight";
import { Composition, Folder } from "remotion";
import { BlinkCut15, BlinkCut30 } from "./BlinkCuts";
import { BlinkForUsers, FOR_USERS_FRAMES } from "./BlinkForUsers";
import { BlinkIntro } from "./BlinkIntro";

export const RemotionRoot: React.FC = () => {
  return (
    <>
      <Composition
        id="BlinkIntro"
        component={BlinkIntro}
        durationInFrames={3600}
        fps={60}
        width={1920}
        height={1080}
      />
      <Composition
        id="BlinkIntroVertical"
        component={BlinkIntro}
        durationInFrames={3600}
        fps={60}
        width={1080}
        height={1920}
      />
      <Composition
        id="BlinkForUsers"
        component={BlinkForUsers}
        durationInFrames={FOR_USERS_FRAMES}
        fps={60}
        width={1920}
        height={1080}
      />
      <Composition
        id="BlinkForUsersVertical"
        component={BlinkForUsers}
        durationInFrames={FOR_USERS_FRAMES}
        fps={60}
        width={1080}
        height={1920}
      />
      <Composition
        id="BlinkDaylight"
        component={BlinkDaylight}
        durationInFrames={DAYLIGHT_FRAMES}
        fps={60}
        width={1920}
        height={1080}
      />
      <Folder name="Cuts">
        <Composition
          id="BlinkCut30"
          component={BlinkCut30}
          durationInFrames={1800}
          fps={60}
          width={1920}
          height={1080}
        />
        <Composition
          id="BlinkCut30Vertical"
          component={BlinkCut30}
          durationInFrames={1800}
          fps={60}
          width={1080}
          height={1920}
        />
        <Composition
          id="BlinkCut15"
          component={BlinkCut15}
          durationInFrames={900}
          fps={60}
          width={1920}
          height={1080}
        />
        <Composition
          id="BlinkCut15Vertical"
          component={BlinkCut15}
          durationInFrames={900}
          fps={60}
          width={1080}
          height={1920}
        />
      </Folder>
    </>
  );
};
