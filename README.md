# LuxStay

A WebView-hybrid hotel booking app in Flutter, built to exercise the architecture a
premium travel product actually runs on: a native shell around CMS-rendered web screens,
a CRS-style availability/rates/inventory model, and an idempotent booking flow with a
3DS/SCA step.

**It is a simulation.** There is no real SynXis, Salesforce, or Leonardo integration, and
no real payment capture. The point is that the *seams* are real — swapping the mock CRS for
a live one is a one-repository change.

## Why it's built in this order

Hard parts first, ugly on purpose. The WebView bridge, the ARI model, and the booking state
machine come before search, galleries, or theming — because those three are where the
design decisions live.

**→ [`DECISIONS.md`](DECISIONS.md)** is the real document: every choice, what else was on
the table, why, and what broke along the way.

## Layout

```
lib/core/bridge/      JS↔Dart protocol — envelope, correlation, version negotiation
lib/features/         search · detail · booking   (domain / data / presentation)
docs/                 GitHub Pages: mock CMS pages + ARI fixtures, served over HTTPS
```

## Status

Slice 0 — scaffold. In progress.
