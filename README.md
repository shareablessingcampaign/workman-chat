# GearLink

A marketplace app for Uganda: lenders list camera equipment, creatives list services, and renters book them. One account can rent, lend and offer a service.

## Put it online with GitHub Pages (free)

1. Create a public GitHub repository, for example `gearlink`.
2. **Add file > Upload files**, drag in everything in this folder (`index.html`, `favicon.svg`, `manifest.webmanifest`, three `.png` icons, this README) and commit.
3. **Settings > Pages > Deploy from a branch**, choose `main` and `/ (root)`, Save.
4. After about a minute the app is at `https://YOUR-USERNAME.github.io/gearlink/`. On a phone open it in Chrome and choose **Add to Home screen**.

## What works today (no server needed)

Email and passcode sign-in; full registration (phone with country code, National ID number and photo, next of kin); listings you can edit, pause and delete; separate Equipment and Service slots; owner-only photo upload with a GearLink logo stamped bottom-right; full-size photo viewer; booking requests, accept and decline; handover by scanning the renter's QR code or typing the 6-digit code; listings show "Not available at the moment" while booked or out; return and reviews; peer vouching; chat with quick replies and blocking of phone numbers and outside-payment talk; FAQ; Uganda map; "forgot passcode" by National ID plus next-of-kin phone.

## The one big limit

All data is saved in the browser of the phone it was typed on. Two phones do not see each other's listings. To make GearLink work between real people you need a backend. The app was written around a single data object (`DB`: users, listings, bookings, threads, vouches, reviews, reports) that maps one-to-one to database tables.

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
