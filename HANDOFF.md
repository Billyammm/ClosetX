# Handoff

Open work only. Finished tasks have been removed.

## Current State

- `flutter analyze` clean; 40 tests passing.
- Pushed to `main`. Includes finished but unverified work: network resilience, upload screen fixes, skeleton screens and optimistic UI, and admin dashboard table and chart skeletons (checked on a test page only).
- Not tried on a real device or a mobile Chrome viewport. No real network switch has been tried.

- Discover filters redesigned (gender underline tabs, slim category chips, tighter spacing) in `lib/screens/discover_screen.dart`; not yet checked visually.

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

1. Verify on the TECNO LJ6 and in a Chrome mobile viewport (379×683):
   - Scroll to **Submit for review**.
   - Check the shirt is light before uploading artwork.
   - Check skeletons turn into content without layout jumps.
   - Check bookmark, publish/hide, resolve, answer and send react at once and undo when offline.
   - Switch Wi-Fi to mobile data while browsing and uploading.
2. If fields are still missing on web, capture the browser console output.
3. Check the dashboard's loading state when signed in; before deploying it, bump `admin-dashboard/VERSION`.
4. Commit, leaving out the **Repo audit** section or fixing those holes first (the repo appears to be public).
