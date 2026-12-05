import type { Rect } from "./rpg";

// Screen geometry lives here so a bottle can fly between screens: the modal asks where
// a potion sits on the screen underneath and lands exactly there.
// Measurements are in points, laid out for a 402 pt wide phone.

export const bottleAspect = 640 / 768;

/** A bottle of height `h` centred in a box `width` wide: the rect the bottle itself covers. */
const bottleRect = (width: number, top: number, h: number): Rect => {
  const w = Math.round(h * bottleAspect);
  return { left: (width - w) / 2, top, width: w, height: h };
};

export function chapterLayout(
  W: number,
  H: number,
  top: number,
  bottom: number,
) {
  // A bowl hangs from the top of the screen behind the level title.
  const header: Rect = { left: 8, top: top - 6, width: W - 16, height: 44 };
  const bowl = { width: 262, depth: top + 45 };
  const xp: Rect = { left: 16, top: top + 73, width: W - 32, height: 24 };
  const chipsTop = top + 122,
    chipH = 32;
  const chipW = (W - 32 - 3 * 10) / 4;
  // The chapter panel's NotchView includes the tab above the panel's top edge.
  const tab = 23;
  const card: Rect = {
    left: 14,
    top: top + 184,
    width: W - 28,
    height: tab + 176,
  };
  const choiceH = 56,
    choiceGap = 15;
  const choicesTop = card.top + card.height + 31;
  const choice = (i: number): Rect => ({
    left: 28,
    top: choicesTop + i * (choiceH + choiceGap),
    width: W - 56,
    height: choiceH,
  });
  const slot = 71,
    slotGap = 12;
  const slotsTop = choicesTop + 3 * choiceH + 2 * choiceGap + 24;
  const slotRect = (i: number): Rect => ({
    left: W / 2 - slot * 1.5 - slotGap + i * (slot + slotGap),
    top: slotsTop,
    width: slot,
    height: slot,
  });
  const s = slotRect(1);
  // The squat bottles sit low in their render: size the image so the glass fills about
  // 70% of the slot, centred on the bottle rather than on the image.
  const bh = 80;
  const inSlot = bottleRect(slot, 0, bh);
  const bottle: Rect = {
    left: s.left + inSlot.left,
    top: s.top + slot / 2 - bh * 0.61,
    width: inSlot.width,
    height: bh,
  };
  // The bar's raised tab sits 15 pt above its body; labels share the home-indicator band.
  const bump = 15;
  const tabBar: Rect = {
    left: 0,
    top: H - bottom - 42,
    width: W,
    height: bottom + 42,
  };
  return {
    header,
    bowl,
    xp,
    chipsTop,
    chipH,
    chipW,
    card,
    tab,
    choice,
    choiceH,
    slotRect,
    bottle,
    tabBar,
    bump,
  };
}

export function inventoryLayout(W: number, top: number) {
  const header: Rect = { left: 8, top: top + 8, width: W - 16, height: 44 };
  const bowl = { width: 254, depth: top + 70 };
  const box: Rect = { left: 12, top: top + 92, width: W - 24, height: 0 };
  const pad = 14,
    gap = 13,
    rowGap = 18;
  const cardW = (box.width - pad * 2 - gap) / 2;
  const cardH = Math.round(cardW * 1.16);
  const card = (slot: number): Rect => ({
    left: box.left + pad + (slot % 2) * (cardW + gap),
    top: box.top + pad + Math.floor(slot / 2) * (cardH + rowGap),
    width: cardW,
    height: cardH,
  });
  // The glass sits low in its render, so the image may start at the card's top edge.
  const bh = cardH - 44;
  /** The bottle itself inside a card; the PotionView spans the card width around it. */
  const bottleIn = (c: Rect): Rect => bottleRect(c.width, 0, bh);
  const boxHeight = (count: number) => {
    const rows = Math.ceil(count / 2);
    return rows * cardH + (rows - 1) * rowGap + pad * 2;
  };
  return { header, bowl, box, card, cardW, cardH, bottleIn, boxHeight };
}

export function modalLayout(W: number, H: number, top: number) {
  const tab = 28;
  const left = 14,
    width = W - 28;
  // Cards line up on the left with the next one peeking in from the right.
  const cardW = Math.min(228, width - 100),
    cardH = 372;
  const total = tab + 18 + cardH + 20 + 52 + 20;
  const panelTop = Math.max(top + 96, (H - total) / 2 + 22);
  const panel: Rect = { left, top: panelTop, width, height: total };
  const cardTop = panelTop + tab + 18;
  const cardLeft = left + 20;
  const stride = cardW + 16;
  // The art well at the top of a card; the bottle fills its height.
  const well: Rect = {
    left: 6,
    top: 6,
    width: cardW - 12,
    height: Math.round(cardH * 0.42),
  };
  // The bottle image overflows the well; the card clips it. Sized so the glass fills
  // about three quarters of the well, centred on the glass rather than the image.
  const bh = Math.round(well.height * 1.2);
  const bottleIn = bottleRect(
    cardW,
    Math.round(well.top + well.height / 2 - bh * 0.56),
    bh,
  );
  const bottle: Rect = {
    left: cardLeft + bottleIn.left,
    top: cardTop + bottleIn.top,
    width: bottleIn.width,
    height: bottleIn.height,
  };
  const buttonsTop = cardTop + cardH + 20;
  return {
    tab,
    panel,
    cardW,
    cardH,
    cardTop,
    cardLeft,
    stride,
    well,
    bottleIn,
    bottle,
    buttonsTop,
  };
}
