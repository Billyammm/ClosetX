# ClosetX

ClosetX is a Flutter fashion app for local designers. Shoppers browse
published designs, view them on a 3D garment, and try them on with their
camera. They can also follow brands, message designers, ask questions and leave
reviews. Designers create their brand and upload front and back artwork for a
T-shirt, polo, button-down polo, hoodie, women's crop top, women's dress (short-sleeve or sleeveless) or
women's gown (slim or flared). A dress or gown can also be covered in one repeating fabric pattern. There is no
checkout: the Fitting List is for saving and asking about designs.

> **AI agents:** start with `AGENT-GUIDE.md` for a repo map, commands, and
> guardrails. This README remains the authoritative setup/deploy reference.

## Run the app

1. Install the Flutter SDK (releases are built with 3.47.9). Node.js is needed
   only for the admin dashboard and its tests.
2. From the project directory, run `flutter pub get`.
3. Run the web build (3D view and camera try-on run in the browser):

```powershell
flutter run -d chrome --dart-define-from-file=supabase.env.json
```

For an Android emulator or device, pass the same Supabase configuration:

```powershell
flutter run -d <device-id> --dart-define-from-file=supabase.env.json
```

In VS Code, select **ClosetX (Supabase)** from Run and Debug to launch with
the project configuration.

ClosetX exits at startup if `SUPABASE_URL` or `SUPABASE_ANON_KEY` is missing.
Use `--dart-define-from-file=supabase.env.json` or the **ClosetX (Supabase)**
VS Code configuration rather than running `flutter run` without configuration.

### Deploying the web app for iPhone Safari

The shopper web app is deployed separately from the admin dashboard. The
`Web deployment` GitHub Actions workflow builds Flutter Web and deploys
`build/web` to Vercel whenever `main` changes. Production web deployments are
restricted to `main`, share one cancel-in-progress workflow group, and start
from a clean Flutter build. The Vercel headers disable caching for the web app
shell and compiled entry points so browsers fetch the current deployment.

Create a separate Vercel project for this repository with the project root set
to the repository root. **Do not connect it to Git:** the workflow already
deploys the built app, and a Git connection would publish the raw repository
files instead. Then add these GitHub Actions secrets:

- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `VERCEL_TOKEN`
- `VERCEL_ORG_ID`
- `VERCEL_PROJECT_ID`

After the workflow succeeds, use the Vercel project's production domain in
Safari. Add that HTTPS domain to Supabase Authentication → URL Configuration,
including the site URL and redirect URL, before testing sign-in and email
confirmation.

### Installing the latest Android app

Always use the repository installer for phone updates. It removes the previous
release APK, builds the current workspace with `supabase.env.json`, verifies
that a new APK was produced, and installs that exact APK:

```powershell
.\scripts\install-latest-app.cmd
```

To target a different connected Android device:

```powershell
.\scripts\install-latest-app.cmd -DeviceId <device-id>
```

The installer is preferred over `flutter install`, since direct installation
can reuse an outdated APK from the local build output.

The installer requires `android\key.properties` so local builds use the same
release certificate as published APKs. A debug-signed APK cannot update a
published release and Android will report that the package is different. If
the app currently installed on a device was built locally with the debug
certificate, uninstall it once, then install the signed APK from the GitHub
Release page. Future published releases will update normally.

### Publishing Android releases for testers

The GitHub Actions workflow builds a signed APK and publishes it as a GitHub
Release whenever a version tag such as `v1.0.1` is pushed. Releases are public
because this repository is public. Testers can download the APK from
`https://github.com/Billyammm/ClosetX/releases`.

Before the first release:

1. Create a dedicated upload key in PowerShell from the project root:

   ```powershell
   keytool -genkeypair -v -keystore android\closetx-upload-key.jks -keyalg RSA -keysize 2048 -validity 10000 -alias closetx-upload
   ```

   Choose and keep a strong key password. Back up `android\closetx-upload-key.jks`
   and its passwords somewhere private and secure. The key is ignored by Git;
   never commit or share it.
2. Open **GitHub → Billyammm/ClosetX → Settings → Secrets and variables →
   Actions** and create these repository secrets:

   - `SUPABASE_URL`: the project URL from your local `supabase.env.json`
   - `SUPABASE_ANON_KEY`: the publishable/anon key from that file (never use a
     `service_role` key)
   - `ANDROID_KEYSTORE_BASE64`: the upload keystore encoded as one Base64 line.
     Copy it to the clipboard from PowerShell with:

     ```powershell
     [Convert]::ToBase64String([IO.File]::ReadAllBytes("android\closetx-upload-key.jks")) | Set-Clipboard
     ```

   - `ANDROID_STORE_PASSWORD`: the keystore password
   - `ANDROID_KEY_PASSWORD`: the key password
   - `ANDROID_KEY_ALIAS`: `closetx-upload`
3. Push the repository changes to GitHub, then create and push a new version
   tag from the commit you want to release. For the first release:

   ```powershell
   git tag v1.0.1
   git push origin v1.0.1
   ```

4. In **GitHub → Actions**, watch the **Android release** workflow. When it
   succeeds, share the release page link with testers. Each new version tag
   creates another release with the APK attached.

The upload key must be backed up: every release needs the same key for Android
to install as an update over the previous release. APKs signed with the
development/debug key may need to be uninstalled once before installing the
first GitHub release. Testers download and install each new APK manually; this
does not provide Play Store-style automatic updates.

To use a Chromium browser other than Chrome (for example Brave), set
`CHROME_EXECUTABLE` to its `.exe` first.

Use `flutter analyze` to check the project and `flutter test` to run the app
tests. The dashboard's model names, the try-on print areas and the login and
password reset functions have Node tests:

```powershell
node --test test/admin_dashboard_model_test.mjs test/tryon_print_bounds_test.mjs test/auth_functions_test.mjs
```

### App update notifications

Android and iOS builds check the public GitHub releases feed when they start.
If a newer release is available, ClosetX sends one professional update
notification per release. Tapping the notification opens the release APK
download link in the device browser. Notifications require the user to allow
notifications when prompted. Signed-in shoppers also get an "App update
available" entry in their in-app notifications (once per version); tapping it
opens the same download.

## Supabase setup

1. Copy `supabase.env.json.example` to `supabase.env.json` and fill in the
   project URL and the publishable or legacy `anon` key. The file is ignored by
   Git. Never put a `service_role` secret in the app.
2. In **Authentication → URL Configuration**, add every URL used by the app to
   the redirect URLs, and set the **Site URL** to
   `https://closetxapp.vercel.app`:

   - `https://closetxapp.vercel.app` for the deployed web app
   - The URL you run the web app on (for example `http://localhost:5000`)
   - `closetx://login-callback/` for Android and iOS Google sign-in

   The mobile redirect must match the value in
   `lib/state/session_store.dart` exactly. Web Google sign-in always returns to
   the production URL above, including when started from a Vercel preview.
   **Sign-up and email confirmation.** The app signs people up with Supabase
   Auth (`SessionStore._signUp`), passing `role` and `full_name`; the
   `create_closetx_profile` trigger makes designers `pending`. With **Confirm
   email** on, Supabase emails a confirmation link through custom SMTP
   (Gmail), and the person logs in after opening it. This stops anyone
   registering an address they do not own, and an address that already has an
   account gets the same reply. "Forgot password" also confirms the address.
   EmailJS still sends password reset and designer decision emails.

   Set up once:
   - **Gmail:** on the sending Gmail account, turn on 2-Step Verification,
     then create an **App password** (Google Account → Security → App
     passwords).
   - **Authentication → Emails → SMTP Settings:** enable custom SMTP. Host
     `smtp.gmail.com`, port `465`, username = the Gmail address, password =
     the app password, sender email = the Gmail address, sender name
     `ClosetX`.
   - **Authentication → Sign In / Providers → Email:** turn **Confirm email**
     on.
   - **Authentication → Email Templates → Confirm signup:** set the subject
     and body; the link is `{{ .ConfirmationURL }}`.
   - **Authentication → Rate Limits:** check "emails sent per hour" is high
     enough for a busy day.
   - **Authentication → URL Configuration:** the redirect URLs must include
     the web URL and `closetx://login-callback/` (already needed for Google).

   **Login and password reset.**
   - Wrong passwords never lock an account or a connection.
     `login-with-lockout` keeps its old name because released apps call it,
     but it only checks the password. The app shakes both fields and, after
     every third wrong password in a row, pauses its **Log in** button for 15
     seconds, then 30. That pause is only on screen: it does not stop a script
     from guessing, so give every admin account a long, unique password.
   - "Forgot password" sends at most 3 emails per account per hour. It counts
     with `claim_password_reset_request` from
     `20270103000000_atomic_ip_limits.sql`, so apply that migration before
     deploying `password-security`. The login functions in the same file are
     not used.
   - Deploy the changed functions with the Supabase CLI:

   These two are called before anyone is signed in, so they were deployed
   with `--no-verify-jwt` (a publishable key is not a JWT). Keep the flag:

   ```powershell
   supabase functions deploy login-with-lockout --no-verify-jwt
   supabase functions deploy password-security --no-verify-jwt
   ```

   - In **Authentication → Hooks**, add a **Customize Access Token (JWT)
     Claims** hook using the Postgres function
     `public.closetx_access_token_hook`. It refuses tokens for accounts locked
     in the database. Nothing locks accounts any more, so it is only a way for
     an administrator to block one by hand.

   Accounts already confirmed are unaffected. An unconfirmed account can be
   confirmed in **Authentication → Users**, or by its owner through
   "Forgot password".
3. In **Authentication → Users**, set this account's **App metadata** to
   `{"closetx_admin": true}` for each administrator. Admins must sign out and
   sign back in after changing app metadata.

### Database migrations

Migrations are in `supabase/migrations/`. Their names start with a timestamp,
and that is the order to run them in. `supabase/legacy-migrations/` is archived;
do not run it.

- **New Supabase project:** run **every** file, oldest first. The app reads
  columns and functions from across the whole set, so a partial setup fails.
- **Existing project:** never rerun the base schema
  (`20261006000000_closetx_schema.sql`). Run only the files it does not have yet,
  oldest first. Files run in the SQL Editor do not appear in Supabase's migration
  history, so check the tables and functions themselves, not only that list.
- **New migration:** give it a timestamp later than the newest file.

Apply these before releasing an app version that uses them:

| Migration | Without it |
|---|---|
| `20261020100000_design_print_fit_adjustments.sql` | the catalog and design uploads fail |
| `20261208000000_garment_sizing_and_communication.sql` | the catalog, uploads, chat and questions fail |
| `20261220000000_shopper_notifications_and_brand_alerts.sql` | notifications fail to load |
| `20261222000000_avatars_bucket.sql` | profile photo uploads fail |
| `20261231000000_polo_styles_and_chest_logos.sql` | polo designs and small chest logos are rejected on submit |
| `20270101000000_sleeveless_dress.sql` | sleeveless dress designs are rejected on submit |
| `20270103000000_atomic_ip_limits.sql` | password reset emails are not sent |

`20261019200000_backfill_design_review_notifications.sql` adds unread
notifications for past design decisions that have a review timestamp. Decisions
without one cannot be reconstructed.

**Shopper notifications** come from
`20261220000000_shopper_notifications_and_brand_alerts.sql`. It adds `brand_follows.notify_releases` (the bell on a
brand page), a trigger that notifies those followers when a design of that
brand is first published, and the `add_system_notification` function the app
uses for "App update available" and "New drops are waiting" (after 3+ days
away) notices. Shoppers reuse the `designer_application_notifications` feed;
`designer_id` is the recipient's id.

### Admin dashboard

The static dashboard is in `admin-dashboard/`. Serve the ClosetX project root
over HTTP so the dashboard can load `supabase.env.json` from that root (do not
open the HTML files directly with `file://` or serve only the `web/` folder).
Before serving locally, run `node admin-dashboard/prepare-tryon.mjs` to copy the
shared 3D viewer assets into the dashboard directory. Vercel runs this step
during its build automatically.
Open `http://localhost:<port>/admin-dashboard/` using your local static-file
server. Sign in with an account marked as an admin above.

For Vercel, set the project root directory to `admin-dashboard` and add
`SUPABASE_URL` and `SUPABASE_ANON_KEY` as Production environment variables.
The `/api/config` function exposes only those public client settings to the
dashboard; never configure a `service_role` key there. Redeploy after changing
the variables. The dashboard returns password-recovery emails to the same
login URL that requested them. Add the production login URL and any Preview
login URL you intend to use to Supabase's Authentication → URL Configuration
→ Redirect URLs, and set the production dashboard URL as the Site URL. The
login page accepts recovery links and lets administrators set a new password.

The dashboard's Tailwind styles are compiled into `css/tailwind.css`. After
adding or changing Tailwind classes in its HTML or JavaScript, rebuild and
commit that file:

```powershell
cd admin-dashboard
npx tailwindcss@3.4.17 -c tailwind.config.cjs -o css/tailwind.css --minify
```

#### Admin dashboard versioning

The dashboard version is stored in `admin-dashboard/VERSION` using
`MAJOR.MINOR.PATCH` format and is displayed on the login page and in the
dashboard sidebar. Increment the version when releasing dashboard changes:
use PATCH for compatible fixes, MINOR for compatible features, and MAJOR for
breaking changes.

Use a feature branch instead of committing directly to `main`. Open a pull
request so changes can be reviewed and tested in Vercel Preview before merge.
After merging, Vercel deploys `main` to Production. Tag releases from the
updated `main` branch:

```powershell
git switch main
git pull
git tag -a admin-dashboard-v1.1.0 -m "Admin dashboard v1.1.0"
git push origin admin-dashboard-v1.1.0
```

Replace `1.1.0` with the version recorded in `admin-dashboard/VERSION`.
Keep environment files, Supabase credentials, and service-role keys out of
commits.

The dashboard manages designer applications, design approvals, accepted
designers, shopper saves by design, and feedback submitted from the app's
**Profile → Share feedback** screen. New designer applications and designs
remain unavailable to shoppers until approved. Admin access is checked
server-side using Supabase RLS and the `closetx_admin` app-metadata claim; never
use a `service_role` key in the dashboard.

To enable designer account removal, link the Supabase CLI to the project with
`supabase link --project-ref <project-ref>`, then deploy the
`admin-remove-designer` Edge Function with
`supabase functions deploy admin-remove-designer`. It verifies the requesting
admin, removes the designer's uploaded images, and deletes their Auth account.
The function uses Supabase's server-side `SUPABASE_SERVICE_ROLE_KEY`; never put
a service-role key in the dashboard or app. Removing an account permanently
deletes its profile, brand, and designs as well.

To enable design removal from the approvals dashboard, deploy the
`admin-remove-design` Edge Function with
`supabase functions deploy admin-remove-design`. It verifies the requesting
admin, removes the selected design, and cleans up its uploaded images.

#### Designer application email notifications

The app confirms when a designer application is submitted. When an admin
accepts or declines a pending application, the dashboard calls the
`review-designer-application` Edge Function, which updates the application and
sends the decision to the applicant's registered email address using EmailJS
(ClosetX's only email provider; password reset emails use it too).

1. In EmailJS, create a template for the decision email. It receives
   `to_email`, `to_name`, `subject`, `application_status` (`approved` or
   `declined`), `message` and `rejection_reason`.
2. Set the Edge Function secrets in the linked Supabase project:

   ```powershell
   supabase secrets set EMAILJS_SERVICE_ID=your_service_id
   supabase secrets set EMAILJS_TEMPLATE_ID=your_decision_template_id
   supabase secrets set EMAILJS_PUBLIC_KEY=your_public_key
   supabase secrets set EMAILJS_PRIVATE_KEY=your_private_key
   ```

3. Deploy the function:

   ```powershell
   supabase functions deploy review-designer-application
   ```

The EmailJS private key and Supabase service-role key remain server-side and
must never be added to the Flutter app, dashboard configuration, or source
control. If a decision is saved but EmailJS cannot send the email (or its
secrets are missing), the dashboard displays a warning rather than reporting
that the notification was sent.

The app only displays published designs fetched from the configured Supabase
project. It does not bundle fallback/sample products. If the project
configuration is missing or a catalog request fails, the app shows a
configuration or connection error instead of displaying stale or sample
content.

### Accounts

- **Shopper**: browses designs as a guest or signed in. A shopper account is
  required to save designs; designers cannot use their designer account to
  create shopper saves. Saved designs are private to the shopper, while the
  design's save count is visible to its designer and admins.
- **Designer**: chosen when creating an account. An admin must accept the
  application before the designer can create a brand and upload designs from
  **Profile → Designer studio**. The brand needs a logo before the first upload.
  Each upload needs a product photo for the shop and front and back artwork
  (PNG, JPEG or WebP, up to 10 MB each), a price, a category and a garment
  colour.
  The app confirms submission and emails the registered address when an admin
  accepts or declines the application. Designs go to admin review before they
  can be published; accepted designs can later be hidden or deleted from the
  studio.

Artwork and brand logos are stored at `design-images/{user_id}/{brand_id}/…`;
only the owning designer can write to their folder. The bucket is public, so
anyone with an image's link can open it, even before the design is published.
Profile photos (every account) are stored at
`avatars/{user_id}/avatar-<time>.<ext>` (2 MB, owner-only write), from
migration `20261222000000_avatars_bucket.sql`. To move photos uploaded before
that, run once with the service role key in the environment only:
`node scripts/move-avatars.mjs` (dry run), then `--apply`.

## 3D view and camera try-on

`web/tryon/index.html` is a standalone page that the app embeds in an iframe on
the web and in a WebView on Android:

- **three.js** loads the rigged garment for the design: `shirt.glb`, `polo.glb`,
  `button_down_polo.glb`, `hoodie.glb`, `crop_top_women.glb`, `dress.glb`, `dress_sleeveless.glb`,
  `gown_slim.glb` or `gown_flared.glb` (crop tops, dresses and gowns are women only).
  `Garment.modelFileNameFor` picks the file, and a model that fails
  to load falls back to `shirt.glb`. Each has a garment mesh such as `Shirt_Blank`
  (baked normal and AO maps, shape keys `ChestWide`, `WaistWide`, `SleeveWide`,
  `Longer`) and an invisible `Body_Occluder` mannequin on the rig `Hips`,
  `Spine`, `Chest`, `Neck`, `Shoulder/UpperArm/Forearm/Hand .L/.R` and
  `Hem.F/B/L/R`. Front and back artwork is projected onto the chest and
  back in the rest pose, so prints follow the cloth. It is cut off at each
  model's `zone` in `GARMENTS`, so it never reaches the collar, sleeves or hem.
  All-over patterns are not cut off. On a dress, the pattern follows a second UV
  set that lays each panel flat, and the garment colour dyes it. The inside of a
  skirt shows the same fabric, darker (`UNDERSIDE`).
  Transparent parts of uploaded artwork continue to show the shirt colour.
- **MediaPipe Pose Landmarker** (`@mediapipe/tasks-vision`) tracks the body.
  Its 3D world landmarks are retargeted onto the rig: hips and chest turn and
  lean in 3D (so turning sideways or around keeps the shirt on), upper arms and
  forearms aim at the elbows and wrists, and hem bones lag behind for sway. The
  2D landmarks place and size the shirt on screen; the shoulders rise with the
  arms, the sleeves move to the person's shoulder width, and the occluder hides
  whatever should be behind the body. The nose position decides
  front versus back when MediaPipe mixes up left and right.

The page reads these from its query string:

| Name | Values |
|---|---|
| `mode` | `3d` (default) or `camera` |
| `model` | a file name above; default `shirt.glb` |
| `front`, `back` | artwork URLs |
| `color` | garment colour, `#RRGGBB` |
| `size` | `S`, `M` (default), `L` or `XL` |
| `patternMode` | `chest_graphic` (default), `all_over_pattern` or `solid` (no artwork) |
| `frontScale`, `frontOffsetX`, `frontOffsetY` (and `back…`) | print size and position; on a patterned dress, `frontScale` 1 is a 20 cm repeat |
| `autoRotate` | `false` stops the 3D view turning |
| `view` | `back` opens the 3D view on the back |

The app sends later design changes with `postMessage`. The page loads three.js, MediaPipe and the pose model from public
CDNs, so it needs an internet connection. The camera needs a secure context
(`localhost` or HTTPS).

The design uploader maps the full artwork canvas to a print box on the chest
and back (`front`/`back` in `GARMENTS`), stretched to fit it. Designers should
upload a transparent PNG of the graphic only. If the upload looks like a whole
garment or has a solid background, the form warns and offers **Remove shirt
background** (`lib/utils/artwork_background.dart`): it clears the fabric and
drawn seams on the device, trims the empty margins, and sets the garment colour
to the removed fabric. The size and position sliders change so the graphic stays
where it was; one under 20% of the print box grows to 20%. When the shirt sits on its own background, tapping
the shirt clears its colour too. It works on flat mockups, not photos with folds.
Transparent parts of an image do not cover the shirt. The shirt colour is
automatically matched to the most common visible artwork colour across the
front and back designs; designers can reapply this match or choose a colour
manually. Designers can adjust each side's size and horizontal/vertical
position before submitting. **Camera**, above the 3D preview, opens the camera
try-on with the design as it is in the form, before anything is uploaded (web
and Android).

Gowns are saved as `garment_template = 'dress_sleeveless'` with the category
`Slim Gowns` or `Flared Gowns`, which the upload form locks; the app and the
dashboard pick the model from both values. Discover shows them under one
**Gowns** filter.

For a dress or gown, the designer picks **Fabric pattern** or **Front and back
graphics**. A fabric pattern is one image, best square and seamless, repeated
every 4 to 40 cm. White keeps its own colours and any other tint dyes it. It is
saved in the existing columns: the same image as front and back,
`pattern_mode` `all_over_pattern`, and the pattern size as the print scale. Use
only fabric images you have the right to use.

The 3D viewer and camera try-on are available in the web build and on Android.
Android serves the bundled viewer from a local loopback address so WebView can
load the 3D assets and use the camera; camera try-on prompts for Android camera
permission. The viewer and pose-tracking libraries load from public CDNs, so
both features need an internet connection. iOS currently shows a notice
instead.
