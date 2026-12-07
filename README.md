# GearLink

A marketplace app for Uganda: lenders list camera equipment, creatives list services, and renters book them. One account can rent, lend and offer a service.

## Put it online with GitHub Pages (free)

1. Create a public GitHub repository, for example `gearlink`.
2. **Add file > Upload files**, drag in everything in this folder (`index.html`, `favicon.svg`, `manifest.webmanifest`, three `.png` icons, this README) and commit.
3. **Settings > Pages > Deploy from a branch**, choose `main` and `/ (root)`, Save.
4. After about a minute the app is at `https://YOUR-USERNAME.github.io/gearlink/`. On a phone open it in Chrome and choose **Add to Home screen**.

## What works today (shared, powered by Supabase)

Email and passcode sign-in on any phone; full registration (phone, National ID number and photo, next of kin); listings and photos that everyone sees; separate Equipment and Service slots; booking requests, accept and decline; handover by QR or 6-digit code; availability shared across phones; chat with unread counts and blocking of phone numbers and outside-payment talk; reviews and vouching; reports. Private details (National ID, next of kin, phone) are protected by Row Level Security; phone numbers are shown only after an accepted booking.

Setup: run `gearlink-supabase-v2.sql` once in the Supabase SQL Editor. The project URL and publishable key are at the top of `index.html`.

## Where you need a backend, and what you can register for free

| Need | Why a server is needed | Service to register | Free? |
|---|---|---|---|
| Shared accounts, listings, bookings, chats | Data must live off the phone | Supabase (Postgres, Auth, Realtime, Row Level Security) | Free tier, with limits and pausing after a week idle |
| Photo storage | Photos are stored in the phone today | Supabase Storage | Free tier (1 GB at last check) |
| Email sign-in and reset emails | Browsers cannot send email | Brevo or Resend as custom SMTP for Supabase | Free tiers with daily caps |
| Phone number check (SMS code) | Needs an SMS gateway | Africa's Talking | Sandbox free, live SMS is pay per message |
| Real National ID (NIN) verification | NIRA checks go through licensed partners | A NIRA-approved verification partner | Not free |
| Mobile money payments and deposits | Needs a merchant agreement | MTN MoMo Developer portal, Airtel Money API, or Flutterwave / Pesapal | Sandbox free, live use needs a registered business and fees |
| Push notifications for new requests | Needs a push service | Firebase Cloud Messaging | Free |
| Moderation of reports and ID review | Staff need an admin view | A Supabase table plus a small admin page | Free |

Limits and prices change. Check each provider's pricing page before you commit.

## Suggested order

1. Supabase project and tables from `DB`; turn on Row Level Security.
2. Swap passcode sign-in for Supabase Auth with a custom SMTP sender.
3. Move listings and photos to the database and Storage; photos keep the logo stamp.
4. Bookings, chat and unread counts through Realtime.
5. SMS check for phone numbers; ID review by staff or a partner.
6. Payments in a provider sandbox, then live.

## v14 additions

- Smaller trust badges on profile photos and a compact badge menu.
- Chat ticks: one tick = sent, two blue ticks = seen. Seen needs `peer-reads.sql` run once in the Supabase SQL Editor; without it chats still work and show one tick.
- Customer care and Policies pages (Me tab, and from Help). Change the contact details in the `CARE` line near `const FAQ` in `index.html`.
- v15: the badge menu now lists exactly what is missing for each badge, and tapping Ask shows the same list before a request is sent.
- v16: photos of any size are shrunk on the phone (about 150 KB each, with a small thumbnail); every listing needs at least 4 photos and can hold 8. Rate someone from a booking card or their profile after a completed booking. The Uganda map now uses the district map image (`uganda-map.jpg`, keep it next to `index.html`). Staff can decline a badge request with a reason that the member reads in the app: run `notices.sql` once in the Supabase SQL Editor.
