import 'ari.dart';
import 'rate_plan_offer.dart';
import 'stay_date.dart';

/// The single seam the whole app books against.
///
/// Pure: no I/O, no clock, no randomness. Everything downstream — cart,
/// checkout, the re-price that catches a lying WebView — comes back through
/// here. Swapping the mock grid for a live SynXis feed changes what fills
/// [AriGrid], not this function.
///
/// ## Contract to implement (slice 2)
///
/// A stay is an **evaluation across nights**, not a lookup. For every
/// (room type × rate plan) pair, the stay is sellable only if *all* of the
/// following hold. Any failure drops that pair silently — an unsellable
/// combination is simply absent from the results, not an error.
///
/// 1. **Occupancy.** `guests <= roomType.maxOccupancy`. Capacity only; price is
///    flat per room in this build.
///
/// 2. **Nights.** The stay occupies `StayDate.range(checkIn, checkOut)` — the
///    checkout day is not a night anyone pays for. A 21st→23rd booking is the
///    nights of the 21st and 22nd, and whatever the grid says about the 23rd's
///    *inventory* is irrelevant.
///
/// 3. **Every night** must have `inventoryCount > 0`, must not be `stopSell`,
///    and must have a rate. A gap in the rate grid is not free — no price means
///    no offer.
///
/// 4. **Arrival.** The restriction on `checkIn` must not be `closedToArrival`.
///    CTA on any later night is irrelevant; the guest is already in residence.
///
/// 5. **Departure.** The restriction on `checkOut` must not be
///    `closedToDeparture`. Note that `checkOut` is *not one of the nights* —
///    this is a lookup outside the loop, and forgetting that is the easiest bug
///    in the whole function.
///
/// 6. **Length of stay.** `nights.length` must sit within `[minLos, maxLos]` as
///    declared on the **arrival night's** restriction.
///
///    This one is genuinely ambiguous across real systems — some apply LOS per
///    night. Arrival-night is the common convention and the one this build
///    uses; the point is to pick deliberately and be able to say which, rather
///    than to discover later that it was never decided.
///
/// 7. **Total** is the sum of the nightly rates. Never a multiplication.
///
/// Results are sorted by `totalMinor` ascending, then `roomTypeId`, then
/// `ratePlanId` — deterministic, because a test that depends on map iteration
/// order is a test that fails on someone else's machine.
///
/// Throws [ArgumentError] if `checkOut <= checkIn`. A zero-night stay is a
/// caller bug, not an empty result: silently returning `[]` would hide it.
List<RatePlanOffer> searchOffers({
  required AriGrid grid,
  required StayDate checkIn,
  required StayDate checkOut,
  required int guests,
}) {
  throw UnimplementedError('slice 2 — implement me');
}
