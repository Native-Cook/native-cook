import { useCallback, useEffect, useRef, useState } from "react";
import type { DemoCommand } from "./RpgInventory";
import {
  GestureRecognizerState,
  PanGestureRecognizer,
  View,
  type ViewRef,
} from "./native";
import {
  BlurView,
  MagicView,
  NotchView,
  PotionView,
  type NativeMagicView,
  type NativePotionView,
} from "./effects";
import { Action, Label, center, gradient, row } from "./ui";
import { Reveal, reduceMotion, useAnimateLayout } from "./motion";
import {
  GameButton,
  Icon3DImage,
  IconButton,
  rpg,
  usePop,
  type Icon3D,
  type Rect,
} from "./rpg";
import { modalLayout } from "./layout";
import { fillLevel, potionById, potions, type Potion } from "./potions";
import { haptic } from "./haptics";

type Flyer = { id: string; rect: Rect };

/**
 * The equip sheet. A bottle flies out of the screen underneath into the centre card,
 * the room blurs and lights up, and on Save the chosen bottle flies back to where it lives.
 */
export function PotionsModal({
  command,
  W,
  H,
  top,
  startId,
  equipped,
  mode,
  rectFor,
  onLift,
  onCommit,
  onClosed,
}: {
  command?: DemoCommand | null;
  W: number;
  H: number;
  top: number;
  startId: string | null;
  equipped: string | null;
  /** 'slot': the bottle returns to one equip slot. 'cards': each potion returns to its own card. */
  mode: "slot" | "cards";
  rectFor: (id: string) => Rect | null;
  onLift: (id: string | null) => void;
  onCommit: (id: string | null) => void;
  onClosed: (landed: string | null) => void;
}) {
  const M = modalLayout(W, H, top);
  const animate = useAnimateLayout();
  const list = potions;
  const startIndex = Math.max(
    0,
    list.findIndex((p) => p.id === startId),
  );
  const source = startId ? rectFor(startId) : null;

  const [stage, setStage] = useState(0);
  const [tabOpen, setTabOpen] = useState(false);
  const [index, setIndex] = useState(startIndex);
  const [pending, setPending] = useState<string | null>(equipped);
  const [flyer, setFlyer] = useState<Flyer | null>(
    startId && source ? { id: startId, rect: source } : null,
  );
  const [landed, setLanded] = useState(!flyer);
  const closing = useRef(false);

  const indexRef = useRef(startIndex);
  const stageRef = useRef(0);
  useEffect(() => {
    stageRef.current = stage;
  }, [stage]);
  const track = useRef<ViewRef | null>(null);
  const area = useRef<ViewRef | null>(null);
  const items = useRef(new Map<number, ViewRef>());
  const inner = useRef(new Map<number, ViewRef>());
  // When the last drag ended: a tap that lands right after it is the tail of the swipe.
  const dragEnded = useRef(0);
  const bottles = useRef(new Map<number, NativePotionView>());
  const flyerView = useRef<NativePotionView | null>(null);
  const magic = useRef<NativeMagicView | null>(null);
  // Bursts on the bottle play above the panel; the ambient light stays behind it.
  const flash = useRef<NativeMagicView | null>(null);
  const drag = useRef(0);

  const flyerRef = useRef<Flyer | null>(flyer);
  useEffect(() => {
    flyerRef.current = flyer;
  }, [flyer]);
  // A toss, not a slide: size and x ride one spring while y first leaps toward an apex
  // above both ends, then falls on a slower one. UIKit adds the springs, so the path arcs.
  const fly = (id: string, dest: Rect, extra?: () => void, start?: Rect) => {
    const from =
      start ?? (flyerRef.current?.id === id ? flyerRef.current.rect : dest);
    const apex = Math.min(from.top, dest.top) - 64;
    animate(() => {
      extra?.();
      setFlyer({ id, rect: { ...dest, top: from.top } });
    }, "smooth");
    animate(() => setFlyer({ id, rect: { ...dest, top: apex } }), "snappy");
    animate(() => setFlyer({ id, rect: dest }), "smooth", 0.15);
  };

  // Every card is placed from its signed distance to the centre of the track, so the
  // whole carousel reads as one continuous motion: neighbours shrink and dim with an
  // eased curve, and each bottle drifts against its card for a touch of depth.
  const place = useCallback((i: number, offset: number) => {
    const v = items.current.get(i);
    if (!v) return;
    const signed = i - indexRef.current + offset;
    const d = Math.min(Math.abs(signed), 2);
    // Ease in: a card stays bright while it is still mostly in view, and only settles
    // back once it is clearly a neighbour, so the middle of a swipe never goes dim.
    const e = Math.min(d, 1) ** 1.6;
    const s = 1 - 0.08 * e - 0.04 * Math.max(0, d - 1);
    v.setScale(s, s, 1);
    v.opacity = 1 - 0.42 * e - 0.45 * Math.max(0, d - 1);
    inner.current
      .get(i)
      ?.setTranslation(-Math.max(-1.4, Math.min(1.4, signed)) * 18, 0, 0);
  }, []);
  const placeAll = useCallback(
    (offset: number) => {
      for (const i of items.current.keys()) place(i, offset);
    },
    [place],
  );

  // Open: the room blurs and lights while the bottle flies in, then the tab grows.
  useEffect(() => {
    const frame = requestAnimationFrame(() => {
      const open = () => {
        stageRef.current = 1;
        setStage(1);
      };
      if (startId && source) fly(startId, M.bottle, open, source);
      else animate(open, "smooth");
      flyerView.current?.slosh(-2.6);
    });
    const tab = setTimeout(() => setTabOpen(true), 220);
    const land = setTimeout(() => {
      if (flyerRef.current) haptic.land();
      setLanded(true);
      setFlyer(null);
      bottles.current.get(startIndex)?.slosh(1.8);
    }, 760);
    return () => {
      cancelAnimationFrame(frame);
      clearTimeout(tab);
      clearTimeout(land);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const goTo = (next: number) => {
    if (next !== indexRef.current) haptic.tick();
    animate(() => {
      indexRef.current = next;
      setIndex(next);
      track.current?.setTranslation(0, 0, 0);
      placeAll(0);
    }, "smooth");
  };

  const swiping = () => Date.now() - dragEnded.current < 350;
  const close = (commit: boolean, scriptedSelection?: string) => {
    if (closing.current || stageRef.current !== 1 || swiping()) return;
    closing.current = true;
    const target =
      mode === "cards"
        ? list[indexRef.current].id
        : commit
          ? (scriptedSelection ?? pending)
          : equipped;
    if (commit) {
      // One focal point: the shockwave belongs to the landing, not to the button.
      haptic.success();
      onCommit(scriptedSelection ?? pending);
    }
    setTabOpen(false);
    const leave = () => {
      const dest = target ? rectFor(target) : null;
      if (!target || !dest) {
        animate(() => {
          stageRef.current = 2;
          setStage(2);
        }, "smooth");
        setTimeout(() => onClosed(null), 460);
        return;
      }
      onLift(target);
      setLanded(false);
      setFlyer({ id: target, rect: M.bottle });
      requestAnimationFrame(() => {
        fly(
          target,
          dest,
          () => {
            stageRef.current = 2;
            setStage(2);
          },
          M.bottle,
        );
        flyerView.current?.slosh(2.4);
      });
      setTimeout(() => onClosed(target), 740);
    };
    const at = target ? list.findIndex((p) => p.id === target) : -1;
    if (at >= 0 && at !== indexRef.current) {
      goTo(at);
      setTimeout(leave, 380);
    } else leave();
  };

  const updatePending = (i: number, on: boolean) => {
    setPending(on ? list[i].id : null);
    bottles.current.get(i)?.slosh(on ? 2.2 : -2.2);
    haptic.thud();
    if (on)
      flash.current?.burstAt(
        M.bottle.left + M.bottle.width / 2,
        M.bottle.top + M.bottle.height * 0.55,
        0.55,
      );
  };
  const toggle = (i: number) => {
    if (swiping()) return;
    if (i !== indexRef.current) return goTo(i);
    updatePending(i, pending !== list[i].id);
  };
  // openModal clears the previous panel's command; a cold mount must replay its
  // first current command rather than treating it as already handled.
  const handledCommand = useRef(0);
  useEffect(() => {
    if (!command || command.n === handledCommand.current) return;
    // A cold lazy mount can finish after a scripted beat. Retain terminal actions
    // until the panel enters, and make their intended selection explicit.
    if (
      (command.action === "save" || command.action === "cancel") &&
      stage !== 1
    )
      return;
    // Replay external timer commands on the next event turn, as touch events are.
    const replay = setTimeout(() => {
      handledCommand.current = command.n;
      if (
        (command.action === "select" ||
          command.action === "equip" ||
          command.action === "save" ||
          command.action === "cancel") &&
        command.index !== undefined
      )
        goTo(command.index);
      if (command.action === "equip" && command.index !== undefined)
        updatePending(command.index, true);
      if (command.action === "toggle") toggle(indexRef.current);
      if (command.action === "save")
        close(
          true,
          command.index === undefined ? undefined : list[command.index].id,
        );
      if (command.action === "cancel") close(false);
    }, 0);
    return () => clearTimeout(replay);
    // Commands share manual carousel/commit paths; guards preserve ordinary touch.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [command?.n, stage]);

  const gestures = useCallback(() => {
    const pan = new PanGestureRecognizer();
    pan.onPan = (g) => {
      const view = area.current;
      if (!view || stageRef.current !== 1 || closing.current) return;
      const i = indexRef.current;
      const state = g.state;
      if (
        state === GestureRecognizerState.Began ||
        state === GestureRecognizerState.Changed
      ) {
        dragEnded.current = Number.MAX_SAFE_INTEGER;
        let d = g.translation(view).x;
        if ((i === 0 && d > 0) || (i === list.length - 1 && d < 0)) d *= 0.3;
        drag.current = d;
        track.current?.setTranslation(d, 0, 0);
        placeAll(-d / M.stride);
        const vx = g.velocity(view).x;
        for (const b of bottles.current.values()) b.velocity = vx;
        return;
      }
      if (
        state !== GestureRecognizerState.Ended &&
        state !== GestureRecognizerState.Cancelled
      )
        return;
      const v = g.velocity(view).x;
      const projected = drag.current + Math.max(-160, Math.min(160, v * 0.14));
      let next = i;
      if (Math.abs(projected) > M.stride * 0.26)
        next = Math.max(
          0,
          Math.min(list.length - 1, i + (projected < 0 ? 1 : -1)),
        );
      for (const b of bottles.current.values()) b.velocity = 0;
      drag.current = 0;
      dragEnded.current = Date.now();
      goTo(next);
    };
    return [pan];
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [M.stride]);

  const open = stage === 1;
  // The track stays inside the panel's stroke and below its rounded top corners (radius
  // 24 under the tab), so neither the clip nor the edge fades can square them off.
  const clip: Rect = {
    left: M.panel.left + 2,
    top: M.cardTop - 6,
    width: M.panel.width - 4,
    // Deep enough for the focused card's drop shadow (14 pt down, 30 pt blur) to die out
    // behind the buttons instead of ending on a straight seam, and still clear of the
    // panel's rounded bottom corners.
    height: M.cardH + 6 + 50,
  };
  // Every card stays mounted, so a neighbour never pops in after a snap; only the ones
  // near the centre keep their liquid moving.
  const near = list.map((_, i) => i);
  const fp = flyer ? potionById(flyer.id) : null;
  const B = M.bottle;

  return (
    <View
      layout={{ position: "absolute", left: 0, top: 0, width: W, height: H }}
    >
      <BlurView
        layout={{ position: "absolute", left: 0, top: 0, width: W, height: H }}
        amount={open ? 1 : 0}
      />
      <Action
        layout={{ position: "absolute", left: 0, top: 0, width: W, height: H }}
        style={{ background: "#020A12", opacity: open ? 0.38 : 0 }}
        onPress={() => close(false)}
      >
        <View />
      </Action>
      <MagicView
        ref={(r: NativeMagicView | null) => {
          magic.current = r;
        }}
        layout={{ position: "absolute", left: 0, top: 0, width: W, height: H }}
        intensity={open ? 1 : 0}
        dust={open && !reduceMotion() ? 0.45 : 0}
        originX={0.5}
        originY={(M.panel.top + 4) / H}
        reach={170}
        tint={list[index].tint}
      />

      <View
        layout={{ position: "absolute", left: 0, top: 0, width: W, height: H }}
        style={{
          opacity: open ? 1 : 0,
          scale: open ? 1 : 0.94,
          translateY: open ? 0 : 36,
        }}
        isUserInteractionEnabled={open}
      >
        <NotchView
          layout={{ position: "absolute", ...M.panel }}
          shape="panel"
          edge={M.tab}
          radius={24}
          notchWidth={tabOpen ? 140 : 36}
          notchDepth={M.tab}
          glow={0.5}
          shimmer={open}
          tint={rpg.azure}
          fillTop="#0F2435"
          fillBottom="#0A1824"
          stroke="#1B3E57"
        />
        <View
          layout={{
            position: "absolute",
            left: M.panel.left,
            width: M.panel.width,
            top: M.panel.top + 2,
            height: M.tab,
            ...center,
          }}
          style={{ opacity: tabOpen ? 1 : 0 }}
        >
          <Label size={15} bold color={rpg.text}>
            Potions
          </Label>
        </View>

        <View
          ref={area}
          layout={{ position: "absolute", ...clip, overflow: "hidden" }}
          gestureRecognizers={gestures}
        >
          <View
            ref={track}
            layout={{
              position: "absolute",
              left: 0,
              top: 0,
              width: clip.width,
              height: clip.height,
            }}
          >
            {near.map((i) => (
              <View
                key={list[i].id}
                ref={(r: ViewRef | null) => {
                  if (r) {
                    items.current.set(i, r);
                    place(i, -drag.current / M.stride);
                  } else items.current.delete(i);
                }}
                layout={{
                  position: "absolute",
                  left: M.cardLeft - clip.left + (i - index) * M.stride,
                  top: 6,
                  width: M.cardW,
                  height: M.cardH,
                }}
              >
                <ModalCard
                  potion={list[i]}
                  width={M.cardW}
                  height={M.cardH}
                  bottle={M.bottleIn}
                  well={M.well}
                  focused={i === index}
                  showBottle={landed || i !== index}
                  pending={pending === list[i].id}
                  delay={0.22 + Math.min(Math.abs(i - startIndex), 2) * 0.08}
                  enterX={i === startIndex ? 0 : Math.sign(i - startIndex) * 70}
                  live={Math.abs(i - index) <= 1}
                  innerRef={(r) => {
                    if (r) {
                      inner.current.set(i, r);
                      place(i, -drag.current / M.stride);
                    } else inner.current.delete(i);
                  }}
                  register={(r) => {
                    if (r) bottles.current.set(i, r);
                    else bottles.current.delete(i);
                  }}
                  onToggle={() => toggle(i)}
                />
              </View>
            ))}
          </View>
        </View>
        {/* The track melts into the panel at both sides instead of being cut. Each side is a
            run of thin strips painted in the panel's own vertical gradient at falling
            opacity, so the fade has no tone of its own to show as a box or a seam. */}
        {fadeStrips(clip.left, 18, 6, false).map((f) => (
          <View
            key={"l" + f.left}
            layout={{
              position: "absolute",
              left: f.left,
              top: clip.top,
              width: f.width,
              height: clip.height,
            }}
            style={{
              background: panelSpan(M.panel, clip.top, clip.height),
              opacity: f.opacity,
            }}
            isUserInteractionEnabled={false}
          />
        ))}
        {fadeStrips(clip.left + clip.width - 44, 44, 11, true).map((f) => (
          <View
            key={"r" + f.left}
            layout={{
              position: "absolute",
              left: f.left,
              top: clip.top,
              width: f.width,
              height: clip.height,
            }}
            style={{
              background: panelSpan(M.panel, clip.top, clip.height),
              opacity: f.opacity,
            }}
            isUserInteractionEnabled={false}
          />
        ))}

        <Reveal
          layout={{
            position: "absolute",
            left: M.panel.left + 16,
            width: M.panel.width - 32,
            top: M.buttonsTop,
            height: 52,
            ...row,
            gap: 12,
          }}
          delay={0.42}
          y={16}
        >
          <GameButton
            label="Cancel"
            tone="steel"
            height={52}
            layout={{ flex: 1 }}
            onPress={() => close(false)}
          />
          <GameButton
            label="Save Changes"
            tone="azure"
            height={52}
            layout={{ flex: 1.45 }}
            onPress={() => close(true)}
          />
        </Reveal>
        <MagicView
          ref={(r: NativeMagicView | null) => {
            flash.current = r;
          }}
          layout={{
            position: "absolute",
            left: 0,
            top: 0,
            width: W,
            height: H,
          }}
          intensity={0}
          tint={list[index].tint}
        />
      </View>

      <View
        layout={{ position: "absolute", right: 10, top: top + 2 }}
        style={{ opacity: open ? 1 : 0 }}
      >
        <IconButton icon="x" onPress={() => close(false)} />
      </View>

      {fp && flyer && (
        <PotionView
          ref={(r: NativePotionView | null) => {
            flyerView.current = r;
          }}
          layout={{
            position: "absolute",
            left: flyer.rect.left + flyer.rect.width / 2 - B.width / 2,
            top: flyer.rect.top + flyer.rect.height / 2 - B.height / 2,
            width: B.width,
            height: B.height,
          }}
          style={{ scale: flyer.rect.width / B.width }}
          kind={fp.bottle}
          tint={fp.tint}
          tintBase={fp.tintBase}
          level={fillLevel(fp)}
          glow={0.9}
          animating={!reduceMotion()}
        />
      )}
    </View>
  );
}

// The panel's fill (NotchView fillTop → fillBottom over the panel's full height).
const panelTop = [0x0f, 0x24, 0x35],
  panelBottom = [0x0a, 0x18, 0x24];
const panelColor = (t: number) =>
  "#" +
  panelTop
    .map((c, i) =>
      Math.round(c + (panelBottom[i] - c) * Math.max(0, Math.min(1, t)))
        .toString(16)
        .padStart(2, "0"),
    )
    .join("");
/** The panel's gradient as seen through a strip from `top` down `height` points. */
const panelSpan = (panel: Rect, top: number, height: number) => ({
  ...gradient([
    panelColor((top - panel.top) / panel.height),
    panelColor((top + height - panel.top) / panel.height),
  ]),
  start: { x: 0.5, y: 0 },
  end: { x: 0.5, y: 1 },
});
/** `count` strips across `width` points; opacity eases toward the outer edge. */
const fadeStrips = (
  left: number,
  width: number,
  count: number,
  outerIsRight: boolean,
) =>
  Array.from({ length: count }, (_, i) => {
    const t = (i + 0.5) / count;
    const toEdge = outerIsRight ? t : 1 - t;
    return {
      left: left + (i * width) / count,
      width: width / count,
      opacity: toEdge ** 1.6,
    };
  });

const cardFill = {
  ...gradient(["#11283A", "#0B1B29"]),
  start: { x: 0.5, y: 0 },
  end: { x: 0.5, y: 1 },
};
const wellFill = {
  ...gradient(["#0A1724", "#0C1D2C"]),
  start: { x: 0.5, y: 0 },
  end: { x: 0.5, y: 1 },
};

function ModalCard({
  potion: p,
  width,
  height,
  bottle,
  well,
  focused,
  showBottle,
  pending,
  delay,
  enterX,
  live,
  innerRef,
  register,
  onToggle,
}: {
  potion: Potion;
  width: number;
  height: number;
  bottle: Rect;
  well: Rect;
  focused: boolean;
  showBottle: boolean;
  pending: boolean;
  delay: number;
  enterX: number;
  live: boolean;
  innerRef: (r: ViewRef | null) => void;
  register: (r: NativePotionView | null) => void;
  onToggle: () => void;
}) {
  const pop = usePop(pending, 1.04);
  // Reveal replays when its params change; freeze the ones that depend on focus.
  const [enter] = useState(() => ({ delay, x: enterX }));
  // Rows from the bottom up: button (40) + 12 margin, stats (3 x 22 + 2 x 5), then the
  // name and blurb hang under the well.
  const stats3 = 3 * 22 + 2 * 5;
  const text = {
    name: well.top + well.height + 9,
    desc: well.top + well.height + 31,
    stats: height - 12 - 40 - 12 - stats3,
  };
  const stats: [Icon3D, string, number][] = [
    ["orb-attack", "Attack", p.attack],
    ["orb-defense", "Defense", p.defense],
    ["orb-magic", "Magic", p.magic],
  ];
  return (
    <Reveal
      layout={{ width, height }}
      x={enter.x}
      y={enter.x ? 0 : 10}
      scale={0.96}
      delay={enter.delay - 0.12}
    >
      <View
        ref={pop}
        layout={{ width, height, borderWidth: 1 }}
        style={{
          cornerRadius: 18,
          background: cardFill,
          borderColor: pending ? "#5CC4FF99" : "#1A3A52",
          boxShadow: focused
            ? [{ offsetX: 0, offsetY: 14, blurRadius: 30, color: "#00000066" }]
            : undefined,
        }}
      >
        <View
          layout={{ position: "absolute", ...well }}
          style={{ cornerRadius: 13, background: wellFill }}
        />
        {/* The view spans the well so the potion's colour washes it. */}
        <View
          layout={{ position: "absolute", ...well, overflow: "hidden" }}
          style={{ cornerRadius: 13 }}
        >
          <View
            ref={innerRef}
            layout={{
              position: "absolute",
              left: 0,
              top: 0,
              width: well.width,
              height: well.height,
            }}
          >
            <PotionView
              ref={register}
              layout={{
                position: "absolute",
                left: 0,
                top: bottle.top - well.top,
                width: well.width,
                height: bottle.height,
              }}
              style={{ opacity: showBottle ? 1 : 0 }}
              kind={p.bottle}
              tint={p.tint}
              tintBase={p.tintBase}
              level={fillLevel(p)}
              glow={focused ? 1 : 0.5}
              aura={showBottle ? (focused ? 1 : 0.5) : 0}
              animating={live && !reduceMotion()}
            />
          </View>
        </View>
        {/* Fixed rows, measured from the card: name, a two-line blurb, then the stats. */}
        <Reveal
          layout={{
            position: "absolute",
            left: 12,
            right: 12,
            top: text.name,
            height: 20,
            alignItems: "center",
          }}
          delay={enter.delay}
          y={8}
        >
          <Label size={15} bold color={rpg.text} align="center" lines={1}>
            {p.name}
          </Label>
        </Reveal>
        <Reveal
          layout={{
            position: "absolute",
            left: 14,
            right: 14,
            top: text.desc,
            height: 30,
            alignItems: "center",
          }}
          delay={enter.delay + 0.04}
          y={8}
        >
          {/* One sentence per line: the blurbs are written as two short sentences. */}
          <Label size={11} color={rpg.muted} align="center" lines={2}>
            {p.desc.replace(/\. /, ".\n")}
          </Label>
        </Reveal>
        <View
          layout={{
            position: "absolute",
            left: 12,
            right: 12,
            top: text.stats,
            alignItems: "center",
            gap: 5,
          }}
        >
          {stats.map(([icon, label, value], k) => (
            <Reveal
              key={label}
              delay={enter.delay + 0.08 + k * 0.05}
              x={-10}
              y={0}
            >
              <View layout={{ ...row, gap: 6, width: 116, height: 22 }}>
                <Icon3DImage name={icon} size={22} />
                <Label size={13} color={rpg.text}>
                  {label}
                </Label>
                <Label size={13} bold color={rpg.gold}>
                  {`+ ${value}`}
                </Label>
              </View>
            </Reveal>
          ))}
        </View>
        <Reveal
          layout={{
            position: "absolute",
            left: 12,
            right: 12,
            bottom: 12,
            height: 40,
          }}
          delay={enter.delay + 0.26}
          y={10}
        >
          <GameButton
            label={pending ? "UnEquip Item" : "Equip Item"}
            icon={pending ? "x" : "check"}
            tone={pending ? "ember" : "azure"}
            height={40}
            textSize={14}
            onPress={onToggle}
          />
        </Reveal>
      </View>
    </Reveal>
  );
}
