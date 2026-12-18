// Blink's eyes drawn in SVG, in every shape and colour Settings › Blink's Eyes offers (EyeStyle.swift), so the film
// can change them live. Two eyes either side of the camera; the gap between them stays empty.
import { interpolate, useCurrentFrame } from "remotion";

export type Shape = "pill" | "round" | "wide" | "square" | "cat" | "diamond" | "heart" | "star";
export const SHAPES: Shape[] = ["pill", "round", "wide", "square", "cat", "diamond", "heart", "star"];
export const COLOURS = { mood: "#FFFFFF", white: "#FFFFFF", blue: "#0A84FF", green: "#30D158", pink: "#FF375F", orange: "#FF9F0A" };
export type Colour = keyof typeof COLOURS;
const RATIO: Record<Shape, number> = { pill: 0.6, round: 0.85, wide: 1.1, square: 0.85, cat: 0.5, diamond: 0.8, heart: 1.05, star: 1.05 };

const path = (s: Shape, w: number, h: number) => {
  const mx = w / 2, my = h / 2;
  switch (s) {
    case "pill":
    case "wide": {
      const r = Math.min(w, h) / 2;
      return `M${r} 0 H${w - r} A${r} ${r} 0 0 1 ${w} ${r} V${h - r} A${r} ${r} 0 0 1 ${w - r} ${h} H${r} A${r} ${r} 0 0 1 0 ${h - r} V${r} A${r} ${r} 0 0 1 ${r} 0 Z`;
    }
    case "round":
      return `M0 ${my} A${mx} ${my} 0 1 0 ${w} ${my} A${mx} ${my} 0 1 0 0 ${my} Z`;
    case "square": {
      const r = Math.min(w, h) * 0.22;
      return `M${r} 0 H${w - r} Q${w} 0 ${w} ${r} V${h - r} Q${w} ${h} ${w - r} ${h} H${r} Q0 ${h} 0 ${h - r} V${r} Q0 0 ${r} 0 Z`;
    }
    case "cat":
      return `M${mx} 0 Q${w * 1.15} ${my} ${mx} ${h} Q${-w * 0.15} ${my} ${mx} 0 Z`;
    case "diamond":
      return `M${mx} 0 L${w} ${my} L${mx} ${h} L0 ${my} Z`;
    case "heart":
      return `M${mx} ${h} C${mx - w * 0.1} ${h - h * 0.2} 0 ${h * 0.6} 0 ${h * 0.3} A${w * 0.25} ${w * 0.25} 0 0 1 ${mx} ${h * 0.3} A${w * 0.25} ${w * 0.25} 0 0 1 ${w} ${h * 0.3} C${w} ${h * 0.6} ${mx + w * 0.1} ${h - h * 0.2} ${mx} ${h} Z`;
    case "star": {
      const o = Math.min(w, h) / 2, i = o * 0.45;
      return Array.from({ length: 10 }, (_, k) => {
        const a = (k * Math.PI) / 5 - Math.PI / 2, r = k % 2 ? i : o;
        return `${k ? "L" : "M"}${mx + Math.cos(a) * r} ${my + Math.sin(a) * r}`;
      }).join(" ") + " Z";
    }
  }
};

/** The pair of eyes. `height` is one eye's height; `gap` the camera's width between them. */
export const SvgEyes: React.FC<{ shape?: Shape; colour?: Colour; height: number; gap: number; blinks?: number[]; style?: React.CSSProperties }> = ({
  shape = "pill",
  colour = "white",
  height,
  gap,
  blinks = [],
  style,
}) => {
  const frame = useCurrentFrame();
  const lid = blinks.reduce((o, at) => Math.min(o, interpolate(frame, [at, at + 4, at + 9], [1, 0.08, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" })), 1);
  const w = height * RATIO[shape];
  const fill = COLOURS[colour];
  const eye = (
    <svg width={w} height={height} viewBox={`0 0 ${w} ${height}`} style={{ overflow: "visible", scale: `1 ${lid}`, filter: `drop-shadow(0 0 ${height * 0.18}px ${fill}AA)` }}>
      <path d={path(shape, w, height)} fill={fill} />
    </svg>
  );
  return (
    <div style={{ display: "flex", alignItems: "center", gap, ...style }}>
      {eye}
      {eye}
    </div>
  );
};
