# Decision log

This is a build journal, not a spec. Each section tells the same small story: here was the
fork in the road, here is the path I took, here is what I gave up to take it — and, as the
build goes on, here is what it cost me that I didn't see coming.

That last part is the only part that's hard to fake. Anyone can list alternatives from a
blog post. Only someone who actually built the thing can tell you what went wrong at 11pm.

---

## 0. What this project is optimising for

There is a technical screening one to two weeks out and roughly twelve hours to prepare for
it. That constraint decides everything below.

I could have spent those hours talking — rehearsing answers for the recruiter screen without
writing code. Or I could have built the polished three-to-four-week portfolio repo the
original PRD describes, and arrived with a third of it finished. Neither survives contact
with what a screening actually measures.

A screening asks whether I can *explain* hybrid architecture, the booking domain, and the
places payments fail. It does not ask whether my hotel cards are pretty. So I inverted the
PRD's milestone order and built the things I currently cannot claim from experience — the
WebView bridge, the CRS availability grid, idempotent booking — and left the things that
are cheap to bolt on afterwards.

Deliberately outside the twelve hours: search UI, results list, image galleries, AI search,
loyalty, CI, README polish, the demo video. All of it is post-screening work, and saying so
plainly is better than pretending I ran out of time.

---

## 1. Walking skeleton, hard parts first

The tempting shape for a project like this is three throwaway spikes — one for the WebView,
one for the domain, one for persistence. Fast, and each one works. The problem is that
nothing ever meets anything else, so no integration pain ever happens, and there's nothing
to screen-share at the end. The PRD's own front-to-back order has the opposite failure: it
spends the first days on routing and hotel cards, and the risky part arrives last.

So instead: one app, grown outward from a deliberately ugly first slice that runs straight
through the single riskiest thing in the project — the JS↔Dart bridge. No search, no
theming, one route.

The reason is almost entirely about the interview. Good answers are stories, and stories
need friction. A spike that works in forty minutes teaches you nothing you'd want to say
out loud.

---

## 2. `webview_flutter`, alone

The original PRD listed both `webview_flutter` and `flutter_inappwebview`. Two native view
implementations and two bridge APIs inside one app is a smell, so the first thing to decide
was which one — and the answer is the first-party `webview_flutter`, on its own.

`flutter_inappwebview` is the more capable package by a wide margin. It shows up constantly
in production booking apps, and for a good reason: 3DS redirect flows want request-level
interception, and that is exactly what it's good at. Choosing against it is choosing a
smaller surface on purpose.

The small surface is the point. It forces me to learn the platform concepts underneath
rather than memorise a plugin's convenience methods, and `NavigationDelegate.onNavigationRequest`
already covers the one piece of interception I genuinely need — catching the 3DS return URL.

The part worth saying out loud in a room is when I'd switch. The moment I need
document-start script injection (`WKUserScript` at `documentStart`, or
`addDocumentStartJavaScript` — neither exposed by `webview_flutter`'s public API),
request-level interception, custom URL schemes, or cookie sync with a native HTTP client,
I move to `flutter_inappwebview` and don't argue about it.

---

## 3. GitHub Pages as the CMS/CRS origin

The WebView has to load *something*, and the something turns out to matter more than it
looks. My first instinct was `loadHtmlString`, until I remembered the origin ends up
`about:blank` with genuinely bizarre security semantics. `loadFlutterAsset` is worse in a
subtler way: it serves from `file://`, so the page can't `fetch`, which makes the entire
token-injection story theatre. A local `shelf` or `dart_frog` server is honest but drags a
"let me start my backend" moment into a live screen-share. A real Dart backend on Cloud Run
is a different project.

What killed the local-server option outright was Android. Cleartext HTTP is blocked by
default from API 28, so a `http://localhost` WebView needs a `network_security_config.xml`
exception — an hour of platform configuration spent making an *unrealistic* setup work.

So: a static site in `docs/`, served over HTTPS by GitHub Pages. It hosts the CMS
hotel-detail page, the ARI fixtures, and later the fake 3DS challenge page for slice 4. One
Cloudflare Worker joins it eventually, but only as a proxy for the Claude API. A real HTTPS
origin makes the security story genuine instead of staged, removes the backend-startup beat
from a demo, and gives me deploy-on-push as a free CI/CD talking point.

The cost is real and I accepted it knowingly: static JSON cannot compute availability across
a date range. So ARI evaluation lives in Dart, inside `CrsRepository` — which, conveniently,
is exactly where the tests wanted it anyway.

---

## 4. Token injection: a page-initiated handshake

Every option here is a race except one.

`runJavaScript` after `onPageFinished` races the page's own scripts, and loses in ways that
are visible to users: a flash of unauthenticated content, a 401 on the page's first fetch,
and a clean break the moment the page navigates in-place. Putting the token in a query param
or a fragment lands it in history, in logs, and in `document.referrer` — that one isn't a
trade-off, it's just wrong. A header on `loadRequest` applies only to the initial main-frame
request and nothing after it. Cookie injection through `WebViewCookieManager` is the most
realistic of the alternatives, but `SameSite`, `Secure` and `HttpOnly` interactions are a
swamp I don't want to wade into for a twelve-hour build.

So the page asks. When it's ready, it sends `auth.request`, and Dart answers over the bridge.

That inversion is the whole trick: there is no longer a question of whether Dart injected in
time, because the page decides when it's time. Token *refresh* gets a natural home too — the
page takes a 401, asks again, and gets a fresh session without any special machinery.

**What broke.** I built the push version first, on purpose, to watch it fail. On an emulator
the token landed at **+43ms**. The page's own script had run at +0ms, rendered anonymous, and
already fired its personalised request.

Forty-three milliseconds is a small number, and for a while I thought that was the finding.
It isn't. The duration is the least interesting part, because the *ordering* is guaranteed —
`onPageFinished` fires by definition after the document is parsed and inline scripts have run.
There is no device fast enough to win that. It isn't a race I might lose; it's one I cannot
win. A one-millisecond gap would be exactly as broken.

Which is what makes the fix architectural rather than a matter of tuning. "Just inject
earlier" isn't available: `webview_flutter` exposes no document-start user script. That turned
the switch criterion in §2 from something I'd read into something I'd measured.

The handshake version renders authenticated at **+5ms**, and the number that matters is that
it lands before first meaningful paint rather than after it. Eight times faster is the boring
framing. Never rendering unauthenticated at all is the real one.

One thing I got wrong in my own head, and had to be corrected on: the token still travels back
via `runJavaScript`. The JS channel is one-way, page to app — it's how the page *asks*. The
reply uses exactly the same mechanism the naive version used. What changed is not the
transport, it's the **trigger**: the page now tells me when it's ready instead of me guessing.
Easy to describe wrong, and describing it wrong while the code says otherwise is the worst
possible outcome in a screen-share.

The naive screen is still in the repo as a second route rather than deleted. The two timelines
side by side are the demo.

---

## 5. Bridge protocol

One JS channel, with messages discriminated by a `type` field, wrapped in an envelope:

```json
{ "v": 1, "id": "…", "type": "room.selected", "payload": { … } }
```

A `Map<id, resolve>` on the JS side turns that one-way pipe into async request/response. A
`bridge.hello` exchange negotiates which versions each side understands.

Two things changed once I built it, and both are worth recording because the plan was wrong.

I had written that unknown types would be *logged and ignored*. Ignoring turns out to be the
bug. The page is holding a pending promise against that id, so silence isn't safe, it's a
hang. Unknown types now get a `bridge.error` with `unsupported_type` — the handler never runs,
but the page always gets an answer. The page also puts a five-second timeout on every request,
because I shouldn't ask it to trust the native side to be well-behaved either.

I had also planned to parse into sealed `freezed` classes. I hand-wrote `BridgeEnvelope`
instead. A generated `fromJson` throws on unexpected shapes in ways I don't control, and this
is the one place in the app where "never throws" is the actual requirement — a third-party
script posting garbage must not be able to take the app down. So `tryParse` returns `null` for
anything malformed and there are fifteen hostile-input cases pinning that down. Codegen is a
fine default; a trust boundary is where you stop taking defaults.

The obvious alternative is a channel per message type, which is tidier until you notice that
every new message type then requires a native registration, and a native registration means
an app release.

Which is the defining constraint of hybrid architecture, and the reason this section exists
at all: the CMS page and the native app ship on completely different clocks. The web deploys
hourly. The app goes through review and then sits on people's phones for months. At any given
moment, an old app is talking to a new page. The protocol has to be versioned, and both sides
have to degrade gracefully, because there is no moment when everyone is on the same version.

**What broke.** `on()` refused registrations for `bridge.error` but allowed `bridge.hello`.
Since hello is intercepted before handler lookup, registering a hello handler stored something
that could never fire, and nothing anywhere said so. A partial guard is worse than no guard —
no guard at least fails consistently. All three protocol-owned types are reserved now.

---

## 6. The trust boundary: IDs in, prices re-derived natively

Here is the fact that shapes this entire section: `JavaScriptMessage` gives you **only the
string**. No origin. No frame identity. You cannot distinguish your own CMS page from a
third-party analytics script, from an embedded iframe, or from an XSS payload sitting in a
hotel description someone typed into a CMS field. Every script inside that WebView speaks
with the full authority of the bridge.

There's history behind that, too. Android's `addJavascriptInterface` was a reflection-based
RCE until API 17 — CVE-2012-6636. The `@JavascriptInterface` annotation exists because of it.

If you can't authenticate individual messages, the trust model has to be structural instead:
shrink who is able to talk, and shrink what talking can achieve.

So `room.selected` carries `{ roomId, rateId }` and never `price`, `currency`, or `total`.
Dart re-prices from `CrsRepository` before anything reaches the cart. There is no
`payment.charge()` message at all — the web may *propose*, native *decides*. Navigation is
allowlisted by host, and anything else opens in the external browser. The injected token is
short-lived, scoped to CMS reads, and kept out of `localStorage` and off `window`.

The result is that a lying or stale page produces a detectable mismatch — not a $2,000 suite
booked for $1.

---

## 7. Availability is a property of a *night*, not a *stay*

The intuitive model is hotel → room → price. It's also a shopping cart wearing a hotel
costume, and it falls apart the first time someone asks why a three-night stay isn't three
times the nightly rate.

The real structure is the CRS grid: **room type × rate plan × date**, with three distinct
things living on it.

**Availability** is whether the room is sellable on that specific date, gated by `stopSell`,
`CTA` (closed to arrival), `CTD` (closed to departure), and the `minLOS` / `maxLOS` bounds.
**Rates** are an amount per room type *and* rate plan, per date — rate plans being pricing
products, so BAR, non-refundable/advance-purchase, member and corporate are the same room
sold on different terms. **Inventory** is the count of physical rooms of that type left that
night.

Once it's laid out that way, a stay stops being a lookup and becomes an evaluation. Every
night has to pass on its own. Arrival must not land on a CTA date, departure must not land
on a CTD date, the length has to sit inside `[minLOS, maxLOS]`, and the total is the sum of
the nightly rates — which is precisely why hotel prices are never a clean multiple of
anything.

I picked this as the domain centrepiece because it's the one seam the whole app books
against, because it's the best test subject in the project (pure, deterministic, thick with
edge cases), and because it makes "swapping my mock for a real SynXis integration is a
one-seam change" a statement I can defend.

Scoped out: occupancy-based pricing. Price is flat per room here; occupancy only gates
capacity through `maxOccupancy`.

---

## 8. Booking: hold-then-pay, on a persisted state machine

The simpler design is pay-then-book, and it's catastrophic in a specific way. If the last
room goes between the charge and the reservation, you are holding someone's money with
nothing to sell them.

So inventory is reserved first, on a time-boxed hold; then payment is authorised; then the
booking is confirmed. The machine looks like this:

```
IDLE → QUOTED → HOLD_PLACED → AUTH_PENDING → SCA_REQUIRED → SCA_RETURNED
     → CONFIRMED | FAILED | EXPIRED | UNKNOWN(recoverable)
```

Every state there corresponds to something real in the world, which is what turns the
interesting failures from catastrophes into things you can model: a hold expires by itself,
an authorisation can be voided.

Idempotency is where this design usually goes quietly wrong, so it's worth being precise.
The key is minted **once, when the user commits**, and persisted **before any network call**,
in the same transaction as the in-flight record. The classic bug is generating it inside the
retry helper — every retry then carries a fresh key, and idempotency does nothing at all
except feel safe while double-booking somebody's honeymoon.

The state that justifies the entire mechanism is **"request sent, no response"**: a timeout,
a backgrounded app, a killed process. You cannot resolve that by guessing. The only way out
is to replay the same key at launch and let the server hand back the original outcome — which
is why the machine is persisted, and why app launch has a reconciliation step before anything
else happens.

`SCA_REQUIRED → SCA_RETURNED` is the transition that forces the issue. A user can sit inside
their bank's page for four minutes while Android quietly reaps the process behind them.

---

## 9. Bloc for presentation — but the booking machine is not a Bloc

`flutter_bloc` handles UI state, which is what it's for. The booking machine deliberately
sits outside it: `BookingCoordinator` is a plain Dart service registered in `get_it`, owning
transitions and durable persistence, and `BookingBloc` is a thin adapter over it.

A Bloc is a presentation-layer construct. It's scoped to a subtree, it dies with the route,
and it answers the question "what should this screen show right now." The booking machine has
to survive process death, be reconciled at launch *before any UI exists at all*, be versioned
and migratable, and be testable without a Flutter binding anywhere in sight. None of that is
presentation.

Which also rules out `hydrated_bloc` for booking state. It's automatic, schemaless and
forgiving — exactly right for search filters and recent searches, and exactly wrong for money.

---

## 10. Drift, not Hive or Isar

Bookings, in-flight records, idempotency keys and cached quotes go in Drift. The session token
goes in `flutter_secure_storage`, backed by Keychain and Keystore — not the database, and
certainly not SharedPreferences. Lossy UI preferences can live in `hydrated_bloc` or
SharedPreferences where losing them costs nothing. PAN and CVV go nowhere, ever: the mock
gateway hands back a token and a `last4`, and that boundary is the PCI line — I should be able
to explain why it sits there.

The alternatives both had disqualifying problems rather than merely worse ergonomics. Hive has
no real schema versioning, invites `typeId` collisions, and its original package is dormant.
Isar was genuinely excellent, but its maintenance situation is unsettled enough that picking
it now means picking between forks.

The deciding argument comes straight from §9: if booking state needs versioned persistence
with a migration path, then Drift is the only one of the three that lets me *demonstrate*
that — a test that migrates v1→v2 and asserts the data survived. Most portfolio projects have
never so much as considered migrations.

This one is timeboxed to 45 minutes. If codegen fights back, the fallback is a versioned JSON
journal carrying the same three concepts — explicit schema version, migration function, atomic
write — and a note here recording the swap.

---

## 11. The LLM is confined to filter extraction

The model does exactly one thing: `String → SearchFilters`. It never sees inventory, never
produces a price, never ranks a property and never names one. Output is forced through
tool-use with a strict schema, and then validated in Dart anyway — unknown amenities dropped,
`maxNightlyRate` clamped, unparseable dates rejected. It's the same rule as the bridge:
untrusted input crossing a boundary, treated as such. The parsed filters render as editable
chips so the user can see the parse and correct it, and the deterministic filter UI works
perfectly well when the model is unavailable.

Nothing about correctness depends on it, which is precisely what makes it safe to ship into a
high-traffic booking app. AI as an accelerator on top of a working product, never as a
dependency underneath one.

Testing it is a golden set of about fifteen phrases mapped to expected filters, run in CI
against **recorded** responses so it stays deterministic and free, plus a manually-triggered
live eval that reports a pass rate.

One gotcha worth naming: "next weekend" is unanswerable without today's date and a timezone.
Both go into the prompt context.

---

## 12. Testing: the bridge logic is pure Dart, the WebView is a thin adapter

The naive plan is to integration-test the funnel end to end. It collapses almost immediately,
because you cannot reliably drive *web page content* from `integration_test` — Flutter's
finders don't see inside the platform view. What you get instead is `sleep()` calls and
screenshots on an emulator, flaking in CI.

So the seam moves. A `BridgeTransport` interface — `send(String)` out, `Stream<String>` in —
gets a roughly thirty-line `webview_flutter` implementation, and everything actually
interesting sits behind it as ordinary Dart driven by a `FakeTransport`: envelope parsing,
version negotiation, the correlation map, unknown-type rejection, IDs-only validation, the
auth handshake.

Rather than chase a coverage percentage, the pyramid is described by its crown jewels:

| Test | What it proves |
|---|---|
| `searchOffers` table-driven | CTA arrival, minLOS-blocked middle night, sold-out night two, maxLOS boundary |
| Bridge protocol | Malformed JSON, unknown type, version skew, **a `room.selected` carrying a `price` that is ignored** |
| `BookingCoordinator` | Kill mid-flight, reconstruct from disk, replay same key, don't double-book |
| Drift migration | v1→v2 preserves bookings |
| `bloc_test` | State sequences on the presentation adapters |
| Widget | Price-changed interstitial; AI filter chips |
| One `integration_test` | Funnel wires together, WebView step stubbed via `FakeTransport` |

Broad golden tests are deliberately absent. They render differently across platforms and CI
font stacks, and they would eat a day out of a twelve-hour budget. Choosing not to golden-test
is a judgment call, and framing it as one is a stronger position than shipping a flaky suite.

That shapes CI too: `analyze`, `test` and coverage run on every push, which is fast and free.
The `integration_test` emulator job runs nightly or on demand, off the critical path, so the
PR loop stays under two minutes.

A note on vocabulary, because it's a real distinction and I got it wrong out loud once:
`FakeTransport` is a **fake**, not a mock. It's a working in-memory implementation with a
`StreamController` and a list of what got sent — not something configured with expectations
and asserted on afterwards. Calling it a mock invites "so what did you assert on the mock?",
which is a question about a thing I didn't build.

**What broke, and it's the interesting one.** `FakeTransport.send` never failed. So every send
path in the protocol was tested against a transport that always succeeds — and `runJavaScript`
genuinely throws in production, when the page has navigated away or the controller has been
disposed. Because the stream subscription discards the future `_onRaw` returns, that surfaced
as an *unhandled* async error: the bridge kept running and the failure simply vanished.

Forty-four passing tests didn't catch it. I found it by explaining my own code out loud and
noticing the sentence didn't hold. The fix funnels every send through one guarded exit, which
is also the obvious place to hang telemetry later. The fake grew a `failSends` flag, and I
checked the new tests actually fail without the fix — a test that passes either way is worse
than no test.

The general lesson is the honest limit of a fake: **it only fails in the ways you thought to
make it fail.** A seam buys you fast, deterministic tests. It does not buy you imagination
about how the real thing breaks.
