/// Products the free version holds. Every feature works in both versions;
/// Pro removes this limit and the protocol and guide limits below.
const freeProductLimit = 20;

/// How many of [requested] new products can be added now.
///
/// Existing products are never locked: someone over the limit (after a
/// refund, or leaving Family Sharing) can still view, edit, move and reorder
/// everything they have; only adding more is held back.
int productsAllowedToAdd({
  required int currentCount,
  required int requested,
  required bool isPro,
}) {
  if (isPro) return requested;
  final room = freeProductLimit - currentCount;
  if (room <= 0) return 0;
  return requested < room ? requested : room;
}

/// Guides kept without Pro: one, to make and try. Like protocols, existing
/// guides are never locked: only adding more is held back.
const freeGuideLimit = 1;

/// Whether a new guide can be added now.
bool canAddGuide({required int currentCount, required bool unlocked}) =>
    unlocked || currentCount < freeGuideLimit;

/// Protocols kept without Pro. Like products, existing
/// protocols are never locked: only adding more is held back.
const freeProtocolLimit = 2;

/// How many of [requested] new protocols can be added now.
int protocolsAllowedToAdd({
  required int currentCount,
  required int requested,
  required bool unlocked,
}) {
  if (unlocked) return requested;
  final room = freeProtocolLimit - currentCount;
  if (room <= 0) return 0;
  return requested < room ? requested : room;
}
