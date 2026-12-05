import { useCallback, useEffect, useRef, type ReactNode } from "react";
import { Image, View, useRootContext, type ViewRef } from "./native";
import {
  Action,
  Icon,
  Label,
  center,
  gradient,
  row,
  type IconName,
  type Layout,
} from "./ui";
import { Odometer, reduceMotion } from "./motion";
import { faces } from "./ui";
const heartIcon = require("./assets/icons3d/heart.png");
const coinIcon = require("./assets/icons3d/coin.png");
const flameIcon = require("./assets/icons3d/flame.png");
const dropIcon = require("./assets/icons3d/drop.png");
const shieldIcon = require("./assets/icons3d/shield.png");
const boltIcon = require("./assets/icons3d/bolt.png");
const starIcon = require("./assets/icons3d/star.png");
const orbHeart = require("./assets/icons3d/orb-heart.png");
const orbCoin = require("./assets/icons3d/orb-coin.png");
const orbFlame = require("./assets/icons3d/orb-flame.png");
const orbDrop = require("./assets/icons3d/orb-drop.png");
const orbAttack = require("./assets/icons3d/orb-attack.png");
const orbDefense = require("./assets/icons3d/orb-defense.png");
const orbMagic = require("./assets/icons3d/orb-magic.png");
const tabYou = require("./assets/ui2d/tab-you.png");
const tabYouOn = require("./assets/ui2d/tab-you-on.png");
const tabTalents = require("./assets/ui2d/tab-talents.png");
const tabTalentsOn = require("./assets/ui2d/tab-talents-on.png");
const tabHistory = require("./assets/ui2d/tab-history.png");
const tabHistoryOn = require("./assets/ui2d/tab-history-on.png");
const tabVoyage = require("./assets/ui2d/tab-voyage.png");
const tabVoyageOn = require("./assets/ui2d/tab-voyage-on.png");
const tabDiary = require("./assets/ui2d/tab-diary.png");
const tabDiaryOn = require("./assets/ui2d/tab-diary-on.png");
const backdropImage = require("./assets/ui2d/backdrop.jpg");
const sealImage = require("./assets/ui2d/seal.png");

// Blender-rendered game icons (tools/blender/icons.py).
export const icons3d = {
  heart: heartIcon,
  coin: coinIcon,
  flame: flameIcon,
  drop: dropIcon,
  shield: shieldIcon,
  bolt: boltIcon,
  star: starIcon,
  "orb-heart": orbHeart,
  "orb-coin": orbCoin,
  "orb-flame": orbFlame,
  "orb-drop": orbDrop,
  "orb-attack": orbAttack,
  "orb-defense": orbDefense,
  "orb-magic": orbMagic,
};
export type Icon3D = keyof typeof icons3d;

// Blender-rendered 2D art (tools/blender/ui2d.py): tab glyphs, the room backdrop, the rune seal.
export const tabGlyphs = {
  you: [tabYou, tabYouOn],
  talents: [tabTalents, tabTalentsOn],
  history: [tabHistory, tabHistoryOn],
  voyage: [tabVoyage, tabVoyageOn],
  diary: [tabDiary, tabDiaryOn],
} as const;
export type TabGlyph = keyof typeof tabGlyphs;
export const seal = sealImage;

/** The room behind every screen: haze from a lamp above, faint shafts, drifting bokeh. */
export function Backdrop({ width, height }: { width: number; height: number }) {
  return (
    <View
      layout={{ position: "absolute", left: 0, top: 0, width, height }}
      style={{ background: rpg.abyss }}
    >
      <Image
        image={backdropImage}
        resizeMode="cover"
        layout={{ position: "absolute", left: 0, top: 0, width, height }}
      />
      {/* The concept's room is darker up top: dim the lamp haze to its level. */}
      <View
        layout={{ position: "absolute", left: 0, top: 0, width, height }}
        style={{
          background: {
            ...gradient(
              ["#050F18D0", "#050F189A", "#050F1830", "#050F1800"],
              [0, 0.42, 0.75, 1],
            ),
            start: { x: 0.5, y: 0 },
            end: { x: 0.5, y: 1 },
          },
        }}
      />
    </View>
  );
}

// Deep sea at night: navy surfaces, azure light, gold for anything you own.
export const rpg = {
  sky: "#0C1F2F",
  abyss: "#050D16",
  panel: "#0F2537",
  panelDeep: "#0A1A28",
  card: "#11283B",
  cardDeep: "#0B1B29",
  line: "#1C3E57",
  lineBright: "#2C6A90",
  azure: "#2EA8FF",
  azureSoft: "#7FD0FF",
  gold: "#F6C453",
  text: "#EAF6FF",
  muted: "#8FAEC4",
} as const;

export type Rect = { left: number; top: number; width: number; height: number };

const vertical = { start: { x: 0.5, y: 0 }, end: { x: 0.5, y: 1 } };
export const fills = {
  page: { ...gradient([rpg.sky, rpg.abyss]), ...vertical },
  card: { ...gradient([rpg.card, rpg.cardDeep]), ...vertical },
  panel: { ...gradient([rpg.panel, rpg.panelDeep]), ...vertical },
  azure: {
    ...gradient(["#5CCBFF", "#2EA8FF", "#1A84E4"], [0, 0.5, 1]),
    start: { x: 0.3, y: 0 },
    end: { x: 0.7, y: 1 },
  },
  steel: { ...gradient(["#627F94", "#475F72"]), ...vertical },
  ember: {
    ...gradient(["#FF8452", "#F04A30", "#C92B20"], [0, 0.5, 1]),
    start: { x: 0.3, y: 0 },
    end: { x: 0.7, y: 1 },
  },
};

export function useScreenFrame() {
  const root = useRootContext();
  return root.view.getFrame();
}

/** Springs a view up and back whenever `key` changes after the first render. */
export function usePop(key: unknown, amount = 1.1) {
  const ref = useRef<ViewRef | null>(null);
  const first = useRef(true);
  useEffect(() => {
    if (first.current) {
      first.current = false;
      return;
    }
    const v = ref.current;
    if (!v || reduceMotion()) return;
    v.setScale(amount, amount, 1);
    v.animateSpring(0.42, 0.55, () => v.setScale(1, 1, 1)).startAnimation();
  }, [key, amount]);
  return ref;
}

export function Icon3DImage({
  name,
  size,
  layout,
}: {
  name: Icon3D;
  size: number;
  layout?: Layout;
}) {
  return (
    <Image
      image={icons3d[name]}
      resizeMode="contain"
      layout={{ width: size, height: size, ...layout }}
    />
  );
}

export function IconButton({
  icon,
  onPress,
  boxed = false,
  layout,
}: {
  icon: IconName;
  onPress: () => void;
  boxed?: boolean;
  layout?: Layout;
}) {
  return (
    <Action
      layout={{ width: 44, height: 44, ...center, ...layout }}
      onPress={onPress}
    >
      <View
        layout={{
          width: boxed ? 40 : 44,
          height: boxed ? 40 : 44,
          ...center,
          borderWidth: boxed ? 1 : 0,
        }}
        style={
          boxed
            ? {
                cornerRadius: 20,
                background: {
                  ...gradient(["#0F2232", "#0A1824"]),
                  start: { x: 0.5, y: 0 },
                  end: { x: 0.5, y: 1 },
                },
                borderColor: "#11283A",
              }
            : undefined
        }
      >
        <Icon name={icon} size={boxed ? 17 : 22} color={rpg.text} />
      </View>
    </Action>
  );
}

/** A stat pill: a Blender badge riding the pill's left end and a rolling value. */
export function Chip({
  icon,
  value,
  width,
  height = 32,
}: {
  icon: Icon3D;
  value: string;
  width: number;
  height?: number;
}) {
  const pop = usePop(value, 1.08);
  // The orb render has a soft margin: drawn at this size its disc sits 4 pt inside the pill.
  const badge = height + 2;
  return (
    <View ref={pop} layout={{ width, height, ...row }}>
      {/* One self-contained pill; the orb sits inside its left cap, the value centres in the rest. */}
      <View
        layout={{
          position: "absolute",
          left: 0,
          right: 0,
          top: 0,
          bottom: 0,
          borderWidth: 1,
        }}
        style={{
          cornerRadius: height / 2,
          background: {
            ...gradient(["#12293B", "#0B1B29"]),
            start: { x: 0.5, y: 0 },
            end: { x: 0.5, y: 1 },
          },
          borderColor: "#17354D",
        }}
      />
      <Icon3DImage
        name={icon}
        size={badge}
        layout={{ position: "absolute", left: -1, top: -1 }}
      />
      <View
        layout={{
          position: "absolute",
          left: badge - 2,
          right: 8,
          top: 0,
          bottom: 0,
          alignItems: "center",
          justifyContent: "center",
        }}
      >
        <Odometer value={value} size={13} color={rpg.text} font={faces.bold} />
      </View>
    </View>
  );
}

/** A small coloured disc carrying a glyph, for stat rows. */
export function Orb({
  color,
  icon,
  size = 20,
}: {
  color: string;
  icon: IconName;
  size?: number;
}) {
  return (
    <View
      layout={{ width: size, height: size, ...center }}
      style={{
        cornerRadius: size / 2,
        background: {
          ...gradient([color, color + "AA"]),
          start: { x: 0.3, y: 0 },
          end: { x: 0.7, y: 1 },
        },
        boxShadow: [
          { offsetX: 0, offsetY: 0, blurRadius: 6, color: color + "88" },
        ],
      }}
    >
      <Icon name={icon} size={size * 0.58} color="#FFFFFF" />
    </View>
  );
}

export type ButtonTone = "azure" | "steel" | "ember" | "ghost";

export function GameButton({
  label,
  icon,
  tone = "azure",
  onPress,
  height = 50,
  layout,
  disabled = false,
  textSize = 15,
}: {
  label: string;
  icon?: IconName;
  tone?: ButtonTone;
  onPress: () => void;
  height?: number;
  layout?: Layout;
  disabled?: boolean;
  textSize?: number;
}) {
  const ghost = tone === "ghost";
  const glow =
    tone === "azure"
      ? "#2EA8FF55"
      : tone === "ember"
        ? "#F04A3055"
        : "#00000033";
  return (
    <Action
      layout={{
        height,
        ...row,
        ...center,
        gap: 7,
        borderWidth: ghost ? 1 : 0,
        ...layout,
      }}
      style={{
        cornerRadius: Math.min(14, height / 2),
        background: ghost ? fills.panel : fills[tone],
        borderColor: rpg.line,
        boxShadow: ghost
          ? undefined
          : [{ offsetX: 0, offsetY: 6, blurRadius: 14, color: glow }],
        opacity: disabled ? 0.5 : 1,
      }}
      disabled={disabled}
      onPress={onPress}
    >
      {icon && <Icon name={icon} size={textSize + 1} color="#FFFFFF" />}
      <Label size={textSize} bold color="#FFFFFF">
        {label}
      </Label>
    </Action>
  );
}

/** Runs `fn` on the next frame, so a freshly mounted tree commits before it animates. */
export function useNextFrame() {
  return useCallback((fn: () => void) => {
    const id = requestAnimationFrame(fn);
    return () => cancelAnimationFrame(id);
  }, []);
}

export function Fill({
  children,
  layout,
}: {
  children?: ReactNode;
  layout?: Layout;
}) {
  return (
    <View
      layout={{
        position: "absolute",
        left: 0,
        right: 0,
        top: 0,
        bottom: 0,
        ...layout,
      }}
    >
      {children}
    </View>
  );
}
