import { Image, View } from "./native";
import { NotchView } from "./effects";
import { Action, Label, center, gradient } from "./ui";
import { rpg, tabGlyphs, usePop, type Rect, type TabGlyph } from "./rpg";

export const tabs: { id: TabGlyph; label: string }[] = [
  { id: "you", label: "You" },
  { id: "talents", label: "Talents" },
  { id: "history", label: "History" },
  { id: "voyage", label: "Voyage" },
  { id: "diary", label: "Diary" },
];

/**
 * The bar's edge rises into a tab over the selected item, and a lit well glides inside it.
 * Selection reads through colour: the chosen glyph turns azure, its label white.
 */
export function TabBar({
  rect,
  bump,
  selected,
  onSelect,
}: {
  rect: Rect;
  bump: number;
  selected: number;
  onSelect: (i: number) => void;
}) {
  const pad = 8;
  const column = (rect.width - pad * 2) / tabs.length;
  const cx = (i: number) => pad + column * (i + 0.5);
  const well = 70;
  const iconY = bump + 17,
    labelY = bump + 37;
  // The end tabs sit too close to the bar's corners for a bump; it sinks away there
  // and the lit well carries the selection alone.
  const edgeTab = selected === 0 || selected === tabs.length - 1;
  return (
    <View layout={{ position: "absolute", ...rect }}>
      <NotchView
        layout={{ position: "absolute", left: 0, right: 0, top: 0, bottom: 0 }}
        shape="panel"
        edge={bump}
        radius={26}
        notchWidth={well + 22}
        notchDepth={edgeTab ? 0 : bump}
        center={cx(selected)}
        glow={0.1}
        tint={rpg.azure}
        fillTop="#0C1E2D"
        fillBottom="#07111A"
        stroke="#122C40"
      />
      <View
        animateLayout
        layout={{
          position: "absolute",
          left: cx(selected) - well / 2,
          top: edgeTab ? bump + 3 : 3,
          width: well,
          height: labelY + 14 - (edgeTab ? bump + 3 : 3),
        }}
        style={{
          cornerRadius: 18,
          background: {
            ...gradient(["#1E4A6C", "#12324B", "#0B1E2E00"], [0, 0.55, 1]),
            start: { x: 0.5, y: 0 },
            end: { x: 0.5, y: 1 },
          },
        }}
      />
      {tabs.map((t, i) => (
        <Tab
          key={t.id}
          tab={t}
          on={i === selected}
          left={pad + column * i}
          width={column}
          iconY={iconY}
          labelY={labelY}
          onPress={() => onSelect(i)}
        />
      ))}
    </View>
  );
}

function Tab({
  tab,
  on,
  left,
  width,
  iconY,
  labelY,
  onPress,
}: {
  tab: (typeof tabs)[number];
  on: boolean;
  left: number;
  width: number;
  iconY: number;
  labelY: number;
  onPress: () => void;
}) {
  const pop = usePop(on, 1.22);
  return (
    <Action
      layout={{
        position: "absolute",
        left,
        top: 0,
        width,
        height: labelY + 18,
      }}
      onPress={onPress}
    >
      {/* Two Blender glyphs cross-fade, so the selection lights up instead of switching. */}
      <View
        ref={pop}
        layout={{
          position: "absolute",
          left: width / 2 - 13,
          top: iconY - 13,
          width: 26,
          height: 26,
        }}
      >
        <Image
          image={tabGlyphs[tab.id][0]}
          resizeMode="contain"
          layout={{
            position: "absolute",
            left: 0,
            top: 0,
            width: 26,
            height: 26,
          }}
          style={{ opacity: on ? 0 : 0.92 }}
        />
        <Image
          image={tabGlyphs[tab.id][1]}
          resizeMode="contain"
          layout={{
            position: "absolute",
            left: 0,
            top: 0,
            width: 26,
            height: 26,
          }}
          style={{ opacity: on ? 1 : 0 }}
        />
      </View>
      <View
        layout={{
          position: "absolute",
          left: 0,
          right: 0,
          top: labelY - 8,
          height: 16,
          ...center,
        }}
      >
        <Label size={11} bold={on} color={on ? rpg.text : rpg.muted}>
          {tab.label}
        </Label>
      </View>
    </Action>
  );
}
