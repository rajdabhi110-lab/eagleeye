# Eagles Eye – Aluminium Scrap Melting Business Web App (handover)

Language of UI: **English**. Labour/process charges are entered **per kg** (melting: ₹/kg of input; dross process and remelt: ₹/kg of dross); transport is entered as an actual lump sum each time. Mobile-first web app (PWA-style), installable on Android and iOS via "Add to Home Screen". Hosting: owner's own web host (static files, HTTPS). Backend: Supabase (Auth + Postgres + Storage, Row Level Security).

## Files
- `schema.sql` – tables, roles, RLS policies, audit triggers, private storage bucket `slips`.
- `index.html` – working phase 1 app (login, party, photo slips, pellet/foundry/dross entries, admin users/items/party history/audit).
- `aluminium_hisab.html` – reference prototype (single user) containing the full business logic and AI insights to be ported into the admin dashboard.

## Roles (enforced by RLS, not only by UI)
| Role | Access |
|---|---|
| admin | everything: all modules, dashboard, profit, insights, users, items, audit log, party history with photos |
| ext (outside staff) | Buy module only. Select existing party or add new party (auto code P-001). Item/weight/rate/transport + **mandatory photo of hand-written weight slip**. Sees only own entries of last 2 days. Cannot edit or delete. |
| int (internal staff) | Buy, Pellet, Foundry (melting), Dross modules: add + edit entries. **No** dashboard, profit, averages or insights. |

Admin can per user: activate/deactivate, set role, tick modules, restrict allowed items (empty = all), add/remove items (soft delete only).
Signup: staff self-register with mobile number + PIN; account inactive until admin approves.
Every insert/update/delete is written to `audit_log` (who, when, old, new). Deletes are soft (`deleted=true`).

## Modules and fields
- **Buy**: date, party, item (UBC / turning / radiator / admin-defined), kg, rate ₹/kg, transport ₹ (actual each time), slip photo (compressed JPEG, private storage, path `<uid>/<uuid>.jpg`, admin views via signed URLs).
- **Party history (admin)**: per party – number of visits, total kg, weighted avg rate, total transport, per-item totals, list with slip photos.
- **Pellet**: purchase kg, rate, transport (average cost used in melting).
- **Foundry/melting batch**: kg of each item used, pellet kg used, ingot kg out, dross kg out, other cost (labour/power).
- **Dross**: (a) send for processing: sent kg → back kg, process/labour charge, transport out + in; (b) remelt processed metal: kg, ingot got, pellet, labour, transport; (c) sell dross kg × rate. Example cycle: 1000 kg dross → 800 kg back → 600 kg ingot, two labour and two transport charges, all added to ingot cost.
- **Sales (phase 2)**: ingot sale kg, rate, transport (actual), buyer.
- **Trading (phase 2)**: direct buy/sell of UBC, turning, ingots of other companies, with transport and other charges, separate stock and profit.

## Calculation rules (see reference prototype)
- Moving-average cost per item: purchase landed cost = kg×rate + transport. Melt consumes stock at average cost (fallback: last purchase price).
- Batch cost = material cost + pellet (avg pellet rate) + other cost. Ingot cost/kg = batch cost / ingot kg (moving average pool, remelt cost added).
- Recovery % = ingot/input; dross % = dross/input; unknown loss % = (input − ingot − dross)/input; pellet kg per ton input.
- Sale profit = amount − (kg × avg ingot cost) − transport. Total profit = ingot sales profit + dross income + trading profit.
- **Stock check**: an entry that makes any stock negative (item, pellet, ingot, dross, processed metal) is blocked with a warning ("add pellet purchase first").
- Transport and labour are entered as actual values each time (no fixed rates). LME/NALCO are not used.

## Admin dashboard (phase 3)
Live stock with ₹/kg, transport totals (inward / dross / outward), labour and pellet cost, 7-day / 30-day / this-month / all-time periods, KPIs (profit, recovery), alerts (loss %, overstock, pellet days left, stock mismatch).

## AI insights (phase 3, admin only)
Learn per-item recovery, dross % and pellet use from past melts by ridge regression on mixture fractions (weights = input kg, small ridge toward overall mean, clamp ≥ 0). Features: stock cost ranking (highest/lowest), purchase price trend per item, batch recovery actual vs predicted (flag ≥ 2 points below), item ranking by margin, suggested mixture for N kg (max 60% of one item; modes: best recovery / best profit), mixture simulator with nearest historical batches (cosine similarity), advice to test items with < 3 batches.

## Later
Party ledger with payments, weighing-slip numbers, grade/deduction %, month lock + CSV export for accountant, staff-wise audit, offline queue for photo upload.
