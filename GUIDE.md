# Eagles Eye – Setup & User Guide

## 1. One-time setup (about 20 minutes)
1. Supabase project already exists: `https://fcbsvfuirwqqanlicxdr.supabase.co`. Its publishable key is already inside `index.html` (safe in a browser). **Never** put the secret / service_role key in any file.
2. Supabase → **SQL Editor** → paste all of `schema.sql` → **Run**. (If you ran an older version, run the new notification part and the `entries` constraint change only.)
3. Supabase → **Authentication → Providers → Email** → turn **OFF "Confirm email"**.
4. Upload `index.html` to your web host over **HTTPS** (needed for the camera), e.g. `public_html/eagleseye/index.html`.
5. Open the site → **Create a new account** with your name, mobile number and a PIN (6+ digits).
6. Make yourself admin: Supabase → SQL Editor → run (use your mobile number exactly as typed):
   `update profiles set role='admin', active=true, modules='{buy,pellet,foundry,dross}' where phone='9XXXXXXXXX';`
7. Log in. You now see all tabs. Go to **Items** and check/add items (UBC, Turning, Radiator are pre-loaded).
8. On each phone: Chrome ⋮ → *Add to Home screen* (Android) / Safari Share → *Add to Home Screen* (iPhone).

## 2. Roles and restrictions
| | Admin | Purchaser (outside staff) | Melting unit staff (internal) |
|---|---|---|---|
| Purchase entry (UBC/Turning/Radiator…) | everything | add only | add + edit |
| Party list + new party | yes | select / add | select / add |
| Slip photo | view all | **mandatory**, upload only | upload |
| Pellet, Melting, Dross entry | yes | **no** | yes (only modules ticked by admin) |
| Sales, Trading | yes | no | no |
| Dashboard, profit, averages, AI Insights | yes | **no** | **no** |
| Users, Items, Party history, Change history | yes | no | no |
| What they can see | all | only their own entries of the last 2 days | purchases + their modules' entries (needed for editing) |

Extra controls per user (Admin → Users): account on/off, role, which modules, and **which items** the person may buy (none ticked = all). Rules are enforced by the database (Row Level Security), not only by hiding screens.
Every insert / edit / delete is logged (who, when, old → new) in **Change history**. Deletes are soft: nothing is physically lost.
Stock protection: an entry that would make any stock negative (item, pellet, dross, processed metal, ingot) is blocked with a warning – record the missing purchase / pellet first.

## 3. Login and approval
1. Staff open the site → **Create a new account** (name, mobile, PIN). The account stays **inactive** ("Approval pending").
2. Admin opens **Users** (the dashboard shows "N user(s) waiting for approval") → tick **Account active**, choose **Role** (Purchaser / Melting unit staff / Admin), tick **Modules**, tick allowed **Items** → **Save**.
3. Staff log in again with mobile + PIN and see only their tabs. A forgotten PIN: delete the user in Supabase → Authentication → Users and let them register again.

## 4. Purchase entry (purchaser)
1. **Purchase** tab → date (today by default) → type party name or code (`P-001`) and pick from the list. New party: **Add new party** → name (+ optional mobile, village) → **Save party**. The system gives the ID automatically (P-001, P-002 …) and the party is reusable next time.
2. Choose item, enter **kg**, **rate ₹/kg**, **transport ₹** (actual amount of that trip).
3. Tap the photo field → camera opens → photograph the hand-written weight slip (compressed automatically; required for purchasers).
4. **Save**. Admin gets a mobile notification and sees the photo under **Party** → history.

### Party history while entering
As soon as a party is selected, the purchaser sees that party’s **last 5 purchases** (date, item, kg, rate, transport), the **last rate for the chosen item**, and the **30-day average rate of all parties**. If the entered rate is more than 5% above the party’s last rate (or the 30-day average) a warning appears. Purchasers see only these last 5 rows and the average, never profit, photos or other parties’ details. Admin sees the complete history, totals and slip photos under **Party**.

## 5. Mobile notification on every purchase
Pick one (both optional, both can be used):
* **Telegram**: Telegram → search **@BotFather** → `/newbot` → copy the token. Send any message to your new bot. Open `https://api.telegram.org/bot<TOKEN>/getUpdates` and copy `"chat":{"id":123456789}`. Run in SQL Editor:
  `insert into app_settings values ('telegram_token','<TOKEN>'),('telegram_chat','<CHAT_ID>');`
* **ntfy** (no account): install the *ntfy* app, subscribe to a long random topic, e.g. `eagles-eye-7391-kd82`, then run:
  `insert into app_settings values ('ntfy_topic','eagles-eye-7391-kd82');`
Message example: `NEW PURCHASE: Ramesh | UBC | 1200 kg @ Rs 148 | transport Rs 2500 | by Suresh`.
The notification is sent by the database itself; if it fails, the purchase is still saved.

## 6. Entering the other modules (melting unit staff / admin)
* **Pellet**: supplier, kg, rate, transport.
* **Melting**: kg of each item charged, pellet used (kg), ingot output (kg), dross output (kg), **labour ₹ per kg of input** (e.g. 500 kg × ₹3 = ₹1,500 automatically), other cost ₹ (power etc.).
* **Dross** (choose type): *Sent for processing* (dross kg, kg returned, **charge ₹ per kg of dross**, transport ₹), *Remelt* (kg remelted, ingot obtained, pellet kg, **labour ₹ per kg**, transport ₹), *Sell dross* (kg, rate).
* **Sales / Trade** (admin): buyer, kg, rate, transport; trade has Buy/Sell, party, item, charges.

## 7. How everything is calculated
* Purchase landed cost = kg × rate + transport. Stock uses a **moving average** per item.
* Melting batch cost = material at average cost + pellet kg × average pellet rate + **labour rate × input kg** + other cost. Ingot cost/kg = batch cost ÷ ingot kg (moving-average pool, remelt costs added).
* Dross process: ₹/kg × dross kg + transport; remelt: material (processed metal at cost) + pellet + labour ₹/kg × kg + transport. Both stages add to ingot cost (no double counting).
* Sale profit = sale amount − ingot cost (average) − transport. Total profit = ingot sales profit + dross/residue income + trading profit.
* Recovery = ingot ÷ input; dross % ; unexplained loss = (input − ingot − dross) ÷ input; pellet kg per ton.
* Periods: 7 days, 30 days, this month, all time.

## 8. AI Insights (admin only)
Learns each item's recovery, dross % and pellet use from past melts (ridge regression on the mixture), then gives: best batch, most / least profitable item, items with too little data (suggests test batches), batches that under-performed, a suggested mix for your current stock (best recovery or best profit), a mix calculator with nearest past melts, stock cost ranking, purchase-price trend, **cost structure per kg of ingot**, **party price comparison**, **dross: process vs sell decision**, stock cover in days, recovery drift and labour-cost rise alerts.
