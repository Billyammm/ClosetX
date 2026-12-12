# Handoff

Open work, plus the latest finished work that is not yet committed or verified.

## Start here next session (written 2026-12-11, end of the audit-fix session)

- **Last release:** v1.1.9 (2026-12-11): audit fixes L1, L2, L4, L5, L6, L8 and the L10 tests (commits `bc1d3fd`, `edd3422`, `5e949db`, `2809b3d`) plus the bump to `1.1.9+19`, tagged `v1.1.9`; CI built it and `ClosetX-v1.1.9.apk` is on GitHub Releases. The 1,000-row fix (`2de1abc`) came after it and is web/dashboard only until the next APK. Both new migrations (`20261228000000`, `20261229000000`) were applied by the owner. Previous: v1.1.8 (`faed44b`, same sign-in error for every wrong password).
- **Everything is committed and pushed.** Labels below that say "not committed" or "not deployed" are out of date: the owner applied every migration in this file and deployed every Edge Function. These stay uncommitted on purpose: `docs/`, `graphify-out/cache/`, `supabase/.temp/cli-latest`.
- **Last checks:** `flutter analyze` clean, 75 tests passed (2026-12-11).
- **Notifications and inbox work, shipped in v1.1.7** (commit `b388eed`; details in the sections below):
  - Notification sheet has sections: System + Saves & activity (designers), System + New releases (shoppers).
  - Shoppers get the bell, plus brand release alerts (bell on brand pages), "App update available" (APK only, once per version) and "New drops are waiting" (after 3+ days away).
  - Inbox rows show the brand logo to shoppers and guests, and the shopper's photo and name to designers.
  - Migrations `20261220000000_shopper_notifications_and_brand_alerts.sql` and `20261221000000_conversation_shopper_profiles.sql` were applied by the owner in the SQL editor (not in migration history).
  - Not yet tested live: a full release alert (bell on → designer publishes → shopper notified), the inactivity nudge (fake it by setting `flutter.closetx.last_active.<uid>` in web Local Storage to 3+ days ago), and the update notice on an Android phone with an older APK.
- **1,000-row limit fixed (2026-12-11, web + dashboard 1.2.5, not yet in an APK; `flutter analyze` clean, 75 tests pass):** Supabase returns at most 1000 rows per request and silently drops the rest.
  - Migration `20261230000000_published_design_stats.sql` (owner applied it in the SQL editor 2026-12-11, not in migration history) adds `get_published_design_stats(p_brand_id)`: save count and average rating per published design, computed in the database. The app no longer downloads every review to average ratings.
  - App: `loadPublishedDesigns` reads the catalog and the stats RPC 1000 rows at a time (`_allPages`). Older APKs keep using `get_published_design_save_counts` and the review table (still capped at 1000).
  - Admin dashboard: `fetchAllPages` now pages designs, designer profiles, brands, feedback, design reviews and save counts (`loadAllDesignColorSources` reuses it). `admin-dashboard/VERSION` bumped to 1.2.5; separate Vercel project, check it redeployed.
  - Not paged (small per user): a designer's own designs, one design's reviews, chat messages.
- **Deploy note:** deploy `login-with-lockout` and `password-security` with `--no-verify-jwt` (they run before sign-in).
- **Known limit:** after 3 wrong tries a real account gets "Try again in 30 seconds"; an unknown email never does. Built into per-account cooldowns.
- **Decisions still open:** A3 (direct Supabase Auth guesses not counted, spoofable IP; needs an `sb_secret_` key plus IP forwarding); guest chat spam limit (needs A3); dropping the old `design_images_insert_own_profile_photo` policy once old APKs are gone; guest token on shared devices; optional DB cleanup of `is_admin_locked`, `admin_notifications`, `admin_audit_log`, `admin_unlock_account()`.
- **Waiting on the owner:**
  1. Test a profile photo change and a brand logo change (S6 triggers). If either fails with "must be uploaded to ClosetX", drop triggers `profiles_protect_avatar_url` and `brands_protect_logo_url` and tell Claude. Also check the admin dashboard (separate Vercel project) redeployed.
  2. Test sign-up with the new APK. After that, delete the old `create-designer-account` and `create-shopper-account` Edge Functions (with approval). Shoppers and designers on old APKs can't sign up once they're gone.
  3. Check that the EmailJS designer-decision template's To Email is `{{to_email}}`. The reset template had `{{email}}`, which is why no reset emails arrived. If the decision template has the same mistake, designers never got their decision emails.
  4. Optional: publish the Google consent screen. The privacy page is live.
- **Email setup:**
  - Supabase Auth email (sign-up confirmation) goes through custom SMTP on the owner's Gmail. "Confirm email" is on, and the access token hook is enabled.
  - Reset and decision emails go through EmailJS.
- **Audit items from the first 2026-12-11 audit** (listed here because they were never written down):
  - Done: M4 (photo links, fixed by S6). M5 partly: wrong-password replies are now the same; the per-account cooldown can still be triggered by others (built in).
  - M3 + M6: guest chat and three tables (`guest_inquiries` and others) accept anonymous inserts with no overall limit. Needs per-IP limits (tied to A3).
  - L1 + L2 fixed in `20261228000000_anon_rpc_and_storage_tightening.sql` (2026-12-11; owner applied it in the SQL editor, not in migration history; **not committed**):
    - L1: `anon` loses EXECUTE on the signed-in-only RPCs (`get_design_save_counts`, `set_initial_google_role`, `admin_unlock_account`, `set_conversation_unread`, `hide_conversation`, `add_system_notification`, `get_conversation_shopper_profiles`). Checked: none has a guest caller. `is_closetx_admin`/`is_closetx_designer` keep `anon` because RLS policies call them.
    - L2: `design-images` update/delete now require an approved designer (`is_closetx_designer()`). Deletes under `{uid}/profile/` stay open so shoppers can still clear old profile photos.
    - After applying, test: a designer edits a design's artwork (replace + old file delete), and a shopper changes a profile photo that still sits in `design-images/{uid}/profile/`.
  - L3 (still open): designers receive `guest_token_hash` through `conversations` and Realtime (not exploitable, but shouldn't be sent). A column-level revoke would break the inboxes: `.stream()` selects `*`. A real fix moves the hash to a side table with no client grants and rewrites the guest chat RPCs that read it, about 8 functions.
  - L4 + L6 fixed (2026-12-11, app only, **not committed or released**; `flutter analyze` clean, 65 tests pass):
    - L4: `_ConversationListState._deleted` now stores each thread's `lastMessageAt` at delete time and shows the thread again once a newer message changes it (same pattern as `_unread`).
    - L6: the shell keeps the selected tab by label when the tab set changes (shopper → designer once the profile loads). If the tab is gone (Saved, Browse) it goes to Discover. `ShowTabNotification` now takes a tab label instead of an index (`'Saved'`, `'My Designs'`, `'Browse'`), so senders no longer depend on tab order.
    - No automated test for the role switch: the widget tests can't load a designer profile without Supabase. To test live, sign in as a designer, tap Saved or Browse before the profile finishes loading, and check you land on Discover, not My Designs or Community.
  - L5 + L8 fixed (2026-12-11, **not committed or released**; `flutter analyze` clean, 65 tests pass):
    - L5: migration `20261229000000_one_brand_thread_per_shopper.sql` (owner applied it in the SQL editor 2026-12-11, not in migration history) merges any existing duplicate brand-only threads into the one with the newest message (moves their messages), then adds unique index `conversations_one_brand_thread` on `(shopper_id, designer_id) where design_id is null`. `createOrGetConversation` now treats a unique conflict (23505) as "already exists" and returns that thread. This also covers design threads. Safe to ship the app before the migration.
    - L8: `_poll` (guest inbox, chat, badge) makes no requests while the app is not in the foreground (Android in background, browser tab hidden), and resumes within one interval.
    - No automated test for either (needs a live database / lifecycle simulation). To test live: as a guest, open Messages, hide the tab, and watch the Network panel go quiet.
  - L7: Android package is still `com.example.closetx` (Play Store rejects it); release builds fall back to debug signing if `key.properties` is missing.
  - L9: a Google shopper can call `set_initial_google_role('designer')` any time (only creates a pending application).
  - L10 partly done (2026-12-11, **not committed**; `flutter analyze` clean, 75 tests pass):
    - New `test/services_test.dart`: size recommendation (ease per fit, skipped sizes, 0 % clamp, no chart or measurements), guest fit profile save/load and corrupt-data error, release tag parsing and version comparison. `AppUpdateService.versionFromTag`/`isNewer` are now `@visibleForTesting` (were private).
    - `brand_and_guest_ui_test.dart`: a failed brand load shows the error (no raw error text) and Retry loads the brand. The brand screen already had header and bell tests.
    - Still untested: database rules (RLS, triggers, storage policies) and the Google/pushed sign-in paths. Both need a live or local Supabase (`supabase start` + pgTAP), not unit tests.

## To do: ownership and admin-flow audits (2026-12-11, S1–S6, A1, A2, A4 done; A3 skipped by owner for now)

- **Low items done (migration applied 2026-12-11 by the owner; app and dashboard changes not pushed yet):**
  - Migration `20261227000000_review_names_and_self_reviews.sql`:
    - Reviewer names now come from the profile via a trigger, so the client's value is ignored. Before, the app sent the email prefix as a fallback, and anyone could read it on public reviews. A name equal to the email prefix shows as "ClosetX shopper". Existing reviews were renamed without touching `updated_at`.
    - Designers can't review their own designs (policy `design_reviews_create_own`).
    - `design_questions.asker_name` rejects "closetx", "admin(istrator)" and "moderator" (NOT VALID, so old rows stay).
  - App: the review composer tells designers "You can't rate your own design" (`closet_screens.dart` `_openReviewComposer`).
  - Dashboard: a non-admin who tries the admin login is signed out locally only (`auth.js`).
  - `flutter analyze` clean, 65 tests pass. Not tested against live Supabase.
- **Low items still open (need a decision or come later):**
  - Guest chat spam limit (needs the trusted IP from A3).
  - Drop `design_images_insert_own_profile_photo` once old APKs are gone.
  - Guest token on shared devices (product choice: rotate it on sign-in, or keep guest history per device).
  - ~~Sign-in reveals which emails have accounts via `attemptsLeft`~~ **Done 2026-12-11 (owner chose to drop the hint; not committed, not deployed):** `login-with-lockout` gives the same 401 "Invalid email or password" for every wrong sign-in, and the app no longer shows "N attempts left before a lock". `LoginFailure.attemptsLeft/nextLockSeconds` were removed. Deploy: `supabase functions deploy login-with-lockout --no-verify-jwt`. The timed lock itself (423 "Try again in N seconds") still only happens for real accounts. That's inherent to per-account cooldowns, so a determined guesser can still tell after 3 tries.

- **A4 done (not deployed):** `admin-remove-designer` now unpublishes the designer's designs before emptying Storage. If `deleteUser` then fails, shoppers see no broken designs, and the admin retries. The order (Storage, then account) is kept on purpose: on some Supabase projects, deleting a user who still owns Storage files fails. If the hide step fails, nothing is removed. The brand page's logo can still break if the account delete fails after Storage is emptied (minor; fixed by the retry). The `admin_audit_log` foreign keys were left alone: nothing writes audit rows any more since A2. Not type-checked (no Deno). Deploy: `supabase functions deploy admin-remove-designer`.
- **S6 done, applied 2026-12-11 by the owner (photo/logo change test pending):** migration `20261226000000_own_storage_photo_urls.sql` adds triggers so a user's `profiles.avatar_url` and `brands.logo_url` must point at `<project>/storage/v1/object/public/{bucket}/{owner_id}/` (photos: `avatars` or `design-images`; logos: `design-images`). The project address comes from the JWT `iss` claim, so nothing is hardcoded. Admins and the service role are not checked, and null or '' is allowed. Existing values are untouched; the migration header has queries to find any outside Storage. **Test right after applying:** change a profile photo and a brand logo in the app. If either fails with "must be uploaded to ClosetX", the `iss` doesn't match the app's Supabase URL (e.g. a custom domain). Drop the two triggers and tell Claude.
- **S5 done, applied 2026-12-11 by the owner:** migration `20261225000000_design_review_covers_all_fields.sql` replaces `protect_closetx_design_review()`, so changes to `gender_target`, `garment_template`, `pattern_mode`, `fit_cut`, `impact_tag`, `is_made_to_order` or `size_chart` also send a design back to pending and unpublish it. The rest is identical to `20261007120000`. The app never edits these after creation (it only toggles `is_published`), so nothing changes in normal use. Print-fit columns have no update grant, so they're already safe. Apply it in the SQL editor.
- **S4 done, applied 2026-12-11 by the owner:** migration `20261224000000_conversation_shopper_privacy.sql` replaces `get_conversation_shopper_profiles()` (same signature). A name equal to the email prefix comes back null (the app shows "Shopper"), and threads with no messages (`last_message_at is null`) are skipped. No app change. Apply it in the SQL editor.

- **A1 + A2 done (owner chose "remove", not committed, not deployed):** permanent-lockout leftovers removed.
  - Dashboard: account alerts in the bell, the 12 s polling and the Unlock button are gone. The bell now counts only pending applications and designs.
  - `login-with-lockout` and `password-security`: the `adminLocked` branches and `is_admin_locked` reads are gone.
  - Also gone: `auth.js` locked message, `LoginFailure.adminLocked` and the Flutter "contact an administrator" text.
  - The `supabase/functions/admin-account-security/` source is deleted.
  - Timed cooldown unchanged. `flutter analyze` clean, **65 tests pass**, JS syntax-checked; functions not type-checked (no Deno).
  - **Owner steps:** steps 1–3 done 2026-12-11 (deployed `login-with-lockout` and `password-security`, deleted `admin-account-security`). Still to do: push to redeploy the dashboard. Until then the live dashboard still polls the deleted function; it fails quietly and only logs to the console.
  - **Left in the database on purpose** (separate cleanup later, with approval): `profiles.is_admin_locked`, `admin_notifications`, `admin_audit_log`, `admin_unlock_account()`, the admin-lock branch in `check_login_lockout` and the access token hook. Nothing sets `is_admin_locked` any more. If someone set it by hand, sign-in would show a vague 423 and the token hook would still refuse.

- **S1 done, applied 2026-12-11 by the owner in the SQL editor:** migration `20261223000000_designs_insert_review_guard.sql` revokes `insert (is_published)` and unpublishes rows where `is_published and review_status <> 'approved'` (trigger paused around it, like `20261019190000`). Run the check query below first, to see if anything was exploited. The app never sends `is_published` on insert, so nothing changes for designers.
- **S2 done, deployed 2026-12-11 by the owner:** `admin-remove-design` now selects `designer_id` and only removes paths starting with `{designer_id}/` (and without `..`). Deploy: `supabase functions deploy admin-remove-design`. The filter logic was checked with a Node assert; Deno is not installed here, so the function was not type-checked.

Read-only audits of RLS, RPCs, Storage, Edge Functions, the admin dashboard and `lib/`. Not tested against live Supabase. IDs are prefixed (S = data ownership, A = admin flow) so they don't clash with the earlier audit's M/L numbers. In order:

1. **S1 Critical: designers can publish without review.** Caused by an approved designer; seen by every shopper and guest. `is_published` is in the designs INSERT grant (`20261006000000_closetx_schema.sql:203-207`) and the review trigger only runs on UPDATE, so `POST /rest/v1/designs` with `"is_published": true` goes live while `pending`. Fix in a new migration: `revoke insert (is_published) on public.designs from authenticated;` then unpublish rows where `is_published and review_status <> 'approved'` (disable `designs_protect_closetx_review` around that update). First check: `select id, title from designs where is_published and review_status <> 'approved';`
2. **S2 High: removing a design can delete another designer's files.** Caused by a designer, triggered by the admin, and it deletes another designer's artwork. `admin-remove-design` deletes whatever paths the row holds, and designers write those columns. Fix: also select `designer_id` and only remove paths starting with `${designer_id}/`. Redeploy the function.
3. **S3 High: fixed.** `scripts/move-avatars.mjs` trusted the user-writable `avatar_path`, so it could have deleted any user's photo. It now skips paths outside `{id}/profile/`. It was never run.
4. **A1 High: the dashboard's "Unlock account" can never work.** Affects admins and locked users. `admin-account-security/index.ts:62` calls `admin_unlock_account` with the service-role client, so `is_closetx_admin()` is false and `auth.uid()` is null. Fix: call it with the admin's own token. Do this together with A2.
5. **A2 Medium: leftovers from permanent lockouts, and no way to clear a cooldown.** Nothing sets `is_admin_locked` or writes `admin_notifications` any more (since `20261218`). Dead code: the dashboard's Unlock UI and 12 s polling (`dashboard.js:189, 330-367, 826-836`), the `adminLocked` branches in `login-with-lockout`, `password-security`, `auth.js:161`, `session_store.dart:21` and `account_screens.dart:26-27, 616`. Decision for the owner: repurpose it as "Clear cooldown" (list `locked_until > now()`; `admin_unlock_account` already resets the timer) or delete it.
6. **A4 Medium: a failed designer removal leaves broken live designs.** Affects shoppers. `admin-remove-designer` empties Storage *before* deleting the account. If `deleteUser` fails (e.g. the `admin_audit_log` foreign keys have no `on delete`), published designs stay with their images gone. Fix: delete the account first, then Storage. Make the audit foreign keys `on delete set null`.
7. **S4 Medium: designers can see part of a shopper's email.** `get_conversation_shopper_profiles` returns `full_name`, which defaults to the part of the email before the @. It also includes threads the shopper never wrote in. Fix: copy the email-prefix filter from `get_brand_designer_name` and add `c.last_message_at is not null`.
8. **S5 Medium: some fields change after approval without a new review.** Caused by approved designers. `impact_tag` (public free text), `size_chart`, `garment_template`, `pattern_mode`, `fit_cut`, `gender_target` and `is_made_to_order` don't send a design back to pending. Fix: add them to `protect_closetx_design_review`.
9. **S6 Medium: photo and logo URLs can point anywhere.** `profiles.avatar_url` (any user) and `brands.logo_url` (designers) accept any URL, e.g. a tracking pixel. Fix: check constraints requiring the project's storage URL plus the owner's folder.
10. **A3 Medium (known): password guesses made directly against Supabase Auth are never counted, and the per-IP limit trusts a spoofable `X-Forwarded-For`.** Anyone can attack any account this way. Fix: turn on Supabase Auth rate limits or CAPTCHA, and use the IP header the platform adds.
11. **Low:**
    - Fake names: `author_name`, `asker_name` and feedback `author_email` are free text ("ClosetX Admin"). Fill them from the profile in a trigger.
    - Designers can review their own designs. Add `designs.designer_id <> auth.uid()` to `design_reviews_create_own`.
    - A guest can spam any designer's inbox by making new tokens. Add an IP or global limit.
    - Any signed-in user can upload 10 MB to `design-images/{uid}/profile/`. Drop that rule once old APKs are gone.
    - The guest token survives sign-out on shared devices, so the next guest sees the previous guest's chats.
    - Reset and login responses reveal which emails have accounts (423 / `attemptsLeft`).
    - A non-admin who tries the admin login is signed out on all devices (`auth.js:124`, use `scope: 'local'`).
12. **Afterwards:** live RLS tests per role for S1, S2 and S4 and a cross-user write; a test that unlock / clear-cooldown works; a test that the move script skips a foreign path.

Confirmed fine:
- RLS is owner-only on profiles, brands, designs, saves, follows, release alerts, messages and notifications.
- No one can approve themselves.
- Every SECURITY DEFINER function has `search_path = ''`.
- Guest RPCs check the token hash.
- Storage writes are limited to the owner's folder.
- Every admin Edge Function checks `closetx_admin` before using the service role.
- No service key in any client.
- No stored XSS in the dashboard.
- No admin calls from Flutter.

## Profile photos moved to their own `avatars` bucket (2026-12-11, released in v1.1.7)

- **Move done 2026-12-11:** the owner ran `scripts/move-avatars.mjs --apply`: 1 photo moved, 0 failed, 0 skipped. Nothing is left in `design-images/{id}/profile/` that a profile uses. Older APKs can still upload there until the old policy is dropped. If so, rerun the script.
- The owner's network drops one of Supabase's two Cloudflare addresses (`104.18.38.10` never answers, `172.64.149.246` works). So the script now retries connection failures (5 tries, 2 s apart; every step is safe to repeat), and it ends with `process.exitCode` instead of `process.exit()` (which crashed Node 24 on Windows while connections closed). These script edits and the README `--no-verify-jwt` note are not committed yet.

- **Order: apply migration `20261222000000_avatars_bucket.sql` → run `scripts/move-avatars.mjs` → deploy app.** Without the migration, photo uploads in this app version fail (no bucket). The migration adds a public `avatars` bucket (2 MB, PNG/JPEG/WebP) with owner-folder insert/update/delete policies. Any signed-in account can upload, as before.
- App: `updateProfilePhoto` uploads to `avatars/{uid}/avatar-<time>.<ext>`. When replacing a photo, an old path containing `/profile/` is deleted from `design-images`, so unmoved photos are not orphaned.
- `admin-remove-designer` now empties the designer's folder in both buckets (needs redeploy: `supabase functions deploy admin-remove-designer`).
- Move script: dry run by default, `--apply` copies each `profiles.avatar_path like '%/profile/%'` file to `avatars`, repoints `avatar_url`/`avatar_path` only if unchanged meanwhile, then deletes the old file. Rerunnable. Service role key from env only, never saved.
- Kept on purpose: the `design_images_insert_own_profile_photo` policy, so installs on older APKs can still upload. Drop it once everyone has updated, then rerun the move script for any stragglers.
- Background: designs removed in the dashboard are hard-deleted (row + 3 files). Leftovers in `design-images` are orphan files, not soft-deleted rows; the read-only orphan query is in this session's notes, and nothing was deleted.
- `flutter analyze` clean, `closet_store_test` + `widget_test` pass, script syntax-checked. Not run against live Supabase.

## Inbox avatars (2026-12-11, not committed)

- Inbox rows show who the other side is instead of a chat icon. Shoppers and guests see the brand logo, or its initial (`BrandLogo`, 40 px). Designers see the shopper's photo and name (before, every signed-in shopper showed as "Shopper"), or the initial when there is no photo; guests always show their initial. **Needs migration `20261221000000_conversation_shopper_profiles.sql`**: `get_conversation_shopper_profiles()` (security definer) returns name + photo only for shoppers in a conversation with the calling designer. Without it the inbox still works, with "Shopper" and initials. Fetched again only when a new shopper appears. Brand name + logo come from one cached `brands` lookup per designer (`_withBrands`), now also for guests. No schema change. `flutter analyze` clean, inbox tests pass.

## Shopper notifications and brand release alerts (2026-12-11, not committed)

- **Needs migration `20261220000000_shopper_notifications_and_brand_alerts.sql` before live testing or deploy.** The app now selects `brand_id, brand_name, dedupe_key, design_id` from the notification feed and `notify_releases` from `brand_follows`, so without it the bell fails to load (designers too) and brand pages fail. The requested name `20261219000000_…` was already taken by profile photos, so it is one day later.
- Schema: shoppers reuse `designer_application_notifications` (`designer_id` = recipient; its own-row RLS and Realtime already fit). New types `new_release`, `app_update`, `inactivity_nudge`; columns `brand_id`, `brand_name`, `dedupe_key` (unique per recipient). `brand_follows.notify_releases` with an own-row update policy. Trigger `designs_notify_brand_release_followers` (security definer) notifies followers with alerts on when a design is first published (`release:<design>` key, so a re-approval after an edit does not notify again; the designer is never notified of their own brand). RPC `add_system_notification(p_type, p_version)` (security definer, caller only): app update once per version, nudge at most once per 3 days.
- App: the Discover bell (`NotificationsButton`, was `DesignerNotificationsButton`) shows for every signed-in user, and is hidden for guests. The sheet (`NotificationHistory`, was `DesignerNotificationHistory`) has System + Saves & activity for designers, and System + New releases for shoppers. Same 5-newest/expand, optimistic mark-all-read with rollback. Tapping a release opens the brand page, an update opens the APK (`AppUpdateService.openUpdate`), a nudge goes to the Browse tab. Fixed on the way: `_withRead` dropped fields, so a marked-read release lost its brand.
- System notices: `lib/services/system_notifications.dart` runs once when a shopper's bell loads. It stores last active per user in SharedPreferences and adds a nudge after 3+ days away. It adds an update notice when GitHub has a newer release (Android/iOS only; web is always current).
- Brand page: an outlined bell next to Follow (filled `notifications_active` when on). Turning it on follows the brand. Unfollowing ends alerts (the row is deleted). Both are optimistic with rollback (`ClosetStore.toggleReleaseAlertsOptimistic`). A guest gets a snackbar with a Sign in action.
- Tests: `notifications_sheet_test.dart` (shopper sections, labels, rollback, tap pops with the release; nudge after 3 days and not on first visit; update once per version; failed nudge retried) and `brand_and_guest_ui_test.dart` (guest bell guard, filled bell, store toggle/rollback/unfollow). `flutter analyze` clean, **65 tests pass**. Not run against live Supabase or in a browser. The SQL is not executed anywhere.

## Designer notifications split into sections (2026-12-11, not committed)

- Designer notification sheet (`DesignerNotificationHistory`, `discover_screen.dart`) now has two sections: **System** (application and design review decisions) and **Saves & activity** (shopper saves). Each shows its newest five with its own "Show older" toggle and an empty line when it has none. No schema change. `notifications_sheet_test.dart` covers the split; passes.

## Repo synced to deployed Edge Functions (2026-12-11, not committed)

- `supabase functions download` showed two deployed functions differed from the repo (edited outside git before). Copied the deployed versions in: `review-designer-application` (decision email via **EmailJS**, `EMAILJS_TEMPLATE_ID`; Resend is gone; profile update uses the admin's own client and RLS) and `admin-remove-design` (deletes the row first, then images; image cleanup failure is a warning). README now documents EmailJS. EmailJS is the only email provider. The other six deployed functions matched the repo.

## Brand profile header (2026-12-11, not committed)

- `BrandProfileScreen` header is now: logo | brand name (24, max 2 lines) → designer byline (24 px round photo or initial + name, 13.5 w600, one line with ellipsis; only when the brand has designer name/photo) → followers · location (13, muted, max 2 lines). Bio, Follow/Following and Message stay below; follow state and count still come from `ClosetStore`.
- The old large centred `_DesignerBadge` below the bio is gone. The title block is the public `BrandHeaderTitle` widget so it can be tested; the header skeleton gained a byline bone.
- Tests: `test/brand_and_guest_ui_test.dart` adds two (order and avatar size at 360 px with long names and no overflow; no byline without designer info). `flutter analyze` clean, **58 tests pass**. Not looked at in a browser.

## Profile name, photo and pop-ups (2026-12-11, not committed)

- Sign-up no longer asks for a name: it starts as the part of the email before `@` (also what the Confirm signup email greets). Google sign-ups keep their Google name.
- Signed-in shoppers and designers can rename themselves (pencil next to the name on Profile; `showProfileNameDialog`, shared `_NameDialog` with the guest-name dialog; `SessionStore.updateFullName`, 1–60 chars) and set a profile photo (`_ProfilePhotoButton`, `updateProfilePhoto`). Brand pages still show only approved designers' photos.
- **Needs migration `20261219000000_profile_photos_and_names.sql`** before shoppers/pending designers can upload: a storage insert policy for `{uid}/profile/`, and a 100-char cap on `full_name` (NOT VALID, so existing rows are untouched). Without it their photo upload fails with an error; names work without it.
- Dialogs and bottom sheets: white surface, no pink Material tint, 24 px corners, ink scrim, heading-style titles (`lib/theme.dart`).
- `flutter analyze` clean, 56 tests pass. No new tests for the name dialog or photo upload; not run in a browser.

## Security fixes H1–M2 from the 2026-12-11 audit (released as v1.1.6)

- Reset password screen: both new-password fields now have the show/hide eye (shared `_passwordVisibilityToggle`, same toggle as log-in). Not committed.
- Reset emails never arrived: the EmailJS reset template's To Email was `{{email}}`, but the function sends `to_email`. Owner changed it to `{{to_email}}` on 2026-12-11. EmailJS sends through `adminclosetx@gmail.com` (service `service_0a3zqef`, matches the secret).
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

- **2026-12-12: removed all 10 skills from `.claude/skills/`**, including the three added below. They matched the copies in the `claude-skills` repo (`archive/legacy-pack/`) apart from line endings, and overlapped with the global `master-toolkit` skill. To restore one, copy it back from there.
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
- **Commit:** leave out `graphify-out/cache/`. Never commit `supabase.env.json` or the Android key files.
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
