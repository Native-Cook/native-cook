import { useEffect, useRef, useState } from "react";
import type { DemoCommand } from "./RpgInventory";
import { Text, View } from "./native";
import {
  AuraView,
  MagicView,
  MeterView,
  NotchView,
  PotionView,
  type NativeAuraView,
  type NativeMagicView,
  type NativeMeterView,
  type NativePotionView,
} from "./effects";
import { Action, Icon, Label, center, faces, gradient, row } from "./ui";
import { Odometer, Reveal, reduceMotion, useAnimateLayout } from "./motion";
import {
  Backdrop,
  Chip,
  Icon3DImage,
  IconButton,
  fills,
  rpg,
  usePop,
  type Icon3D,
} from "./rpg";
import { chapterLayout } from "./layout";
import { TabBar } from "./TabBar";
import { fillLevel, potionById } from "./potions";
import { haptic } from "./haptics";

const quote =
  "“The magical seal hums beneath your hand. It could be broken — but at a cost.”";

// Each answer has a price; the chips and the bar show it before you commit.
const choices = [
  {
    label: "Break the seal using a spell",
    hp: "58/100",
    coins: "320",
    rage: "-3",
    mana: "-1",
    xp: 0.9,
  },
  {
    label: "Read the runes carefully first",
    hp: "72/100",
    coins: "300",
    rage: "-1",
    mana: "+4",
    xp: 0.76,
  },
  {
    label: "Leave and return with help",
    hp: "72/100",
    coins: "320",
    rage: "-1",
    mana: "+2",
    xp: 0.62,
  },
];

const slotFill = {
  ...gradient(["#0F2437", "#0B1C2A"]),
  start: { x: 0.5, y: 0 },
  end: { x: 0.5, y: 1 },
};
// The light each slot's item gives off, as in the concept: warm shield, cool drop.
const slotGlow = [
  { tint: "#FF5A2E", tintEnd: "#FFB46A" },
  null,
  { tint: "#5E8BFF", tintEnd: "#C8C0FF" },
];

export function Chapter({
  command,
  W,
  H,
  top,
  bottom,
  active,
  equipped,
  lifted,
  arrival,
  onOpenPotions,
  onOpenInventory,
}: {
  command?: DemoCommand | null;
  W: number;
  H: number;
  top: number;
  bottom: number;
  active: boolean;
  equipped: string | null;
  lifted: string | null;
  arrival: number;
  onOpenPotions: () => void;
  onOpenInventory: () => void;
}) {
  const L = chapterLayout(W, H, top, bottom);
  const animate = useAnimateLayout();
  const [choice, setChoice] = useState(2);
  const [tab, setTab] = useState(2);
  const [entered, setEntered] = useState(false);
  const meter = useRef<NativeMeterView | null>(null);
  const slot = useRef<NativePotionView | null>(null);
  const air = useRef<NativeMagicView | null>(null);
  // The spark of a picked answer flies over the buttons, not under them.
  const strike = useRef<NativeMagicView | null>(null);
  // Only a bottle already equipped at launch makes the entrance with its slot; one that
  // lands later appears where the flight ends.
  const [bottleEnters] = useState(!!equipped);
  const sealFx = useRef<NativeAuraView | null>(null);
  const sheen = useRef<NativeAuraView | null>(null);
  const c = choices[choice];
  const calm = reduceMotion();

  // Entrance: the bowl drops open, the level rolls over and the bar fills from empty.
  useEffect(() => {
    const id = setTimeout(() => animate(() => setEntered(true), "smooth"), 260);
    // Level up: the bolt flares as the digit rolls over.
    // On the top layer: drawn behind the header bowl, the ring showed only outside it.
    const flare = setTimeout(
      () => strike.current?.burstAt(W / 2 - 46, L.header.top + 22, 0.42),
      420,
    );
    return () => {
      clearTimeout(id);
      clearTimeout(flare);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // A potion landing in the slot splashes; the slot frame kicks.
  const slotPop = usePop(arrival, 1.12);
  const levelPop = usePop(entered, 1.25);
  const sealPop = usePop(choice, 1.06);
  useEffect(() => {
    if (arrival) slot.current?.slosh(2.8);
  }, [arrival]);

  useEffect(() => {
    if (!active && tab === 0) {
      const id = setTimeout(() => setTab(2), 0);
      return () => clearTimeout(id);
    }
  }, [active, tab]);

  const pick = (i: number) => {
    if (i === choice) return;
    haptic.tick();
    animate(() => setChoice(i), "smooth");
    // A spark where the light lands, so the choice feels struck rather than toggled.
    const r = L.choice(i);
    // Struck when the lit tile arrives, at its right end, so the flash never sits on the
    // label and lands on the light rather than ahead of it.
    setTimeout(
      () =>
        strike.current?.burstAt(
          r.left + r.width - 30,
          r.top + r.height / 2,
          0.24,
        ),
      200,
    );
    if (choices[i].xp > c.xp) meter.current?.pulse();
    sealFx.current?.flare();
    setTimeout(() => sheen.current?.flare(), 180);
  };

  useEffect(() => {
    if (command?.action === "choice" && command.index !== undefined)
      pick(command.index);
    // Demo commands enter through the same choice handler as touch.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [command?.n]);

  const potion = equipped ? potionById(equipped) : null;
  const words = quote.split(" ");

  return (
    <View
      layout={{ position: "absolute", left: 0, top: 0, width: W, height: H }}
      style={{ background: rpg.abyss }}
    >
      <Backdrop width={W} height={H} />
      {/* Dust hangs in the air of the whole room. */}
      <MagicView
        ref={(r: NativeMagicView | null) => {
          air.current = r;
        }}
        layout={{ position: "absolute", left: 0, top: 0, width: W, height: H }}
        intensity={0}
        dust={active && !calm ? 0.32 : 0}
        tint="#7FC8FF"
      />

      {/* Header: a bowl hangs from the top edge and cradles the level. */}
      <NotchView
        layout={{
          position: "absolute",
          left: 0,
          top: 0,
          width: W,
          height: L.bowl.depth + 20,
        }}
        shape="bar"
        edge={-8}
        notchWidth={L.bowl.width}
        notchDepth={entered ? L.bowl.depth + 8 : L.bowl.depth - 20}
        radius={64}
        glow={0.05}
        shimmer={active}
        tint={rpg.azure}
        fillTop="#0A1825"
        fillBottom="#112739"
        stroke="#0F2334"
      />
      <MagicView
        layout={{
          position: "absolute",
          left: 0,
          top: 0,
          width: W,
          height: L.xp.top - 2,
        }}
        intensity={active ? 0.3 : 0}
        rays={0}
        sparkle={0.5}
        originX={0.5}
        originY={(L.header.top + 22) / (L.xp.top - 2)}
        reach={110}
        tint="#5CB8FF"
      />
      <View
        layout={{
          position: "absolute",
          ...L.header,
          ...row,
          justifyContent: "space-between",
        }}
      >
        <IconButton icon="arrow-left" boxed onPress={() => {}} />
        <Reveal layout={{ ...row, gap: 8 }} y={-6}>
          <View ref={levelPop}>
            <Icon3DImage name="bolt" size={30} />
          </View>
          <Label size={18} bold color={rpg.text}>
            Level:
          </Label>
          <Odometer
            value={entered ? "4" : "3"}
            size={18}
            color={rpg.azure}
            font={faces.bold}
          />
        </Reveal>
        <IconButton icon="list-filter" boxed onPress={onOpenInventory} />
      </View>

      {/* Experience */}
      <Reveal
        layout={{ position: "absolute", ...L.xp }}
        delay={0.04}
        y={-6}
        scale={1}
      >
        <MeterView
          ref={(r: NativeMeterView | null) => {
            meter.current = r;
          }}
          layout={{
            position: "absolute",
            left: -22,
            top: -22,
            width: L.xp.width + 44,
            height: L.xp.height + 44,
          }}
          value={entered ? c.xp : 0}
          tint="#0479D8"
          tintEnd="#2AA6EC"
          track="#081B2A"
        />
      </Reveal>

      {/* Stats */}
      <View
        layout={{
          position: "absolute",
          left: 16,
          right: 16,
          top: L.chipsTop,
          height: L.chipH,
          ...row,
          justifyContent: "space-between",
        }}
      >
        {(
          [
            ["orb-heart", c.hp],
            ["orb-coin", c.coins],
            ["orb-flame", c.rage],
            ["orb-drop", c.mana],
          ] as [Icon3D, string][]
        ).map(([icon, value], i) => (
          <Reveal key={icon} delay={0.08 + i * 0.05} y={10} scale={0.8}>
            <Chip icon={icon} value={value} width={L.chipW} height={L.chipH} />
          </Reveal>
        ))}
      </View>

      {/* Chapter panel: the tab rises out of its top edge. */}
      <Reveal
        layout={{ position: "absolute", ...L.card }}
        delay={0.18}
        y={18}
        scale={0.97}
      >
        <NotchView
          layout={{
            position: "absolute",
            left: 0,
            top: 0,
            width: L.card.width,
            height: L.card.height,
          }}
          shape="panel"
          edge={L.tab}
          radius={18}
          notchWidth={entered ? 150 : 40}
          notchDepth={L.tab}
          glow={0.07}
          shimmer={active}
          tint={rpg.azure}
          fillTop="#10273A"
          fillBottom="#0C1D2C"
          stroke="#16324A"
        />
        {/* Mist drifting through the panel, under the words. */}
        <AuraView
          layout={{
            position: "absolute",
            left: 1,
            top: L.tab + 1,
            width: L.card.width - 2,
            height: L.card.height - L.tab - 2,
          }}
          mode="haze"
          tint="#1C6FC0"
          tintEnd="#4FB4FF"
          radius={17}
          intensity={active ? 0.3 : 0}
          active={active && !calm}
        />
        {/* The seal the text speaks of, glowing faintly under it. */}
        <Reveal
          layout={{
            position: "absolute",
            left: L.card.width / 2 - 82,
            top: L.tab + (L.card.height - L.tab) / 2 - 82,
            width: 164,
            height: 164,
          }}
          delay={0.3}
          y={0}
          scale={0.55}
        >
          {/* The seal itself hums: rings turn, runes drift, light circles the rim. */}
          <View ref={sealPop} layout={{ width: 164, height: 164 }}>
            <AuraView
              ref={(r: NativeAuraView | null) => {
                sealFx.current = r;
              }}
              layout={{ width: 164, height: 164 }}
              mode="seal"
              tint="#2E8FE0"
              tintEnd="#8AD6FF"
              intensity={active ? 0.15 : 0.1}
              active={active && !calm}
            />
          </View>
        </Reveal>
        <View
          layout={{
            position: "absolute",
            left: 0,
            right: 0,
            top: 1,
            height: L.tab + 6,
            ...center,
          }}
        >
          <Label size={13} bold color={rpg.text}>
            CHAPTER 3
          </Label>
        </View>
        <View
          layout={{
            position: "absolute",
            left: 52,
            right: 52,
            top: L.tab + 12,
            bottom: 14,
            justifyContent: "center",
          }}
        >
          <View
            roundPosition
            layout={{
              flexDirection: "row",
              flexWrap: "wrap",
              justifyContent: "center",
              columnGap: 4,
              rowGap: 0,
            }}
          >
            {words.map((w, i) => (
              <Reveal key={i} delay={0.36 + i * 0.028} y={8} scale={1}>
                <Text fontSize={16} font={faces.regular} color="#E3EEF6">
                  {w}
                </Text>
              </Reveal>
            ))}
          </View>
        </View>
      </Reveal>

      {/* Choices: one lit tile slides to the answer you pick. */}
      <View
        animateLayout
        layout={{ position: "absolute", ...L.choice(choice) }}
        style={{
          cornerRadius: 12,
          background: fills.azure,
          boxShadow: [
            { offsetX: 0, offsetY: 8, blurRadius: 22, color: "#2EA8FF55" },
          ],
        }}
      />
      {/* Light glances across the lit answer now and then. */}
      <AuraView
        ref={(r: NativeAuraView | null) => {
          sheen.current = r;
        }}
        layout={{ position: "absolute", ...L.choice(choice) }}
        mode="sheen"
        tint="#BFE9FF"
        radius={12}
        period={3.6}
        intensity={active ? 1 : 0}
        active={active && !calm}
      />
      {choices.map((ch, i) => (
        <Reveal
          key={ch.label}
          layout={{ position: "absolute", ...L.choice(i) }}
          delay={0.5 + i * 0.07}
          y={14}
        >
          <Action
            layout={{
              width: L.choice(i).width,
              height: L.choiceH,
              ...center,
              borderWidth: 1,
            }}
            style={{
              cornerRadius: 12,
              background:
                i === choice
                  ? undefined
                  : {
                      ...gradient(["#0D2132", "#11283B"]),
                      start: { x: 0.5, y: 0 },
                      end: { x: 0.5, y: 1 },
                    },
              borderColor: i === choice ? "#9EDCFF66" : "#11293C",
            }}
            onPress={() => pick(i)}
          >
            <Label size={15} bold color={i === choice ? "#FFFFFF" : "#E4EEF6"}>
              {ch.label}
            </Label>
          </Action>
        </Reveal>
      ))}

      <MagicView
        ref={(r: NativeMagicView | null) => {
          strike.current = r;
        }}
        layout={{ position: "absolute", left: 0, top: 0, width: W, height: H }}
        intensity={0}
        tint="#8FD8FF"
      />

      {/* Item slots */}
      {[0, 1, 2].map((i) => {
        const r = L.slotRect(i);
        return (
          <Reveal
            key={i}
            layout={{ position: "absolute", ...r }}
            delay={0.72 + i * 0.06}
            y={16}
            scale={0.85}
          >
            <View
              ref={i === 1 ? slotPop : undefined}
              layout={{
                width: r.width,
                height: r.height,
                ...center,
                borderWidth: 1,
              }}
              style={{
                cornerRadius: 16,
                background: slotFill,
                borderColor: "#10263A",
              }}
            >
              {(slotGlow[i] || (i === 1 && potion)) && (
                <AuraView
                  layout={{
                    position: "absolute",
                    left: 2,
                    top: 2,
                    width: r.width - 4,
                    height: r.height - 4,
                  }}
                  mode="glow"
                  tint={slotGlow[i]?.tint ?? potion!.tint}
                  tintEnd={slotGlow[i]?.tintEnd ?? potion!.tintBase}
                  seed={i * 0.37}
                  intensity={active ? 0.42 : 0.3}
                  active={active && !calm}
                />
              )}
              {i === 0 && <Icon3DImage name="shield" size={52} />}
              {i === 2 && <Icon3DImage name="drop" size={48} />}
              {i === 1 && !potion && (
                <Icon name="plus" size={24} color={rpg.muted} />
              )}
            </View>
          </Reveal>
        );
      })}
      {/* The bottle enters with its slot, so it never floats in front of an empty tile. */}
      {potion && (
        <Reveal
          layout={{ position: "absolute", ...L.bottle }}
          {...(bottleEnters
            ? { delay: 0.78, y: 16, scale: 0.85 }
            : { instant: true })}
        >
          <PotionView
            ref={(r: NativePotionView | null) => {
              slot.current = r;
            }}
            layout={{ width: L.bottle.width, height: L.bottle.height }}
            style={{ opacity: lifted === potion.id ? 0 : 1 }}
            kind={potion.bottle}
            tint={potion.tint}
            tintBase={potion.tintBase}
            level={fillLevel(potion)}
            glow={0.45}
            animating={active && !calm}
          />
        </Reveal>
      )}
      <Action
        layout={{ position: "absolute", ...L.slotRect(1) }}
        onPress={() => {
          haptic.tap();
          onOpenPotions();
        }}
      >
        <View />
      </Action>

      <TabBar
        rect={L.tabBar}
        bump={L.bump}
        selected={tab}
        onSelect={(i) => {
          if (i === tab) return;
          haptic.tick();
          animate(() => setTab(i), "smooth");
          if (i === 0) setTimeout(onOpenInventory, 200);
        }}
      />
    </View>
  );
}
