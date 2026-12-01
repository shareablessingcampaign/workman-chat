# GearLink

Rent camera gear and hire videographers across Uganda. This folder is a working prototype of the app, ready to put on GitHub Pages.

## Put it online with GitHub Pages (free)

1. Create a new repository on GitHub, for example `gearlink`. Make it public.
2. Choose **Add file > Upload files**, drag in everything from this folder (`index.html`, `favicon.svg`, `manifest.webmanifest`, the three `.png` icons and this README) and commit.
3. Go to **Settings > Pages**. Under **Build and deployment** choose **Deploy from a branch**, pick `main` and `/ (root)`, then Save.
4. After about a minute your app is live at `https://YOUR-USERNAME.github.io/gearlink/`.
5. On a phone, open the link in Chrome and choose **Add to Home screen**. It opens like an app, with the GearLink icon.

## What this prototype does and does not do

It does: sign-in wall, renting and lending in one account, gear photos, crew directory, production bundles, escrow screens, QR handover, owner requests and earnings.

It does not yet: send real emails or SMS, move real money, or share data between phones. Everything is saved in the browser on the device you use. Sign-in is an email and a passcode checked on that device only, so it cannot be reset by email and does not stop someone using a different device. Payments, ID checks, trackers and couriers are simulated.

## Free backend plan: Supabase

Supabase gives you a Postgres database, sign-in, file storage and server functions from one free account, and it works with a static site like this one.

| App feature | Supabase part |
|---|---|
| Email sign-in with a one-time code or passcode | Auth |
| Users, gear, crew, bookings, requests, chats, disputes | Postgres tables with Row Level Security, so people only see what they should |
| Gear and profile photos | Storage buckets |
| Escrow ledger, payouts, late penalties, deposit release | Postgres tables plus Edge Functions, written as an append-only ledger |
| Payment confirmations from MoMo or Airtel | Edge Function webhook that marks a booking paid |
| Live chat and request notifications | Realtime |

Free plan limits to plan around (checked on the Supabase pricing page, Nov 2026, and they can change):

- 500 MB database, 1 GB file storage, 50,000 monthly active users, 500,000 Edge Function calls a month, 5 GB bandwidth.
- Free projects pause after one week of low activity. You can unpause them, but real customers need the paid plan.
- The built-in email sender is for testing only. It sends 2 emails an hour and only to members of your own team. Connect a custom SMTP sender (for example Brevo or Resend, which have their own free tiers) before real users sign in.

Sources: https://supabase.com/pricing.md, https://supabase.com/kb/faqs/platform/free-project-pausing, https://supabase.com/docs/guides/auth/auth-smtp

## Things that are not free or not simple

- Real mobile money needs an agreement with MTN MoMo, Airtel Money, or a payment provider that supports them. Expect business registration, KYC and per-transaction fees. Ask the provider whether holding customers' money in escrow needs a licence or has to be done by them.
- Never store mobile money PINs or card numbers. Use the provider's own payment screen.
- Face matching and National ID checks need a verification provider. Prices vary, so compare a few.

## Suggested build order

1. Supabase project, tables and Row Level Security for users, gear and bookings.
2. Replace the on-device passcode sign-in with Supabase Auth and a custom SMTP sender.
3. Move gear listings and photos from the browser to the database and Storage.
4. Bookings, requests and chat on the server, with Realtime.
5. Payments and the escrow ledger, starting in a provider's sandbox.
6. ID verification, then insurance and disputes.
