# Handoff

Open work, plus the latest finished work that is not yet committed or verified.

## Repo synced to deployed Edge Functions (2026-12-11, not committed)

- `supabase functions download` showed two deployed functions differed from the repo (edited outside git before). Copied the deployed versions in: `review-designer-application` (decision email via **EmailJS**, `EMAILJS_TEMPLATE_ID`; Resend is gone; profile update uses the admin's own client and RLS) and `admin-remove-design` (deletes the row first, then images; image cleanup failure is a warning). README now documents EmailJS. EmailJS is the only email provider. The other six deployed functions matched the repo.

## Security fixes H1–M2 from the 2026-12-11 audit (released as v1.1.6)

- `login-with-lockout` and `password-security` deployed 2026-12-11 with `--no-verify-jwt` (as before). Code pushed to `main`, APK tag `v1.1.6`. Left: owner turns on Confirm email and tests a sign-up, then delete `create-designer-account` / `create-shopper-account`.

- **Status 2026-12-11:** owner ran `20261217000000` and `20261218000000` in the SQL editor (not in Supabase migration history, like the earlier ones) Custom SMTP is set to the owner's own Gmail (`app.closetx@gmail.com` could not make an app password yet; switch later in SMTP Settings, no code change). A test invite arrived, so SMTP works. Confirm signup template pasted. Access token hook enabled; Google and designer password log-ins still work with it. Still to do: deploy `login-with-lockout` + `password-security`, push, APK, Confirm email on, then delete `create-*-account`.

- **H1 sign-up (owner chose Gmail SMTP):** the app signs up with Supabase Auth directly (`SessionStore._signUp`, metadata `role` + `full_name`, `emailRedirectTo` web URL or `closetx://login-callback/`). With "Confirm email" on, Supabase emails the confirmation link through custom SMTP (Gmail app password); EmailJS has no free template left. Same reply for existing emails; Supabase's own per-IP and email rate limits apply. The `create-shopper-account` / `create-designer-account` functions are deleted from the repo and **must be deleted from Supabase** (`supabase functions delete …`), or outsiders can still create confirmed accounts through them. If "Confirm email" is off, sign-up signs in at once as before. `login-with-lockout` returns 403 `emailNotConfirmed` instead of counting a failure. "Forgot password" now also confirms the email, so an owner can recover an account someone else registered.
- **H2 lockout:** `public.closetx_access_token_hook` (migration `20261217000000_auth_hardening.sql`) refuses tokens for admin-locked accounts and password sign-ins during a timed lock, including direct Supabase Auth calls. Inactive until enabled in Authentication → Hooks. **Timer only (owner's decision):** `20261218000000_timer_only_lockout.sql` removes the automatic admin lock from `record_login_failure`; every 3 failures give 30 s, 1 min, then 5 min (repeating). Accounts already admin-locked are unlocked by that migration. Still open: failed guesses made directly against Supabase Auth are not counted (only Supabase's own rate limits apply), and the IP is read from the first `X-Forwarded-For` value, which callers can set.
- **M1 reset:** the reset link is claimed atomically before the password changes (released if the change fails), and `revoke_user_sessions` (service role only) ends all sessions. The old `admin.signOut(userId)` call could not work: it takes a session JWT.
- **M2 role choice:** `app.dart` no longer `pushReplacement`s to `ClosetShell` for guests; a `_browsing` flag keeps one root builder, so Google sign-in from guest mode reaches `GoogleRoleSetupScreen` on Android.
- Also fixed: `functions.invoke` throws on error replies, so the old status checks never ran and server messages were lost. `SessionStore._invokeAccountFunction` now passes them on for forgot and reset.
- `flutter analyze` clean, 56 tests pass. Edge Functions not type-checked (no Deno here) and nothing tested against the live project.

## Google sign-in restored (2026-12-11, released as v1.1.5)

- "Continue with Google" button is back on `LoginScreen` (`lib/screens/account_screens.dart`), under Log in, hidden on forgot/reset password. It calls the existing `SessionStore.signInWithGoogle()`; first-time Google users still get `GoogleRoleSetupScreen`.
- A pushed sign-in screen (save prompts) closes itself when the Google session arrives. The root screen is swapped by `app.dart`.
- It was removed in `8cdea50` (no reason given). `test/widget_test.dart` now expects the button; taps there use `ensureVisible` because the button pushes the guest link below the test viewport.
- `flutter analyze` clean, all 56 tests pass. Owner confirmed Google sign-in works on the live web (closetxapp.vercel.app). **Android APK v1.1.5 not yet tried on a device.** (v1.1.4 tag has no release: CI failed because the renamed sign-in test was still named in android-release.yml.) Google provider + OAuth web client were set up by the owner on 2026-12-11.
- **Web address:** `https://closetxapp.vercel.app`. Code, CI, README, Supabase Site/Redirect URLs, the Google client origin and the `PASSWORD_RESET_URL` secret all use it. The old `web-hazel-theta-87.vercel.app` domain was removed from Vercel on 2026-12-11.
- **Testing Google locally:** web Google returns to `CLOSETX_WEB_URL` (production by default), and PKCE fails across origins ("Code verifier could not be found"). Run with `--dart-define=CLOSETX_WEB_URL=http://localhost:5174` and add `http://localhost:5174` to Supabase Redirect URLs.

## Tooling (2026-12-10)

- Added Anthropic's official `pdf` and `doc-coauthoring` skills (from `github.com/anthropics/skills`) to `.claude/skills/`. They are not committed yet, like the rest of `.claude/skills/`.
- Added a custom `capstone-docs` skill (`.claude/skills/capstone-docs/SKILL.md`) for auditing the old capstone PDF against the code. Its reports and chapters go in `docs/updated/`.
- Audited the capstone manuscript (Team Moody - CAP102 4-2 (8).pdf, 118 pages) against the code. Result: `docs/updated/gap-report.md`. Chapter rewrites have not started.

## Session summary (2026-12-10)

One long session built brand follows, guest and shopper chat with designers, and a round of navigation and profile polish. **Merged to `main` and pushed; web deployed; APK released as `v1.1.3` (GitHub Release).** `flutter analyze` is clean and all 56 tests pass. The owner reports all eight new migrations applied on the live project; we did not check that ourselves. None of it has been tried on a device. The owner was testing manually: phone (TECNO LJ6) as shopper/guest, Chrome as designer.

### Brands

- **Follows:** `brand_follows` table, public follower count, Follow/Following that updates at once and reverts on failure.
- **Brand page:** `BrandProfileScreen` (`lib/screens/brand_profile_screen.dart`; `brand_screen.dart` is gone). It shows the logo, follower count, bio, Follow, Message and the brand's designs. Brand names on cards and product detail open it.
- **Designer block** on the brand page, under the bio: round photo (or initial) with the designer's name and "Designer" below it. Name and photo come from `get_brand_designer_name` / `get_brand_designer_photo`, because `profiles` is private. Both make approved designers' name and photo public. The page still loads if either call fails.

### Chat (shoppers, guests, designers)

- **Guest identity:** `guest` + 6 digits plus a secret token, saved on the device (`SessionStore`). The name can be changed until sign-in (pencil on the Profile card, or "Change name" in inbox/chat).
  - Guests have no table access; they use the `guest_*` functions only, and poll every 3 s (the badge every 15 s).
  - Guest threads stay on the device and do not move to an account on sign-in.
- **1-to-1 threads:** started from a design (design banner in chat) or from a brand. Real chat replaced the old guest inquiry form.
- **Inbox:** rows show the name (brand for shoppers, "Name · Guest" for designers), a one-line preview, a time or short date, and unread styling. A thread is marked read on opening. Long-press or ⋮ offers mark read/unread and delete.
- **Delete is per side:** it hides the thread and its older messages from the caller only, and a newer message brings it back. Threads with no message never show in an inbox.
- **Purge when both delete** (migration 8, a trigger on `conversations`): messages at or before both sides' delete times are removed from the database. If no newer message is left, the thread row goes too, and the next "Message" opens a new thread. This was checked on local Postgres only.
- **Chat screen:** oldest at the top, newest just above the input. This fixed a bug: Realtime `stream().order()` defaults to descending. The chat screen also sorts by time.
- **Read receipts:** `messages.read_at` is stamped when the recipient opens (marks read) or replies. Outgoing bubbles show a clock while sending, one check when sent, and two (light accent `#F0A48C`) when read.
- **Designer's Messages** has two tabs: Messages and Product Q&A. The Guest inquiries tab was removed (old rows stay in the database). Product Q&A is the public Q&A on product pages and is separate from chat; it stays.

### Navigation and profile

- **Bottom bar (5 tabs):**
  - Shopper/guest: Discover, Browse, Saved, Messages, Profile.
  - Designer: Discover, Community, My Designs, Messages, Profile.
  - Messages has an unread-count badge (`InboxNavIcon`).
- **Swipe between tabs:** a `PageView` in `ClosetShell` (`lib/app.dart`), synced both ways with the bar. Visited tabs are kept alive. Profile's **Saved pieces**, **Open studio** and **My Designs** switch tabs (`ShowTabNotification`) instead of pushing a screen over the bar.
- **Inbox buttons:** the duplicate Inbox buttons in the Discover header and in Profile are removed.
- **Profile header card** (`_AccountCard` in `lib/screens/closet_screens.dart`): one layout for everyone.
  - Monogram, name, role pill (Guest / Shopper / Designer) and detail.
  - Full-width "Sign in or create account" (guest) or "Sign out" button.
  - Shoppers cannot rename: there is no repository method, though `profiles.full_name` has an update grant.
- **Designer profile photo:** approved designers tap their avatar (camera badge), then choose gallery or camera. The image goes to `design-images/{uid}/profile/avatar-<time>.<ext>` and the old file is removed. Storage only accepts uploads from approved designers, so others keep the monogram.
- **Designer notifications sheet** (`DesignerNotificationHistory`, `lib/screens/discover_screen.dart`): it shows the latest 5, with "Show N older notifications" / "Show less". **Mark all as read** (double check) updates at once and reverts on failure.

### Migrations (apply in order; owner reports all applied)

1. `20261209000000_brand_follows_guest_chat.sql`: follows, guest threads, `guest_*` functions.
2. `20261210000000_brand_designer_name.sql`: public designer name.
3. `20261211000000_chat_unread_and_delete.sql`: per-side unread flags.
4. `20261212000000_chat_per_side_delete_and_previews.sql`: per-side hide and `last_message_at`. Without it, both inboxes are empty.
5. `20261213000000_designer_profile_photo.sql`: `profiles.avatar_url`/`avatar_path`. **Without it, every signed-in profile fails to load.**
6. `20261214000000_brand_designer_photo.sql`: public designer photo.
7. `20261215000000_message_read_receipts.sql`: `messages.read_at`.
8. `20261216000000_chat_purge_when_both_deleted.sql`: hard-deletes chats both sides deleted, plus a one-time cleanup of existing ones. Owner reports it applied (after fixing a stray character pasted into the SQL editor). Checked with `purge_check.sql` in the scratchpad `C:\Users\Ronn Errol Mendoza\AppData\Local\Temp\claude\s\226819819714\scratchpad` (run `bash db_check.sh "<repo>" purge_check.sql`).

All eight must be live before pushing to `main`, which auto-deploys web. Each was checked on a throwaway local Postgres 18 with stubbed Supabase schemas, not on the live project. The script is `db_check.sh` + `db_check.sql` in the session scratchpad (`C:\Users\Ronn Errol Mendoza\AppData\Local\Temp\claude\s\767864028948\scratchpad`; it may be cleared). Run it as `bash db_check.sh "<repo path>"`.

### Tests added or changed

- `test/brand_and_guest_ui_test.dart`: guest name, guest profile card, brand tag.
- `test/inbox_test.dart`: inbox options, badge count, chat order, receipt icons.
- `test/notifications_sheet_test.dart`: latest 5, toggle, mark all read.
- `test/widget_test.dart`: swiping and Saved pieces switching tabs.
- `test/closet_store_test.dart`: follow revert, guest identity, unread side, inbox visibility, profile photo and read time parsing.
- Tests cannot sign in, so shopper/designer-only UI has no widget tests: the designer avatar, Open studio, and the signed-in profile card.

### Known limits and risks

- Guest spam limits are per token and per thread only; a script can make new tokens.
- A sideways swipe that starts on a horizontal list (Discover chips, carousels) or the 3D preview scrolls that, not the tab.
- If a designer's profile finishes loading while they are on a later tab, the tab set changes and they may land on a different tab.
- The old `GuestInquiry` model and its parse test remain, unused by the app.

### Working notes for the next session

- **Web app for testing:** `flutter run -d chrome --web-port 5173 --dart-define-from-file=supabase.env.json`. Stopping the background task leaves the dart process holding port 5173. Find it with `Get-NetTCPConnection -LocalPort 5173`, check its command line is that `flutter run`, then `Stop-Process`. Sign in on web with email and password; Google sign-in returns to the production site.
- **Phone:** rebuild with `.\scripts\install-latest-app.cmd`. It may sign you out and give a new guest name.
- **Commit:** leave out `.claude/skills/` and `graphify-out/cache/`. Never commit `supabase.env.json` or the Android key files.
- **Graph:** the graphify graph is stale relative to this session's changes.

## Earlier work (pushed to `main`, unverified)

- Network resilience, upload screen fixes, skeleton screens and optimistic UI, and admin dashboard table and chart skeletons (checked on a test page only).
- Discover filters redesigned (gender underline tabs, slim category chips, tighter spacing) in `lib/screens/discover_screen.dart`; not checked visually.
- Not tried on a real device or a mobile Chrome viewport. No real network switch has been tried.

## Open Issues

- **3D preview scroll trap:** touches that start inside the preview do not scroll the page.
- **Missing upload fields on web:** never reproduced. The scroll trap is the likely cause, unconfirmed.
- **"Save for Later":** marks a design saved only on the device, so it is lost on reload (`lib/screens/closet_screens.dart`).
- **Saved tab:** no pull-to-refresh.
- **Skeletons:** none on the try-on page.
- **Optimistic UI:** review, brand, design, fit-profile and delete actions still wait for the server.
- **Chrome widget test hang:** `flutter test --platform chrome` stays at "loading"; cause unknown.

## Repo audit (unfinished)

Found by reading code only; none of it was run against the live database.

- A designer can insert a design with `is_published = true` through the API and skip admin review (insert grant and policy do not check it).
- Designer application review and admin account unlock call the database with the service role, but both rely on `is_closetx_admin()`, which looks like it rejects that role.
- The login lockout can be skipped by calling Supabase Auth's sign-in endpoint directly.
- Removing a designer who was ever unlocked may delete their images and then fail on the `admin_audit_log` foreign key.
- Signup auto-confirms any email address, so someone can register another person's email.
- Changing size chart, impact tag, pattern or garment template, or overwriting an artwork file, does not send an approved design back to review.
- Not yet checked: `web/tryon/index.html` in depth, README deploy steps, tests for gaps.

## Next Step

1. Finish the manual test, phone and Chrome:
   - Send both ways; check unread highlight, auto-read and the Messages badge.
   - Check one check turns to two when the other side opens the chat.
   - Check the newest message sits at the bottom.
   - Mark read/unread, and delete (the other side keeps it).
   - Rename as a guest; Follow; open the brand page and check the designer photo and name.
   - Upload a designer profile photo.
   - Swipe between tabs; check Saved pieces / Open studio switch tabs.
   - Check the notifications sheet: 5 shown, Show older, Mark all as read.
2. Verify on the TECNO LJ6 and in a Chrome mobile viewport (379×683):
   - Scroll to **Submit for review**.
   - Check the shirt is light before uploading artwork.
   - Check skeletons turn into content without layout jumps.
   - Check bookmark, publish/hide, resolve, answer and send react at once and undo when offline.
   - Switch Wi-Fi to mobile data while browsing and uploading.
3. If fields are still missing on web, capture the browser console output.
4. Check the dashboard's loading state when signed in; before deploying it, bump `admin-dashboard/VERSION`.
5. Commit, leaving out the **Repo audit** section or fixing those holes first (the repo appears to be public).
