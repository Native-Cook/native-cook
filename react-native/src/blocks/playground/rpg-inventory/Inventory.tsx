import { useEffect, useRef, useState } from "react";
import { View } from "./native";
import {
  MagicView,
  NotchView,
  PotionView,
  type NativePotionView,
} from "./effects";
import { Action, Icon, Label, center, gradient, row } from "./ui";
import { Reveal, reduceMotion, useAnimateLayout } from "./motion";
import { Backdrop, IconButton, fills, rpg, usePop, type Rect } from "./rpg";
import { inventoryLayout } from "./layout";
import { fillLevel, potions, type Potion } from "./potions";
import { haptic } from "./haptics";

export const sortPotions = (sorted: boolean) =>
  sorted
    ? [...potions].sort((a, b) => b.qty - a.qty || a.name.localeCompare(b.name))
    : potions;

const cardFill = {
  ...gradient(["#0E2232", "#0A1825"]),
  start: { x: 0.5, y: 0 },
  end: { x: 0.5, y: 1 },
};
const boxFill = {
  ...gradient(["#0B1C2A", "#091621"]),
  start: { x: 0.5, y: 0 },
  end: { x: 0.5, y: 1 },
};

export function Inventory({
  W,
  H,
  top,
  active,
  sorted,
  equipped,
  lifted,
  arrival,
  onSort,
  onBack,
  onOpen,
}: {
  W: number;
  H: number;
  top: number;
  active: boolean;
  sorted: boolean;
  equipped: string | null;
  lifted: string | null;
  arrival: { id: string; n: number } | null;
  onSort: (sorted: boolean) => void;
  onBack: () => void;
  onOpen: (id: string) => void;
}) {
  const I = inventoryLayout(W, top);
  const animate = useAnimateLayout();
  const bottles = useRef(new Map<string, NativePotionView>());
  const order = sortPotions(sorted);
  const [entered, setEntered] = useState(false);
  const calm = reduceMotion();

  // Bottles land with a splash once the cards have popped in.
  useEffect(() => {
    const open = setTimeout(
      () => animate(() => setEntered(true), "smooth"),
      120,
    );
    const timers = order.map((p, i) =>
      setTimeout(
        () => bottles.current.get(p.id)?.slosh(i % 2 ? -1.8 : 1.8),
        420 + i * 55,
      ),
    );
    return () => {
      clearTimeout(open);
      timers.forEach(clearTimeout);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // Re-sorting moves every card at once; each bottle's liquid lags its own trip.
  const toggleSort = () => {
    haptic.thud();
    const before = new Map(order.map((p, i) => [p.id, I.card(i)]));
    const next = sortPotions(!sorted);
    animate(() => onSort(!sorted), "bouncy");
    next.forEach((p, i) => {
      const a = before.get(p.id)!,
        b = I.card(i);
      const dx = b.left - a.left + (b.top - a.top) * 0.3;
      if (Math.abs(dx) > 1)
        bottles.current.get(p.id)?.slosh(Math.max(-4, Math.min(4, dx / 45)));
    });
  };

  return (
    <View
      layout={{ position: "absolute", left: 0, top: 0, width: W, height: H }}
      style={{ background: rpg.abyss }}
    >
      <Backdrop width={W} height={H} />
      <MagicView
        layout={{ position: "absolute", left: 0, top: 0, width: W, height: H }}
        intensity={0}
        dust={active && !calm ? 0.3 : 0}
        tint="#8FD0FF"
      />
      {/* Header: a bowl hangs from the top edge and cradles the title. */}
      <NotchView
        layout={{
          position: "absolute",
          left: 0,
          top: 0,
          width: W,
          height: I.bowl.depth + 20,
        }}
        shape="bar"
        edge={-8}
        notchWidth={I.bowl.width}
        notchDepth={entered ? I.bowl.depth + 8 : I.bowl.depth - 24}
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
          height: I.box.top - 2,
        }}
        intensity={active ? 0.3 : 0}
        rays={0}
        sparkle={0.5}
        originX={0.5}
        originY={(I.header.top + 18) / (I.box.top - 2)}
        reach={96}
        tint="#6CC4FF"
      />
      <View layout={{ position: "absolute", ...I.header, ...center }}>
        <Label size={15} bold color={rpg.text}>
          INVENTORY
        </Label>
      </View>
      <IconButton
        icon="arrow-left"
        boxed
        onPress={onBack}
        layout={{
          position: "absolute",
          left: I.header.left,
          top: I.header.top,
        }}
      />
      <IconButton
        icon="list-filter"
        boxed
        onPress={toggleSort}
        layout={{
          position: "absolute",
          right: I.header.left,
          top: I.header.top,
        }}
      />

      <Reveal
        layout={{
          position: "absolute",
          ...I.box,
          height: I.boxHeight(order.length),
        }}
        y={20}
        scale={0.97}
        delay={0.1}
      >
        <View
          layout={{
            width: I.box.width,
            height: I.boxHeight(order.length),
            borderWidth: 1,
          }}
          style={{
            cornerRadius: 18,
            background: boxFill,
            borderColor: "#12293B",
          }}
        />
      </Reveal>

      {/* Rendered in a fixed order and placed by their sorted slot: re-sorting only moves
          the cards. Reordering the children would detach and re-attach every bottle's GPU
          canvas, which stalled the frame for about a quarter of a second. */}
      {potions
        .map((p) => ({ p, i: order.indexOf(p) }))
        .map(({ p, i }) => (
          <Card
            key={p.id}
            potion={p}
            rect={I.card(i)}
            bottle={I.bottleIn(I.card(i))}
            delay={0.2 + i * 0.055}
            active={active}
            lifted={lifted === p.id}
            equipped={equipped === p.id}
            arrival={arrival?.id === p.id ? arrival.n : 0}
            register={(r) => {
              if (r) bottles.current.set(p.id, r);
              else bottles.current.delete(p.id);
            }}
            onPress={() => {
              haptic.tap();
              onOpen(p.id);
            }}
          />
        ))}
    </View>
  );
}

function Card({
  potion: p,
  rect,
  bottle,
  delay,
  active,
  lifted,
  equipped,
  arrival,
  register,
  onPress,
}: {
  potion: Potion;
  rect: Rect;
  bottle: Rect;
  delay: number;
  active: boolean;
  lifted: boolean;
  equipped: boolean;
  arrival: number;
  register: (r: NativePotionView | null) => void;
  onPress: () => void;
}) {
  const pop = usePop(arrival, 1.06);
  const potion = useRef<NativePotionView | null>(null);
  // A re-sort changes the slot index; keep the entrance from replaying.
  const [enterDelay] = useState(delay);
  useEffect(() => {
    if (arrival) potion.current?.slosh(2.6);
  }, [arrival]);
  // The labels keep their place; the bottle image may reach behind them (its glass ends above).
  const below = rect.height - 52;
  return (
    <Reveal
      layout={{ position: "absolute", ...rect }}
      delay={enterDelay}
      y={26}
      scale={0.9}
    >
      <View ref={pop} layout={{ width: rect.width, height: rect.height }}>
        <Action
          layout={{ width: rect.width, height: rect.height, borderWidth: 1 }}
          style={{
            cornerRadius: 14,
            background: cardFill,
            borderColor: equipped ? "#3FB6FF88" : "#142D41",
            boxShadow: equipped
              ? [{ offsetX: 0, offsetY: 0, blurRadius: 16, color: "#2EA8FF33" }]
              : undefined,
          }}
          onPress={onPress}
        >
          {/* The view spans the card so the potion's colour can wash the card behind it. */}
          <PotionView
            ref={(r: NativePotionView | null) => {
              potion.current = r;
              register(r);
            }}
            layout={{
              position: "absolute",
              left: 1,
              top: bottle.top,
              width: rect.width - 2,
              height: bottle.height,
            }}
            style={{ opacity: lifted ? 0 : 1 }}
            kind={p.bottle}
            tint={p.tint}
            tintBase={p.tintBase}
            level={fillLevel(p)}
            glow={0.7}
            aura={lifted ? 0 : 0.85}
            animating={active && !reduceMotion()}
          />
          <View
            layout={{
              position: "absolute",
              left: 6,
              right: 6,
              top: below + 3,
              height: 18,
              ...row,
              justifyContent: "center",
              gap: 4,
            }}
          >
            <Label size={13} bold color={rpg.text} lines={1}>
              {p.name}
            </Label>
            <Label size={13} bold color={rpg.gold}>
              {`x ${p.qty}`}
            </Label>
          </View>
          <View
            layout={{
              position: "absolute",
              left: 5,
              right: 5,
              top: below + 24,
              alignItems: "center",
            }}
          >
            <Label size={10} color={rpg.muted} align="center" lines={1}>
              {p.effect}
            </Label>
          </View>
          {equipped && (
            <Reveal
              layout={{ position: "absolute", right: 8, top: 8 }}
              identity={p.id}
              scale={0.5}
              y={0}
            >
              <View
                layout={{ width: 22, height: 22, ...center }}
                style={{
                  cornerRadius: 11,
                  background: fills.azure,
                  boxShadow: [
                    {
                      offsetX: 0,
                      offsetY: 0,
                      blurRadius: 8,
                      color: "#2EA8FF88",
                    },
                  ],
                }}
              >
                <Icon name="check" size={13} color="#FFFFFF" />
              </View>
            </Reveal>
          )}
        </Action>
      </View>
    </Reveal>
  );
}
