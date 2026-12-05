import { useCallback, useEffect, useRef, useState } from "react";
import { View, useSafeAreaInsets } from "./native";
import { View as RNView, AccessibilityInfo } from "react-native";
import { useFonts } from "expo-font";
import { MagicView, type NativeMagicView } from "./effects";
import { haptic } from "./haptics";
import { Chapter } from "./Chapter";
import { Inventory, sortPotions } from "./Inventory";
import { PotionsModal } from "./PotionsModal";
import { chapterLayout, inventoryLayout } from "./layout";
import { useAnimateLayout } from "./motion";
import { potionById } from "./potions";
import { rpg, useScreenFrame, type Rect } from "./rpg";

// RPG UI. Bottles and game icons are our own
// Blender renders; liquid, light, notches and the XP bar are drawn live with Skia.
export const LOOP = 16;
export type DemoCommand = {
  n: number;
  action: "choice" | "select" | "toggle" | "equip" | "save" | "cancel";
  index?: number;
};
/** The reusable component is manual by default. The gallery enables its 16s story. */
export function RpgInventory({ autoPlay = false }: { autoPlay?: boolean }) {
  const [loaded] = useFonts({
    RpgRegular: require("./assets/display-450.ttf"),
    RpgBold: require("./assets/display-700.ttf"),
    RpgIcons: require("./assets/icons.ttf"),
  });
  const [calm, setCalm] = useState(false);
  const [paused, setPaused] = useState(false);
  const resume = useRef<ReturnType<typeof setTimeout> | null>(null);
  useEffect(() => {
    AccessibilityInfo.isReduceMotionEnabled().then(setCalm);
    const sub = AccessibilityInfo.addEventListener(
      "reduceMotionChanged",
      setCalm,
    );
    return () => sub.remove();
  }, []);
  useEffect(
    () => () => {
      if (resume.current) clearTimeout(resume.current);
    },
    [],
  );
  const touch = () => {
    if (!autoPlay || calm) return;
    setPaused(true);
    if (resume.current) clearTimeout(resume.current);
    resume.current = setTimeout(() => {
      setPaused(false);
    }, 2000);
  };
  return (
    <RNView
      onTouchStart={touch}
      onTouchMove={touch}
      style={{ flex: 1, backgroundColor: rpg.abyss }}
    >
      {loaded && <Game autoPlay={autoPlay && !calm && !paused} />}
    </RNView>
  );
}

type Modal = { startId: string | null; mode: "slot" | "cards" };

function Game({ autoPlay }: { autoPlay: boolean }) {
  const { width: W, height: H } = useScreenFrame();
  const insets = useSafeAreaInsets();
  const top = insets.top || 59,
    bottom = insets.bottom || 34;
  const animate = useAnimateLayout();

  const [pushed, setPushed] = useState(false);
  const [inventoryMounted, setInventoryMounted] = useState(false);
  const [sorted, setSorted] = useState(false);
  const [equipped, setEquipped] = useState<string | null>("life");
  const [lifted, setLifted] = useState<string | null>(null);
  const [modal, setModal] = useState<Modal | null>(null);
  const [slotArrival, setSlotArrival] = useState(0);
  const [cardArrival, setCardArrival] = useState<{
    id: string;
    n: number;
  } | null>(null);
  const fx = useRef<NativeMagicView | null>(null);
  const [command, setCommand] = useState<DemoCommand | null>(null);
  const serial = useRef(0);
  const demos = useRef({
    openInventory: () => {},
    closeInventory: () => {},
    openModal: (_id: string, _mode: Modal["mode"]) => {},
    reset: () => {},
  });
  const timeline = useRef(0);

  const openInventory = useCallback(() => {
    setInventoryMounted(true);
    requestAnimationFrame(() => animate(() => setPushed(true), "smooth"));
  }, [animate]);
  const closeInventory = useCallback(() => {
    animate(() => setPushed(false), "smooth");
    setTimeout(() => setInventoryMounted(false), 560);
  }, [animate]);

  const openModal = (startId: string | null, mode: Modal["mode"]) => {
    if (modal) return;
    setCommand(null);
    setLifted(startId);
    setModal({ startId, mode });
  };

  useEffect(() => {
    demos.current = {
      openInventory,
      closeInventory,
      openModal,
      reset: () => {
        setEquipped("life");
        setSorted(false);
        setCommand({ n: ++serial.current, action: "choice", index: 2 });
      },
    };
  });
  useEffect(() => {
    if (!autoPlay) return;
    const send = (action: DemoCommand["action"], index?: number) =>
      setCommand({ n: ++serial.current, action, index });
    const events: [number, () => void][] = [
      [1500, () => send("choice", 0)],
      [2700, () => demos.current.openModal("life", "slot")],
      [3500, () => send("select", 2)],
      [5300, () => send("equip", 2)],
      [6400, () => send("save", 2)],
      [7400, () => demos.current.openInventory()],
      [9000, () => setSorted(true)],
      [10500, () => demos.current.openModal("clarity", "cards")],
      [11600, () => send("select", 3)],
      [12800, () => send("cancel", 3)],
      [13700, () => demos.current.closeInventory()],
      [14700, () => demos.current.reset()],
    ];
    // Pausing keeps the current phase and the mounted screen. Resuming schedules
    // only the remaining beats; a loop boundary never replays the entrance.
    const timers = new Set<ReturnType<typeof setTimeout>>();
    let origin = performance.now() - timeline.current;
    const later = (delay: number, action: () => void) => {
      const timer = setTimeout(() => {
        timers.delete(timer);
        action();
      }, delay);
      timers.add(timer);
    };
    const schedule = (from: number) => {
      for (const [at, action] of events) {
        if (at > from) later(at - from, action);
      }
      later(LOOP * 1000 - from, () => {
        timeline.current = 0;
        origin = performance.now();
        schedule(0);
      });
    };
    schedule(timeline.current);
    return () => {
      timeline.current = (performance.now() - origin) % (LOOP * 1000);
      timers.forEach(clearTimeout);
    };
  }, [autoPlay]);

  // Where a potion's bottle sits on the screen under the modal, in screen points.
  const rectFor = (id: string): Rect | null => {
    if (modal?.mode === "cards") {
      const I = inventoryLayout(W, top);
      const i = sortPotions(sorted).findIndex((p) => p.id === id);
      if (i < 0) return null;
      const c = I.card(i),
        b = I.bottleIn(c);
      return {
        left: c.left + b.left,
        top: c.top + b.top,
        width: b.width,
        height: b.height,
      };
    }
    return chapterLayout(W, H, top, bottom).bottle;
  };

  return (
    <View
      layout={{ position: "absolute", left: 0, top: 0, width: W, height: H }}
      style={{ background: rpg.abyss }}
    >
      <View
        layout={{
          position: "absolute",
          left: pushed ? -W * 0.28 : 0,
          top: 0,
          width: W,
          height: H,
        }}
        style={{ opacity: pushed ? 0.4 : 1 }}
        isUserInteractionEnabled={!modal && !pushed}
      >
        <Chapter
          W={W}
          H={H}
          top={top}
          bottom={bottom}
          active={!pushed && !modal}
          command={command}
          equipped={equipped}
          lifted={lifted}
          arrival={slotArrival}
          onOpenPotions={() => openModal(equipped, "slot")}
          onOpenInventory={openInventory}
        />
      </View>
      {inventoryMounted && (
        <View
          animateLayout
          layout={{
            position: "absolute",
            left: pushed ? 0 : W,
            top: 0,
            width: W,
            height: H,
          }}
          style={{
            boxShadow: [
              { offsetX: -12, offsetY: 0, blurRadius: 30, color: "#00000088" },
            ],
          }}
          isUserInteractionEnabled={!modal}
        >
          <Inventory
            W={W}
            H={H}
            top={top}
            active={pushed && !modal}
            sorted={sorted}
            equipped={equipped}
            lifted={lifted}
            arrival={cardArrival}
            onSort={setSorted}
            onBack={closeInventory}
            onOpen={(id) => openModal(id, "cards")}
          />
        </View>
      )}
      {modal && (
        <PotionsModal
          W={W}
          H={H}
          top={top}
          startId={modal.startId}
          command={command}
          equipped={equipped}
          mode={modal.mode}
          rectFor={rectFor}
          onLift={setLifted}
          onCommit={setEquipped}
          onClosed={(landed) => {
            // The bottle touches down: a shockwave in its own colour where it lands.
            const dest = landed ? rectFor(landed) : null;
            if (landed && dest && fx.current) {
              fx.current.tint = potionById(landed).tint;
              fx.current.burstAt(
                dest.left + dest.width / 2,
                dest.top + dest.height * 0.6,
                modal.mode === "slot" ? 0.6 : 0.5,
              );
              haptic.land();
            }
            setModal(null);
            setLifted(null);
            if (!landed) return;
            if (modal.mode === "slot") setSlotArrival((n) => n + 1);
            else setCardArrival((a) => ({ id: landed, n: (a?.n ?? 0) + 1 }));
          }}
        />
      )}
      <MagicView
        ref={(r: NativeMagicView | null) => {
          fx.current = r;
        }}
        layout={{ position: "absolute", left: 0, top: 0, width: W, height: H }}
        intensity={0}
      />
    </View>
  );
}
