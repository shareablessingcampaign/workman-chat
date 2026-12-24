# GearLink

Rent camera gear, buy and sell gear, and hire creatives or repair technicians in Uganda.
A single-page web app (PWA) on GitHub Pages, with Supabase for sign-in, database and photo storage.

## Files
- `index.html`: the whole app. `idcheck.js`: on-device ID pre-check. `sw.js`: offline shell. `config.js`: switches (Google sign-in).
- `sql/`: the database. Every rule that protects member data lives here, so it can be reviewed and restored.

## Database: run the files in number order, once each
| File | Purpose | Safe to run again? |
|---|---|---|
| `01-first-install-v2-...` | Creates the tables and rules. **Deletes listings, bookings and chats. Never run it on a live project.** | No |
| `02` to `11` | ID check, AI report, market and badges, saves, photo storage, security, National ID hashing, Coming soon interest (09), Wanted board and condition photos (10), Premium and quotations (11) | Yes |

Not in this folder yet: the SQL for notices, payment records, message ticks and admin stats (app versions 14 to 27). Export it from Supabase and add it here as `09-...`.

## After each release
1. Upload the files to the repository with a message that says what changed, for example `v29: server-side National ID hash`.
2. Run any new file from `sql/` in the Supabase SQL Editor.
3. Reopen the app from the live link. The version shows in Profile.

## Security notes
- The `sb_publishable_` key in `index.html` is public by design. Never put a `service_role` key or a Google client secret in this repository.
- Sign-in, photo and ID rules are enforced in the database, not only in the browser.

## v34
- Run `sql/12-v34-voice-calls.sql` once in Supabase SQL Editor (creates the `calls` table with security rules).
- Voice calls: Call button in a chat. Works only while both people have GearLink open. Optional relay for networks that block direct calls: add `turn:{urls:['turn:HOST:3478'],username:'...',credential:'...'}` inside `window.GL` in config.js (use a free-tier relay account; these values are visible to anyone who opens the site).
- WhatsApp sharing: Gold/Premium turn it on in Settings. It only adds Send on WhatsApp and Share PDF buttons on receipts and quotations.
- Auto-reply: run `sql/13-v34-auto-reply.sql` once. Members set it in Settings > Quick auto-reply (off by default, 500 characters max).

## v35
- Run `sql/14-v35-guest-browsing.sql` once. Visitors can then browse without an account; GearLink asks them to sign up when they try to book, message, save, list, call or open Bookings/Profile.
- Guests see only: owner first name, region, photo, badge, rating. Exact addresses are hidden (area only).

## v36
- Ringtone for incoming calls and a ringback tone for the caller (made with the phone's audio, no files).
- Relay for blocked networks: create a free account at metered.ca, make an app, then put `turnApp` (your app name) and `turnKey` (your API key) in config.js:
  `window.GL={google:true,turnApp:'yourappname',turnKey:'YOUR_API_KEY'};`

## v37
- Run `sql/15-v37-call-ringing.sql` once (adds the "phone received the call" signal).
- Calls show Calling..., then Ringing... when the other phone really got it; if not, "not on GearLink right now" with Leave a message (posts a missed-call line in the chat).
- Pulsing rings round the profile photo while ringing; rings follow the voice during a call.
- Notices on Home are now small one-line rows.

## v38
- Stays signed in: the app retries loading your account at start (slow network) and never drops to guest if a saved login exists. App info shows "Saved login on this phone" and recent login events.
- config.js is NOT in this zip (it holds the relay password). Keep your existing config.js on GitHub.

## v39
- Run `sql/16-v39-calls-cleanup.sql` once (old call rows delete themselves).
- Fixes: WhatsApp button false error, receipt date, My badges safety.
- Settings > Voice calls: optional "Hide my internet address on calls" (uses the relay).
- config.js is NOT in this zip. Keep your existing config.js on GitHub.

## v41
- Call screen: Speaker button (loud speaker on/off, remembered). Talk time is saved in the chat when a call ends.
- Run `sql/17-v41-auto-reply-skip-call-notes.sql` once (auto-reply ignores the call notes).
- config.js is NOT in this zip.

## v42
- Run `sql/18-v42-online-status-and-auto-reply.sql` once.
- Auto-reply only when the member is not online in the app. Chat bubbles smaller (WhatsApp-like) with call cards (missed / received). Quotations also post a message in chat. Calls keep the screen awake.
- Speaker button: browsers cannot use the phone earpiece; the button switches between normal and quiet volume.
- config.js is NOT in this zip.

## v43-v45
New gear look: photo hero carousel (img/hero1-3.webp), round category icons, motion, glowing protection card. No SQL. Replace img/hero*.webp with your own photos (same names) to change the banner.

## v46
Chat redesign (photos, booking cards, tick/X), relay privacy automatic (switch removed). No SQL.

## v47
Me page tidy, sign-out confirm (returns to start screen with Google). No SQL.

## v48
Chat photo opens profile with listings; booking card/pill opens listing; banner swipe switches Rent/Hire/Buy page. No SQL.

## v49
Banner auto-slides; only user swipe changes the list.

## v50
Wanted board edit/reopen. Run sql/19-v50-wanted-edit.sql once.

## v51
Wanted board shortcut on Home/Creatives/Buy and sell.

## v52
Privacy (name on ID hidden) + admin Reports screen. Run sql/20-v52-privacy-and-reports.sql once.

## v53
Report alerts. Run sql/21-v53-report-alerts.sql; optional email: sql/21b template (fill values in Supabase only).

## v54
Admin can email/warn members. Run sql/22-v54-admin-email-members.sql.

## v55
Similar listings (You may also like) + icon purpose restored to any maskable. No SQL.

## v56
Admin member page: email, phone, checklist, email to finish registration. Run sql/23-v56-admin-member-contact.sql.

## v57
Badge request before registration + automatic email. Run sql/24-v57-badge-request-auto-email.sql.

## v58 - Restrict / blacklist members
Run `sql/25-v58-restrict-members.sql` once. Admin > Reports shows "Members with reports" (Flagged = more than 3 different reporters). Restrict (reason required) hides the member's listings from others and blocks booking, messaging, listing and Wanted posts; Lift restriction undoes it. Warnings use the existing Email button.

## v59 - One chat per person, trust score, vouch feed
Run `sql/26-v59-trust-and-vouch-feed.sql` once (needs SQL 25 first). Messages: all chats with one person are one conversation, with "About: item" dividers. Trust score 0-100 with levels New / Trusted / Top trusted (new members can still rent anything). Owners can "Ask the community" about a renter; members who completed a booking with them can vouch (Me > Vouch feed). Share my trust card makes a PNG for WhatsApp. Condition photos are advised, not required.

## v60 - Updates (24-hour status), trust card link and photo
Run `sql/27-v60-status-updates.sql` once. Home shows a row of circles: tap + to post a photo of a product or service (caption and optional listing link). It disappears after 24 hours. The trust card now carries your profile photo and a link; tapping `?m=<member number>` opens that member's profile in GearLink. Fixed: `sw.js` had become empty since v45 (offline shell restored).

## v61 - Animated trust card
Share my trust card now makes a 6-second 9:16 video (ring draws, photo and tick pop in, numbers count up) plus the still picture. No new SQL.

## v62 - Trust card video fixed (full 6 seconds)
The card video is now encoded frame by frame (WebCodecs H.264, own MP4 writer), so it is always 6 s, 30 fps, 720x1280. The old recorder is kept only as a fallback. No new SQL.
