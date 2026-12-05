import * as Haptics from "expo-haptics";
const safe = (promise: Promise<void>) => {
  void promise.catch(() => {});
};
export const haptic = {
  tick: () => safe(Haptics.selectionAsync()),
  tap: () => safe(Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light)),
  thud: () => safe(Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Medium)),
  land: () => safe(Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Soft)),
  success: () =>
    safe(Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success)),
};
