# ClosetX — Agent Guide

Read this first, then `README.md` for the task at hand. This file is a map and a set of guardrails, not a replacement for the README or the code. System graph: `architecture/system-graph.svg` (outdated, see the doc map).

## What this is

Flutter fashion marketplace (capstone) for local designers and shoppers. Shoppers browse published T-shirt designs, view them in 3D or with the camera, keep a Fitting List, and message designers. Designers apply, get approved, create a brand, upload front/back artwork, submit designs for admin review, and publish once approved. The admin dashboard reviews applications, designs, accounts, feedback, and analytics.

Stack: Flutter 3.47.9 / Dart `^3.8.0`; Supabase (Auth, Postgres + RLS, Storage, Realtime, Edge Functions); Vercel (shopper web at repo root; admin dashboard in a separate project rooted at `admin-dashboard`); GitHub Releases for APKs; Unity AR scaffold is separate and not wired in.

## Repo map — read in this order

| Path | What it is | Read when |
|---|---|---|
| `README.md` | Authoritative setup, deploy, migration, accounts, try-on docs | Always first for anything operational |
| `pubspec.yaml` | Dependencies; app version `1.2.1+21` | Always |
| `lib/main.dart`, `lib/app.dart` | Bootstrap, login → role setup → shell/nav | Navigation, startup, auth gates |
| `lib/data/closetx_repository.dart` | All Supabase queries/writes; the data API | Any data/model change |
| `lib/state/closet_store.dart`, `session_store.dart` | Catalog, Fitting List/cart, session/profile state | UI state changes |
| `lib/models/garment.dart`, `account.dart` | Domain models (`Garment`, `NewDesign`, `UserProfile`, fit profile) | Schema/model changes |
| `lib/screens/*` | Discover, Closet, Designer studio, Search, Saved, Profile, Try-on, Messaging, Account | Feature work |
| `lib/widgets/tryon_view_web.dart`, `tryon_view_stub.dart` | Embed/bridge the try-on page (web iframe / Android WebView) | Try-on integration |
| `web/tryon/index.html`, `shirt.glb`, `crop_top_women.glb`, `polo.glb`, `button_down_polo.glb`, `hoodie.glb`, `dress.glb`, `dress_sleeveless.glb`, `gown_slim.glb`, `gown_flared.glb` | three.js + MediaPipe runtime; try-on visuals and behavior | Try-on changes (not the Flutter app) |
| `supabase/migrations/*.sql` | Schema, timestamp order. Base is `20261006000000`; later files are additive | Schema changes. Read the newest first for current shape, base for origin |
| `supabase/functions/*/index.ts` | 5 Edge Functions: login (`login-with-lockout`, which no longer locks anyone), password reset, designer application review, admin removal functions (sign-up uses Supabase Auth directly) | Auth/admin/server logic |
| `admin-dashboard/` | Separate static dashboard (`VERSION` 1.2.10), own Supabase client, admin moderation/charts | Dashboard changes |
| `scripts/install-latest-app.ps1` / `.cmd` | Release installer that rebuilds and installs the signed APK | Android updates |
| `scripts/serve-web.mjs` | Serves a finished `build/web` at http://localhost:8080 | Checking a release web build |
| `.github/workflows/*` | `web-deploy.yml` (main → Vercel) and `android-release.yml` (`v*` tag → signed APK + GitHub Release) | CI/deploy changes |
| `unity-mvp/` | Standalone AR scaffold (AR Foundation/ARCore), **not wired** | Only if asked about that MVP |
| `legacy/`, `supabase/legacy-migrations/` | Archived reference; not active behavior | Do not use for active work |

Ignore for exploration: `node_modules/`, `.dart_tool/`, `build/`, `android/.gradle`, `ios/Flutter/ephemeral`, `.vercel/`, `.flutter-plugins-dependencies`, `supabase/.temp`.

## Architecture in one pass

- No custom backend server. The Flutter app talks directly to Supabase (REST/Realtime) with the anon/publishable key; RLS enforces access.
- Shopper web: Flutter Web build deployed to Vercel from the repo root. Admin dashboard: separate static Vercel project with root `admin-dashboard`.
- Try-on: the app embeds `web/tryon/index.html` — iframe on web, local WebView on Android — and passes design params via `postMessage`. It loads three.js, MediaPipe, and the pose model from CDNs, so it needs internet; camera needs HTTPS/`localhost`. iOS shows a notice instead.
- Admin identity: JWT app metadata `closetx_admin: true`; `is_closetx_admin()` is used by RLS and Edge Functions. Never put a `service_role` key in the app or dashboard.
- Designer applications are not a separate table: `profiles.designer_status` (`pending`/`approved`/`rejected`) plus review metadata. Design review is `designs.review_status` + `is_published`, protected by triggers so only admins can review/publish.
- No checkout/payment. The cart/Fitting List is save-for-inquiry.

## Data shape (minimum viable map)

- `profiles`: id → `auth.users`, email, full_name, role, designer_status, rejection/review timestamps, fit_profile, lockout counters (no longer used).
- `brands`: one per approved designer; `owner_id` → `profiles`.
- `designs`: brand_id, designer_id, title, description, price, category, shirt_color, front/back images + paths, thumbnail, review_status, is_published, rejection/review, print-fit scale/offset, size chart, made-to-order.
- `design_reviews`, `saved_designs`, `feedback`, `designer_application_notifications` (every signed-in user's feed despite the name: `designer_id` = recipient; types `application_decision`, `design_saved`, `design_review_decision`, `new_release`, `app_update`, `inactivity_nudge`; `dedupe_key` unique per recipient).
- `brand_follows`: user_id, brand_id, `notify_releases` (brand-page bell; release trigger on `designs`).
- `conversations`, `messages`, `design_questions`, `guest_inquiries`.
- Security: `login_ip_attempts`, `password_reset_tokens`, `password_reset_requests`, `admin_notifications`, `admin_audit_log`.
- Storage: bucket `design-images` (artwork + brand logos), path `{user_id}/{brand_id}/…`; public read, owner-only write; 10 MB; PNG/JPEG/WebP. Bucket `avatars` (profile photos), path `{user_id}/avatar-…`; public read, owner-only write; 2 MB. Old photos may still sit in `design-images/{user_id}/profile/` until `scripts/move-avatars.mjs` is run.
- Exact columns live in the migrations. Don't paraphrase the schema in code; read the migration for the real columns.

## Core flows

1. **Designer application → approval:** sign up as designer (`designer_status = pending`) → admin accepts in dashboard → `approved` → can create a brand and upload designs. Rejection stores a reason.
2. **Design lifecycle:** upload front/back artwork (10 MB, PNG/JPEG/WebP) + price/category/color → submit (pending, unpublished) → admin reviews → approved → published. Designer edits reset review to pending/unpublished via trigger. Admin can hide/delete.
3. **Shopper:** browse as guest or signed in → open design → 3D/camera try-on → save to Fitting List (account required) or message/inquire. Saves are private; save counts are visible to designer/admin. Signed-in users get the Discover bell (`NotificationsButton` / `NotificationHistory` in `discover_screen.dart`): shoppers see System (app update, inactivity nudge via `lib/services/system_notifications.dart`) and New releases (brands whose bell they turned on).
4. **Admin:** dashboard login (admin app metadata) → applications, design approvals, feedback, charts. Wrong passwords never lock an account or a connection; the app's login screen pauses its button for 15 s, then 30 s, after every third one. Removal functions clean Storage objects and delete Auth users (service role server-side only).
5. **Try-on:** design row → front/back image URLs, shirt color, model (`polo.glb`, `button_down_polo.glb`, `hoodie.glb`, `crop_top_women.glb` for every crop top, `dress.glb` or `dress_sleeveless.glb` for dresses, `gown_slim.glb` or `gown_flared.glb` for gowns: crop tops, dresses and gowns are women only; gowns are saved as `dress_sleeveless` with the category `Slim Gowns` or `Flared Gowns`, so always pick the model from both; anything else `shirt.glb`), pattern mode, size, print-fit scale/offset → `postMessage` to the try-on page → 3D or camera overlay. Artwork prints on the chest and back only, cut off at each model's `zone` in `GARMENTS` before the collar, sleeves and hem (all-over patterns cover the whole garment; on a dress they repeat as fabric, 4 to 40 cm, tinted by the shirt color, with the same image saved as front and back); transparent areas show the shirt color, which is auto-matched from artwork.

## Commands

```powershell
# First time
flutter pub get
copy supabase.env.json.example supabase.env.json   # fill URL + anon/publishable key (gitignored)

# Run
flutter run -d chrome --dart-define-from-file=supabase.env.json
flutter run -d <device-id> --dart-define-from-file=supabase.env.json

# Checks
flutter analyze
flutter test
flutter test test/tryon_view_test.dart   # single file

# Web build
flutter build web --release --dart-define-from-file=supabase.env.json

# Android release helper
.\scripts\install-latest-app.cmd

# Admin dashboard locally: serve the repo root over HTTP (not file://)
node admin-dashboard/prepare-tryon.mjs
# then open /admin-dashboard/
```

Deploy:
- **Web:** push to `main` → `web-deploy.yml` builds release web and deploys to Vercel (main-only, cancel-in-progress).
- **Android:** push annotated tag `vX.Y.Z` → `android-release.yml` builds a signed APK and publishes a GitHub Release.
- **Admin dashboard:** separate Vercel project, root `admin-dashboard`; build runs `node prepare-tryon.mjs`; set `SUPABASE_URL` and `SUPABASE_ANON_KEY` (never service_role); bump `admin-dashboard/VERSION` and tag `admin-dashboard-vX.Y.Z`.
- **Migrations:** fresh project = all `supabase/migrations/*.sql` in timestamp order. Existing project = do not rerun the base schema; apply only missing additive migrations and verify in Supabase history. Date a new migration after the newest file (`20270103000000_atomic_ip_limits.sql`), not by today's date. `20261020100000_design_print_fit_adjustments.sql` is required before deploying this app version (columns are queried/written unconditionally). `20261231000000_polo_styles_and_chest_logos.sql` is required before releasing the polos and hoodie (submits fail without it). `20270101000000_sleeveless_dress.sql` is required before releasing the sleeveless dress (its submits fail without it). `20270103000000_atomic_ip_limits.sql` is required before deploying `password-security` (reset emails are not sent without it). The README's six-item list predates later migrations (account security, bulk shirt colors, sizing/communication).

## Hard rules / gotchas

- Page and section loads use skeletons from `lib/widgets/skeletons.dart`, sized like the real content, never a centred spinner. Toggles and status changes update the UI first and revert with a toast if the server call fails.
- Update `HANDOFF.md` only when files, code or the database change (including applied, deployed or released). Do not update it for questions that are only answered in chat.
- Every new Supabase call uses `lib/utils/network.dart`: wrap reads and read-only RPCs in `retryTransient` (never writes), show errors with `friendlyNetworkError` / `ErrorState` (never `$error`), and keep form input when a write fails.
- Never commit `supabase.env.json`, `android/key.properties`, or `android/closetx-upload-key.jks` (all gitignored). No `service_role` key in app, dashboard, or source.
- The app exits at startup if `SUPABASE_URL` or `SUPABASE_ANON_KEY` is missing.
- Do not rerun the base schema on a project that already has tables.
- `legacy/` and `supabase/legacy-migrations/` are archived.
- Unity is standalone; production try-on is the bundled three.js/MediaPipe page.
- iOS try-on is a notice, not the full experience.
- Try-on needs internet (CDNs) and a secure context for camera; Android uses a local loopback server for the WebView.
- No sample/fallback products; missing config or a failed catalog load surfaces an error, not placeholder goods.
- Google sign-in redirect `closetx://login-callback/` must match `lib/state/session_store.dart`; web Google returns to the production Vercel URL.
- Debug-signed APKs cannot update release-signed APKs; uninstall once if switching.
- The admin dashboard must be served over HTTP from the repo root so it can load `supabase.env.json`; Vercel handles root/build differently.
- Review fields are trigger-protected: clients cannot change `review_status`, `is_published`, designer status, etc. A rejected write is intentional.
- Tests are focused unit/widget tests, not a full E2E suite. Release CI runs `flutter analyze` plus a subset; `flutter test` runs all files.

## Where to change what

| Change | Touch |
|---|---|
| New catalog field | Migration + `NewDesign`/`Garment` + repository select/mapping + screens |
| New screen/feature | `lib/screens` + `lib/app.dart` nav + state if needed |
| New table/RPC | Migration + repository or Edge Function; update dashboard if it reads it |
| Login/password reset | `login-with-lockout`, `password-security`; cooldown and shake in `LoginScreen` (`account_screens.dart`). The lockout columns and functions in the security migrations are no longer used |
| Designer application review | Dashboard JS + `review-designer-application` (email) + `profiles` status |
| Design approval / print fit | Dashboard + `admin-remove-design`; print-fit migration for new columns |
| Try-on visuals/behavior | `web/tryon/index.html`, `web/tryon/*.glb`, `tryon_view_web.dart`/`tryon_view_stub.dart`, model params |
| Theming | `lib/theme.dart` |

## Testing notes

- `flutter analyze` is the fastest sanity check.
- `flutter test` covers store/cart, models, try-on routing, upload models, and widgets (some files use `testWidgets`/`group`). Release CI runs a focused subset: `designer_notification_test`, `closet_store_test`, and a sign-in widget test.
- Tests do not require a live Supabase project unless they explicitly initialize it; the sign-in widget test passes dummy dart-define values.

## Doc map

- `README.md` — authoritative human setup/deploy/migrations/accounts/try-on.
- This file — orientation + guardrails.
- `architecture/` — system and architecture diagrams. Outdated: drawn for `v1.0.10`, so trust the code and migrations over them.
- Code comments in `closetx_repository.dart`, `closet_store.dart`, and the migrations are authoritative for exact behavior.
