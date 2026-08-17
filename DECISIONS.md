# Decision log

The interview artifact. Each entry: **what was decided**, **what else was on the table**,
**why this one**, and — filled in as I build — **what actually broke**.

The last section is the valuable one. Anyone can list alternatives; only someone who
built it can say what went wrong.

---

## 0. What this project is optimising for

**Decision.** Prepare for a technical screening ~1–2 weeks out, on a **12-hour budget**.

**Alternatives.** (a) Talk-only prep for the recruiter screen. (c) A polished 3–4 week
portfolio repo per the original PRD.

**Why.** A screening tests whether I can *explain* hybrid architecture, booking domain,
and payment failure paths — not whether my hotel cards are pretty. So the PRD's milestone
order is inverted: build the parts I currently cannot claim (WebView bridge, CRS/ARI,
idempotent booking), skip the parts that are cheap to add later (search UI, galleries,
loyalty, demo GIF).

**Cut from the 12 hours, deliberately:** search UI, results list, image galleries, AI
search, loyalty, CI, README polish, demo video. All post-screening work.

---

## 1. Walking skeleton, hard parts first

**Decision.** One app, grown outward from a deliberately ugly first slice that goes
straight through the riskiest thing (the JS↔Dart bridge). No search, no theming, one route.

**Alternatives.** Three throwaway spikes (fast, but no integration pain and nothing to
screen-share); the PRD's front-to-back order (spends the first days on routing and cards).

**Why.** Interview answers need to be stories, and stories need friction. A spike that
works in 40 minutes teaches nothing worth saying.

---

## 2. `webview_flutter`, alone

**Decision.** First-party `webview_flutter` only. Not `flutter_inappwebview`, and
definitely not both (the original PRD listed both — two native view implementations and
two bridge APIs in one app is a smell).

**Alternatives.** `flutter_inappwebview` — much larger surface, does everything, common in
production booking apps precisely because 3DS redirect flows want request interception.

**Why.** The small API forces me to learn the platform concepts rather than memorise a
plugin's convenience methods. And `NavigationDelegate.onNavigationRequest` covers the one
interception I actually need (the 3DS return URL).

**Switch criteria — the part worth saying out loud.** I'd move to `flutter_inappwebview`
the moment I need: document-start script injection (`WKUserScript` at `documentStart` /
`addDocumentStartJavaScript` — not exposed by `webview_flutter`'s public API), request-level
interception, custom URL schemes, or cookie sync with a native HTTP client.

---

## 3. GitHub Pages as the CMS/CRS origin

**Decision.** Static site in `docs/`, served over HTTPS by GitHub Pages: the CMS hotel-detail
page, the ARI fixtures, and (slice 4) the fake 3DS challenge page. One Cloudflare Worker
later, only for the Claude API proxy.

**Alternatives.** `loadHtmlString` (origin is `about:blank`, bizarre security semantics);
`loadFlutterAsset` (`file://`, can't `fetch`, makes token injection theatre); a local
`shelf`/`dart_frog` server; a full Dart backend on Cloud Run.

**Why.** Android blocks cleartext HTTP by default (API 28+), so a `http://localhost` WebView
needs a `network_security_config.xml` exception — an hour of platform config to make an
*unrealistic* setup work. A real HTTPS origin sidesteps that and makes the security story
genuine. It also removes a "let me start my backend" moment from a live screen-share, and
deploy-on-push is a free CI/CD beat.

**Consequence accepted.** Static JSON can't compute availability from a date range, so the
ARI evaluation lives in Dart inside `CrsRepository` — which is where the tests want it anyway.

---

## 4. Token injection: page-initiated handshake

**Decision.** The page asks for its session (`auth.request`) when it is ready; Dart replies
over the bridge.

**Alternatives.** `runJavaScript` after `onPageFinished` (races the page's own scripts —
flash of unauthenticated content, 401 on the page's first fetch, breaks on in-page nav);
token in a query param or fragment (lands in history, logs, `document.referrer` — never);
header on `loadRequest` (applies only to the initial main-frame request); cookie injection
via `WebViewCookieManager` (realistic, but `SameSite`/`Secure`/`HttpOnly` is its own swamp).

**Why.** The handshake inverts the timing dependency — there is no "did Dart inject in
time" question, because the page controls when it asks. It also gives token *refresh* a
natural home: the page 401s, re-asks, gets a fresh session.

**What broke.** _(fill in after building the naive version first — that's the point)_

---

## 5. Bridge protocol

**Decision.** One JS channel, discriminated by type. Envelope:
`{ "v": 1, "id": "…", "type": "room.selected", "payload": { … } }`.
A JS-side `Map<id, resolve>` gives async request/response over a one-way pipe.
A `bridge.hello` exchange negotiates supported versions. **Unknown types are logged and
ignored, never thrown.** Dart side parses into sealed `freezed` classes at the boundary.

**Alternatives.** One channel per message type — every new type then needs a native
registration, which means an app release.

**Why — the defining constraint of hybrid architecture.** The CMS page and the native app
ship on completely different clocks. Web deploys hourly; the app goes through review and
then sits on users' phones for months. **At any moment an old app is talking to a new page.**
So the protocol has to be versioned and both sides have to degrade gracefully.

---

## 6. Trust boundary: IDs in, prices re-derived natively

**Decision.** `room.selected` carries `{ roomId, rateId }` and **never** `price`, `currency`,
or `total`. Dart re-prices from `CrsRepository` before anything enters the cart. There is no
`payment.charge()` message — the web may *propose*, native *decides*. Navigation is
host-allowlisted; everything else opens externally. The injected token is short-lived and
scoped to CMS reads, kept out of `localStorage` and off `window`.

**Why.** `JavaScriptMessage` gives you **only the string** — no origin, no frame identity.
You cannot tell your CMS page from a third-party analytics script, an embedded iframe, or an
XSS payload in a hotel description. Every script in that WebView speaks with the full
authority of the bridge. (Lineage: Android's `addJavascriptInterface` was a reflection RCE
until API 17 — CVE-2012-6636. `@JavascriptInterface` exists because of it.)

So the trust model can't be per-message authentication. It has to be structural: shrink who
can talk, and shrink what talking can achieve. If the page lies or is stale, the worst
outcome is a detectable mismatch — not a $2,000 suite booked for $1.

---

## 7. Domain: availability is a property of a *night*, not a *stay*

**Decision.** The CRS grid — **room type × rate plan × date**.

- **Availability** — sellable on this date, gated by `stopSell`, `CTA` (closed to arrival),
  `CTD` (closed to departure), `minLOS` / `maxLOS`.
- **Rates** — amount per room type + **rate plan** per date. Rate plans are pricing products:
  BAR, non-refundable/advance-purchase, member, corporate — same room, different terms.
- **Inventory** — physical rooms of that type remaining that night.

A stay is therefore an *evaluation*, not a lookup: every night must pass independently,
arrival must not be CTA, departure must not be CTD, length must sit inside
`[minLOS, maxLOS]`, and the total is the **sum of nightly rates** (which is why hotel prices
are never a clean multiple).

**Alternatives.** Hotel → room → price. A shopping cart wearing a hotel costume.

**Why.** It's the single seam the whole app books against, it's the best test subject in the
project (pure, deterministic, dense with edge cases), and it makes "swapping my mock for a
real SynXis integration is a one-seam change" a true statement.

**Scoped out.** Occupancy-based pricing — price is flat per room; occupancy only gates
capacity via `maxOccupancy`.

---

## 8. Booking: hold-then-pay, with a persisted state machine

**Decision.**

```
IDLE → QUOTED → HOLD_PLACED → AUTH_PENDING → SCA_REQUIRED → SCA_RETURNED
     → CONFIRMED | FAILED | EXPIRED | UNKNOWN(recoverable)
```

Reserve inventory on a time-boxed hold, *then* authorise payment, then confirm.

**Alternatives.** Pay-then-book — simpler, and catastrophic when the last room goes between
charge and create: you're holding money with nothing to sell.

**Why.** Every state corresponds to something real, and the interesting failures become
modellable rather than catastrophic: a hold expires on its own, an authorisation can be
voided.

**Idempotency — where this usually goes quietly wrong.** The key is minted **once, when the
user commits**, and persisted **before any network call**, in the same transaction as the
in-flight record. The classic bug is generating it inside the retry helper, so every retry
carries a fresh key and idempotency does nothing except feel safe while double-booking
someone's honeymoon.

The state that justifies the whole mechanism is **"request sent, no response"** — timeout,
backgrounded app, killed process. You cannot resolve that by guessing. Only by replaying the
same key at launch and letting the server hand back the original outcome. Which is why the
machine is persisted and why app launch has a reconciliation step.

`SCA_REQUIRED → SCA_RETURNED` is the transition that forces this: the user can sit inside
their bank's page for four minutes while Android reaps the process.

---

## 9. Bloc for presentation — the booking machine is *not* a Bloc

**Decision.** `flutter_bloc` for UI state. But `BookingCoordinator` is a plain Dart service
registered in `get_it`, owning transitions and durable persistence. `BookingBloc` is a thin
adapter over it.

**Why.** A Bloc is a presentation-layer construct: scoped to a subtree, dies with the route,
answers "what should the screen show." The booking machine must survive process death, be
reconciled at launch *before any UI exists*, be versioned and migratable, and be testable
with no Flutter binding at all. None of that is presentation.

**Corollary.** No `hydrated_bloc` for booking state. It's automatic, schemaless and
forgiving — excellent for search filters and recent searches, exactly wrong for money.

---

## 10. Drift, not Hive or Isar

**Decision.** Drift for bookings, in-flight records, idempotency keys, cached quotes.
`flutter_secure_storage` for the session token (Keychain/Keystore — not the DB, not
SharedPreferences). `hydrated_bloc`/SharedPreferences for lossy UI preferences.
**Nowhere, ever:** PAN or CVV. The mock gateway returns a token and a `last4`; that's the
PCI line and I should be able to say why.

**Alternatives.** Hive (no real schema versioning, `typeId` collisions, original package
dormant); Isar (was excellent, maintenance unsettled, would mean picking between forks).

**Why.** Section 9 argues booking state needs versioned persistence with a migration path.
Drift is the only one of the three that lets me **demonstrate** that — a test that migrates
v1→v2 and asserts the data survived. Most portfolio projects have never considered migrations.

**Timebox.** 45 minutes. If codegen fights back, fall back to a versioned JSON journal with
the same concepts (explicit schema version, migration function, atomic write) and note the
swap here.

---

## 11. The LLM is confined to filter extraction

**Decision.** `String → SearchFilters`, nothing more. The model never sees inventory, never
produces a price, never ranks or names a property. Forced structured output via tool-use with
a strict schema — then validated in Dart anyway (unknown amenities dropped, `maxNightlyRate`
clamped, unparseable dates rejected). Same rule as the bridge: **untrusted input crossing a
boundary.** Parsed filters render as editable chips so the user can see and correct the parse.
The deterministic filter UI always works without it.

**Why.** Nothing about correctness depends on the model, which is precisely why it's safe to
ship into a high-traffic booking app. AI as an accelerator over a working product, never a
dependency.

**Testing it.** A golden set of ~15 phrases → expected filters, run in CI against **recorded**
responses (deterministic, free), plus a manually-triggered live eval reporting pass rate.

**Gotcha.** "Next weekend" is unanswerable without today's date and a timezone — both go in
the prompt context.

---

## 12. Testing: the bridge logic is pure Dart; the WebView is a thin adapter

**Decision.** A `BridgeTransport` interface — `send(String)` out, `Stream<String>` in.
`webview_flutter` gets a ~30-line implementation. Everything interesting — envelope parsing,
version negotiation, the correlation map, unknown-type rejection, IDs-only validation, the
auth handshake — sits behind it as ordinary Dart, driven by a `FakeTransport`.

**Why.** You cannot reliably drive *web page content* from `integration_test`; Flutter's
finders don't see inside the platform view. The naive "integration test the funnel end to
end" answer collapses into `sleep()` and screenshots on an emulator, flakily, in CI.

**The pyramid, by named crown jewels rather than a coverage target:**

| Test | What it proves |
|---|---|
| `searchOffers` table-driven | CTA arrival, minLOS-blocked middle night, sold-out night two, maxLOS boundary |
| Bridge protocol | Malformed JSON, unknown type, version skew, **a `room.selected` carrying a `price` that is ignored** |
| `BookingCoordinator` | Kill mid-flight, reconstruct from disk, replay same key, don't double-book |
| Drift migration | v1→v2 preserves bookings |
| `bloc_test` | State sequences on the presentation adapters |
| Widget | Price-changed interstitial; AI filter chips |
| One `integration_test` | Funnel wires together, WebView step stubbed via `FakeTransport` |

**Deliberately not done: broad golden tests.** They render differently across platforms and
CI font stacks and would eat a day of a 12-hour budget. Choosing not to golden-test is a
judgment call; framing it as one is stronger than a flaky suite.

**CI consequence.** `analyze` + `test` + coverage on every push (fast, free). The
`integration_test` emulator job runs nightly/manual, off the critical path — PR loop stays
under two minutes.
