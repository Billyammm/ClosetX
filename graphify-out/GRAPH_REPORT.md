# Graph Report - ClosetX  (2026-12-16)

## Corpus Check
- 214 files · ~155,051 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 69 file(s) not represented in the graph (top: .glb 14, (none) 10, .xcconfig 8)
- WARNING: 69 of 283 files seen (24%) have no supported extractor and are missing from this graph entirely. It may look complete while representing only part of the codebase.

## Summary
- 2959 nodes · 4501 edges · 173 communities (114 shown, 59 thin omitted)
- Extraction: 99% EXTRACTED · 1% INFERRED · 0% AMBIGUOUS · INFERRED: 63 edges (avg confidence: 0.87)
- Token cost: 0 input · 0 output

## Community Hubs (Navigation)
- Account Screens UI
- Account & Messaging Models
- Garment Data Model
- Supabase Repository
- Closet Shopping Screens
- Messaging Screens
- Artwork Background Removal
- Admin Dashboard Logic
- Discover & Notifications
- Export Skill Helpers
- Skeletons & Stateless Widgets
- Hoodie & Crop Top Builders
- Flutter Test Imports
- Admin Dashboard Pages
- Session & Auth State
- Background Removal Dialog
- Mannequin Builder
- Apple Platform Runners
- Stateful App Screens
- UV & Retopology Tools
- Closet Store & Cart
- Shared Closet Widgets
- Try-on Android WebView
- Blender Runner Script
- Unity AR MVP
- Blender Core Helpers
- Android Release CI
- Linux Desktop Runner
- Mesh QA Tools
- Account Security Schema
- App Shell & Navigation
- Garment Fit Helpers
- Web Deploy CI
- Brand Profile Screen
- Flutter Dependencies
- Brand Follows & Guest Chat Schema
- Clothing Skill Helpers
- Login & Upload Tests
- Polo Builder
- Asset Export Tool
- Garment Checker
- Notification & Reset Functions
- Try-on Web Iframe Bridge
- State Scopes & Product Tests
- Network Retry & Tests
- Clothing Garment Tool
- Five Edge Functions
- Dress Builder
- Core Profiles & Brands Schema
- Sizing & App Config
- Fit Profile Editor
- Legacy Core Schema
- Data Shape & Messaging Schema
- README Setup & Operations
- App Update Service
- Try-on Preview Script
- Try-on View Tests
- Try-on Params & Print Fit
- Try-on Screen
- Nine Garment Models & Gowns
- Artwork Tests
- Try-on Design & Pose Input
- Notification Tests
- Blender Core Docs
- Export Skill Docs
- Artwork Colour Matching
- Win32 Window Lifecycle
- Windows Console Utils
- Try-on Entry Points
- Win32 Window Creation
- Asset QA Helpers
- Blender QA & Clothing Docs
- Clothing Script Output
- Clothing Layer Tracking
- Blender Core Script Output
- Blender Core Layer Tracking
- Retopology Helpers
- Login & Dashboard Node Tests
- Camera Start & Render Loop
- Pose Solver & Hem Limit
- Supabase Config
- Shirt Mockup Fixture
- Designs & Saves Schema
- App Theme & Styling
- Web PWA Manifest
- Garment Rig Rules
- Windows Flutter Window
- Admin Workflow Schema
- Windows Message Handler
- Print Bounds & Hem Tests
- Local Web Server
- Win32 Message Handling
- Blender Environment Report
- Try-on Messages & Model Choice
- Windows Plugin Registry
- System Notifications
- Asset QA Layer Tracking
- Retopology Layer Tracking
- Win32 Window Class
- Agent & Project Rules
- System Diagram v1.3.0
- Asset QA Script Output
- Retopology Script Output
- Review Names & Stats Schema
- Dart Lint Config
- Asset QA Argument Parser
- Retopology Argument Parser
- Avatar Move Script
- Own Photo URL Guards
- Atomic Limit Functions
- Asset QA Agent Config
- Clothing Agent Config
- Blender Core Agent Config
- Export Agent Config
- Retopology Agent Config
- Privacy Policy
- Print Projection Shader
- PR Checklist & Versioning
- Asset QA Selection
- Asset QA Layer Nodes
- Retopology Layer Nodes
- Design Reviews Schema
- Win32 Point
- Win32 Size
- Admin Vercel Config
- Android Main Activity
- Crop Top Shape Keys
- _bpyx.py
- _bpyx.py
- _bpyx.py
- _bpyx.py
- _bpyx.py
- _bpyx.py
- _bpyx.py
- _bpyx.py
- _bpyx.py
- _bpyx.py
- _bpyx.py
- _bpyx.py
- _bpyx.py
- check_garment.py
- README.md
- account_screens.dart
- vercel.json
- architecture-graph.html
- architecture-graph.html

## God Nodes (most connected - your core abstractions)
1. `public.profiles` - 38 edges
2. `public.designs` - 28 edges
3. `Win32Window` - 27 edges
4. `Data shape (tables and buckets)` - 21 edges
5. `ClosetX README` - 20 edges
6. `GARMENTS print boxes and zones` - 18 edges
7. `Garment` - 16 edges
8. `public.brands` - 15 edges
9. `loadGarmentModel()` - 15 edges
10. `Admin dashboard page (dashboard.html)` - 15 edges

## Surprising Connections (you probably didn't know these)
- `Fitting List (save for inquiry, no checkout)` --references--> `public.saved_designs`  [EXTRACTED]
  AGENT-GUIDE.md → supabase/migrations/20261008120000_shopper_saved_designs.sql
- `Data shape (tables and buckets)` --references--> `public.password_reset_requests`  [EXTRACTED]
  AGENT-GUIDE.md → supabase/migrations/20261124180000_account_security.sql
- `Data shape (tables and buckets)` --references--> `public.saved_designs`  [EXTRACTED]
  AGENT-GUIDE.md → supabase/migrations/20261008120000_shopper_saved_designs.sql
- `Data shape (tables and buckets)` --references--> `public.admin_audit_log`  [EXTRACTED]
  AGENT-GUIDE.md → supabase/migrations/20261124180000_account_security.sql
- `Data shape (tables and buckets)` --references--> `public.admin_notifications`  [EXTRACTED]
  AGENT-GUIDE.md → supabase/migrations/20261124180000_account_security.sql

## Import Cycles
- None detected.

## Hyperedges (group relationships)
- **Build, check and preview a garment** — claude_skills_closetx_garment_scripts_build_dress, claude_skills_closetx_garment_scripts_build_gown, claude_skills_closetx_garment_scripts_check_garment, claude_skills_closetx_garment_scripts_preview_tryon, claude_skills_closetx_garment_skill_install_workflow [EXTRACTED 1.00]
- **Password protection without lockouts** — readme_login_pause, readme_password_reset_limit, readme_access_token_hook, readme_confirm_email [EXTRACTED 1.00]
- **The five Edge Functions** — supabase_functions_login_with_lockout_index, supabase_functions_password_security_index, supabase_functions_review_designer_application_index, supabase_functions_admin_remove_design_index, supabase_functions_admin_remove_designer_index [EXTRACTED 1.00]
- **Four user roles** — architecture_architecture_graph_guests [EXTRACTED 1.00]
- **Camera try-on frame: track, filter, solve, ease, draw** — web_tryon_index_trackpose, web_tryon_index_applypose, web_tryon_index_filtered, web_tryon_index_solve, web_tryon_index_followhem, web_tryon_index_easepose, web_tryon_index_render_loop [EXTRACTED 1.00]
- **Nine try-on garment models sharing one 16-bone rig** — web_tryon_index_shirt_glb, web_tryon_index_polo_glb, web_tryon_index_button_down_polo_glb, web_tryon_index_hoodie_glb, web_tryon_index_crop_top_women_glb, web_tryon_index_dress_glb, web_tryon_index_dress_sleeveless_glb, web_tryon_index_gown_slim_glb, web_tryon_index_gown_flared_glb [EXTRACTED 1.00]

## Communities (173 total, 59 thin omitted)

### Community 0 - "Account Screens UI"
Cohesion: 0.01
Nodes (177): _adjustedSide, _applyPreset, _awaitingGoogle, _back, _backAdjustment, _backGarmentColor, _backLooksLikeMockup, _backPreviewUrl (+169 more)

### Community 1 - "Account & Messaging Models"
Cohesion: 0.02
Nodes (92): AccountRole, answer, answeredAt, appVersion, authorName, avatarPath, avatarUrl, bio (+84 more)

### Community 2 - "Garment Data Model"
Cohesion: 0.03
Nodes (73): authorName, availableGarmentModels, backImageUrl, backPrintAdjustment, brandId, category, categoryLocked, chest (+65 more)

### Community 3 - "Supabase Repository"
Cohesion: 0.03
Nodes (75): addSystemNotification, _allPages, answerDesignQuestion, back, backPrintAdjustment, _brandColumns, bytes, category (+67 more)

### Community 4 - "Closet Shopping Screens"
Cohesion: 0.03
Nodes (57): _askPublicQuestion, _category, _change, _confirmSignOut, createState, designId, didChangeDependencies, _displayLabel (+49 more)

### Community 5 - "Messaging Screens"
Cohesion: 0.03
Nodes (61): ChatMessage, _answer, build, ChatThreadScreen, _ChatThreadScreenState, _controller, conversation, conversationId (+53 more)

### Community 6 - "Artwork Background Removal"
Cohesion: 0.03
Nodes (60): band, clear, codec, color, count, counts, decodeArtwork, diagonal (+52 more)

### Community 7 - "Admin Dashboard Logic"
Cohesion: 0.11
Nodes (58): allDesigners, allDesignReviews, allDesigns, allFeedback, appendStarRating(), applyCurrentSearch(), artworkImageUrl(), bindDashboardControls() (+50 more)

### Community 8 - "Discover & Notifications"
Cohesion: 0.04
Nodes (54): Fitting List (save for inquiry, no checkout), Shopper flow, accepted, _addSystemNotices, _card, _catalogRefreshTimer, _category, _channel (+46 more)

### Community 9 - "Export Skill Helpers"
Cohesion: 0.05
Nodes (24): add_common(), argv(), check_layer_links(), clear_generated(), cli(), cycles_device(), _default(), emit() (+16 more)

### Community 10 - "Skeletons & Stateless Widgets"
Cohesion: 0.04
Nodes (47): _ArtworkBackgroundTools, _ArtworkFitSlider, _ArtworkPicker, _AccountCard, CartScreen, _DesignerSection, _DesignReviews, _DetailBadge (+39 more)

### Community 11 - "Hoodie & Crop Top Builders"
Cohesion: 0.07
Nodes (29): ease(), girth(), spread(), to_skin(), wanted(), add(), arm_folds(), box() (+21 more)

### Community 12 - "Flutter Test Imports"
Cohesion: 0.06
Nodes (22): _BrandRepository, calls, _FlakyBrandRepository, loadBrandProfile, loadPublishedDesigns, main, main, main (+14 more)

### Community 13 - "Admin Dashboard Pages"
Cohesion: 0.05
Nodes (32): Admin dashboard page (dashboard.html), Applications section, Permanent removal confirmation, Design Overview section (pending, approved, declined), Designers section, Feedback section (design reviews and app feedback), Review queue notification panel, Overview section (stats and charts) (+24 more)

### Community 14 - "Session & Auth State"
Cohesion: 0.04
Nodes (42): GuestIdentity, _authSubscription, body, _brand, chooseGoogleRole, dispose, _disposed, ensureGuestIdentity (+34 more)

### Community 15 - "Background Removal Dialog"
Cohesion: 0.04
Nodes (42): BackgroundRemoval, artwork, _ArtworkBackgroundDialog, _ArtworkBackgroundDialogState, build, _buildPreview, _busy, _change (+34 more)

### Community 16 - "Mannequin Builder"
Cohesion: 0.09
Nodes (27): add_mesh(), apply_modifier(), arm(), arm_part(), assemble(), blend(), coords(), dense() (+19 more)

### Community 17 - "Apple Platform Runners"
Cohesion: 0.06
Nodes (19): app_links, Cocoa, file_selector_macos, Flutter, flutter_local_notifications, FlutterMacOS, Foundation, AppDelegate (+11 more)

### Community 18 - "Stateful App Screens"
Cohesion: 0.07
Nodes (36): DesignerStudioScreen, _DesignerStudioScreenState, FeedbackScreen, _FeedbackScreenState, FitProfileScreen, _FitProfileScreenState, GoogleRoleSetupScreen, _GoogleRoleSetupScreenState (+28 more)

### Community 19 - "UV & Retopology Tools"
Cohesion: 0.08
Nodes (23): _apply_all(), _ctx(), run(), keep_selection(), object_mode(), objects(), select_only(), _islands() (+15 more)

### Community 20 - "Closet Store & Cart"
Cohesion: 0.05
Nodes (32): addToCart, brandProfile, _brands, cartCount, CartItem, _cartItems, _catalogError, clearCart (+24 more)

### Community 21 - "Shared Closet Widgets"
Cohesion: 0.06
Nodes (30): background, BrandTag, CartCountButton, ClosetLogo, createState, error, ErrorState, errorTitle (+22 more)

### Community 22 - "Try-on Android WebView"
Cohesion: 0.06
Nodes (29): backAdjustment, backArtworkBytes, backArtworkMimeType, build, _controller, createPreviewUrl, createState, didUpdateWidget (+21 more)

### Community 23 - "Blender Runner Script"
Cohesion: 0.11
Nodes (17): argument_parser(), catalog(), convert_rest_paths(), convert(), find_blender(), _forward(), is_wsl(), main() (+9 more)

### Community 24 - "Unity AR MVP"
Cohesion: 0.09
Nodes (5): BodyTrackingManager, GarmentModel, UiManager, AR Foundation / ARCore XR Plugin, Unity AR Clothing Try-On MVP

### Community 25 - "Blender Core Helpers"
Cohesion: 0.06
Nodes (15): add_common(), cycles_device(), enum_ids(), frame_numbers(), import_asset(), keep_selection(), keep_settings(), layer_materials() (+7 more)

### Community 26 - "Android Release CI"
Cohesion: 0.06
Nodes (32): concurrency, cancel-in-progress, group, ANDROID_KEY_ALIAS, ANDROID_KEY_PASSWORD, ANDROID_KEYSTORE_BASE64, ANDROID_STORE_PASSWORD, GH_TOKEN (+24 more)

### Community 27 - "Linux Desktop Runner"
Cohesion: 0.08
Nodes (13): fl_register_plugins(), main(), my_application_activate(), my_application_class_init(), my_application_dispose(), my_application_init(), my_application_local_command_line(), my_application_new() (+5 more)

### Community 28 - "Mesh QA Tools"
Cohesion: 0.09
Nodes (14): object_mode(), objects(), r(), _feeds(), _islands(), _material_issues(), _mesh_world(), _point_in_tri() (+6 more)

### Community 29 - "Account Security Schema"
Cohesion: 0.13
Nodes (21): closetx_create_profile_after_signup, public.create_closetx_profile(), public.guard_designer_verification(), public.set_initial_google_role(), designer_application_notifications_owner_created_idx, profiles_notify_designer_application_decision, public.designer_application_notifications, public.notify_designer_application_decision() (+13 more)

### Community 30 - "App Shell & Navigation"
Cohesion: 0.07
Nodes (20): _browsing, build, child, ClosetShell, _ClosetShellState, ClosetXApp, _ClosetXAppState, createState (+12 more)

### Community 31 - "Garment Fit Helpers"
Cohesion: 0.11
Nodes (10): column(), extent(), ring(), export(), match_shoulder_weights(), repair(), smooth(), spread_lining() (+2 more)

### Community 32 - "Web Deploy CI"
Cohesion: 0.07
Nodes (29): cancel-in-progress, group, concurrency, if, name, runs-on, steps, SUPABASE_ANON_KEY (+21 more)

### Community 33 - "Brand Profile Screen"
Cohesion: 0.07
Nodes (23): Brand, brand, BrandHeaderTitle, brandId, BrandProfileScreen, _BrandProfileScreenState, createState, _DesignerByline (+15 more)

### Community 34 - "Flutter Dependencies"
Cohesion: 0.07
Nodes (28): dependencies, cupertino_icons, flutter, flutter_local_notifications, http, image_picker, package_info_plus, permission_handler (+20 more)

### Community 35 - "Brand Follows & Guest Chat Schema"
Cohesion: 0.12
Nodes (21): conversations_guest_idx, public.brand_follows, public.get_brand_follower_count(), public.guest_load_messages(), public.guest_open_conversation(), public.guest_send_message(), public.guest_delete_conversation(), public.guest_list_conversations() (+13 more)

### Community 36 - "Clothing Skill Helpers"
Cohesion: 0.07
Nodes (12): add_common(), cycles_device(), enum_ids(), import_asset(), keep_settings(), layer_materials(), mesh_tris(), node() (+4 more)

### Community 37 - "Login & Upload Tests"
Cohesion: 0.07
Nodes (18): continued, email, error, failedLogin, failure, isRed, logIn, loginButton (+10 more)

### Community 38 - "Polo Builder"
Cohesion: 0.10
Nodes (15): add(), bake(), chart(), face(), follow(), front(), groove(), holes() (+7 more)

### Community 39 - "Asset Export Tool"
Cohesion: 0.11
Nodes (13): keep_selection(), object_mode(), objects(), revealed(), select_only(), _animated(), _coerce(), _export() (+5 more)

### Community 40 - "Garment Checker"
Cohesion: 0.14
Nodes (6): Garment, moved(), main(), read_hem_follow(), clear_skin(), ease_out()

### Community 41 - "Notification & Reset Functions"
Cohesion: 0.12
Nodes (12): Migrations required before a release, Access token hook (manual account block), conversations_purge_deleted_by_both, public.purge_conversation_deleted_by_both(), public.closetx_access_token_hook(), public.revoke_user_sessions(), public.record_login_failure(), designer_application_notifications_dedupe_idx (+4 more)

### Community 42 - "Try-on Web Iframe Bridge"
Cohesion: 0.08
Nodes (19): backAdjustment, backArtworkBytes, backArtworkMimeType, blob, build, createPreviewUrl, createState, didUpdateWidget (+11 more)

### Community 43 - "State Scopes & Product Tests"
Cohesion: 0.10
Nodes (19): Repo map, UserProfile, Garment, ClosetStore, ClosetStoreScope, SessionScope, SessionStore, Google sign-in redirect (+11 more)

### Community 44 - "Network Retry & Tests"
Cohesion: 0.09
Nodes (12): action, connectionMessage, delays, friendlyNetworkError, isTransientNetworkError, _networkText, timeout, main (+4 more)

### Community 45 - "Clothing Garment Tool"
Cohesion: 0.12
Nodes (12): frame_numbers(), keep_selection(), object_mode(), select_only(), _drape(), _hide_body(), penetration(), _region() (+4 more)

### Community 46 - "Five Edge Functions"
Cohesion: 0.13
Nodes (10): Admin moderation flow, Designer application flow, Five Supabase Edge Functions, Five Edge Functions (diagram), corsHeaders, corsHeaders, corsHeaders, corsHeaders (+2 more)

### Community 47 - "Dress Builder"
Cohesion: 0.12
Nodes (11): around(), cut_armholes(), draw_in(), flare(), flatten_creases(), girth(), in_row(), is_lining() (+3 more)

### Community 48 - "Core Profiles & Brands Schema"
Cohesion: 0.16
Nodes (15): brands_name_unique, brands_set_updated_at, closetx_create_profile_after_signup, designs_set_updated_at, profiles_set_updated_at, public.brands, public.create_closetx_profile(), public.is_closetx_designer() (+7 more)

### Community 49 - "Sizing & App Config"
Cohesion: 0.10
Nodes (12): initialize, initializeSupabase, main, _addDifference, fitMatchPercent, _guestProfileKey, loadFitProfile, recommendSize (+4 more)

### Community 50 - "Fit Profile Editor"
Cohesion: 0.11
Nodes (17): FitProfile, build, _chestController, _controller, createState, dispose, FitProfileEditorSheet, _FitProfileEditorSheetState (+9 more)

### Community 51 - "Legacy Core Schema"
Cohesion: 0.14
Nodes (13): design_comments_set_updated_at, designer_profiles_guard_verification, designer_profiles_set_updated_at, designs_guard_review_status, designs_notify_designer_of_review, designs_set_updated_at, profiles_set_updated_at, public.guard_design_review_status() (+5 more)

### Community 52 - "Data Shape & Messaging Schema"
Cohesion: 0.19
Nodes (18): Data shape (tables and buckets), Postgres + RLS (17 tables, 45 migrations), Storage: design-images and avatars buckets, Shopper and designer accounts, avatars storage bucket (2 MB), design-images storage bucket (10 MB), public.login_ip_attempts, conversations_designer_idx (+10 more)

### Community 53 - "README Setup & Operations"
Cohesion: 0.13
Nodes (18): ClosetX README, closetx_admin app metadata claim, Admin dashboard setup, Latest-APK installer, App update notifications, Artwork upload and print boxes, Designer application decision email, Design removal (+10 more)

### Community 54 - "App Update Service"
Cohesion: 0.12
Nodes (12): AppUpdateService, checkAndNotify, initialize, isNewer, _lastNotifiedTagKey, latestNewerVersion, _latestReleaseApi, _notificationId (+4 more)

### Community 55 - "Try-on Preview Script"
Cohesion: 0.13
Nodes (10): dashboardDirectory, sourceDirectory, artwork(), chrome, [model, out, override], problems, profile, server (+2 more)

### Community 56 - "Try-on View Tests"
Cohesion: 0.14
Nodes (5): _TryOnViewState, _TryOnViewState, garment, main, main

### Community 57 - "Try-on Params & Print Fit"
Cohesion: 0.12
Nodes (11): PrintFitAdjustment, autoRotate, backAdjustment, frontAdjustment, modelFileName, patternMode, size, tryOnDesignMessage (+3 more)

### Community 58 - "Try-on Screen"
Cohesion: 0.13
Nodes (11): DesignImage, backArtwork, build, createState, frontArtwork, garment, initialMode, _mode (+3 more)

### Community 59 - "Nine Garment Models & Gowns"
Cohesion: 0.29
Nodes (12): Try-on runtime (nine models, 16 bones, 15 degree hem limit), Slim Gowns and Flared Gowns categories, 3D view and camera try-on, button_down_polo.glb garment model, crop_top_women.glb garment model, dress.glb garment model, dress_sleeveless.glb garment model, GARMENTS print boxes and zones (+4 more)

### Community 60 - "Artwork Tests"
Cohesion: 0.13
Nodes (7): isVisible, _kept, left, main, _shows, top, main

### Community 61 - "Try-on Design & Pose Input"
Cohesion: 0.16
Nodes (10): Try-on page query parameters, adjustmentFromParams(), applyDesign(), applyDesignColors(), applyPose(), filtered() One Euro filter, holdOrHide(), loadPrint() (+2 more)

### Community 62 - "Notification Tests"
Cohesion: 0.15
Nodes (10): ClosetXRepository, DesignerNotification, _FakeRepository, failWrites, _FakeRepository, loadDesignerNotifications, main, markAllDesignerNotificationsRead (+2 more)

### Community 63 - "Blender Core Docs"
Cohesion: 0.15
Nodes (14): bpy migration from 4.x to 5.3, Blender 5.3.1 corrective release, 5.3.0 Image Texture color-space difference, Removed and renamed API, Slotted and layered actions, Standalone bpy patterns, Operator context override, Evaluated mesh pattern (+6 more)

### Community 64 - "Export Skill Docs"
Cohesion: 0.18
Nodes (14): Godot and web export (glTF 2.0), glTF basics, Godot import hints, Web compression and size budgets, Unity export notes, Unity Humanoid rig, URP and HDRP mask maps, Unreal Engine export notes (+6 more)

### Community 65 - "Artwork Colour Matching"
Cohesion: 0.14
Nodes (12): blue, buckets, _ColorBucket, count, dominant, dominantArtworkColor, dominantColorFromRgba, dominantColorFromRgbaImages (+4 more)

### Community 66 - "Win32 Window Lifecycle"
Cohesion: 0.18
Nodes (5): Win32Window::GetClientArea(), Win32Window::Show(), EnableNonClientDpiScaling, Scale(), Win32Window::Win32Window()

### Community 67 - "Windows Console Utils"
Cohesion: 0.18
Nodes (4): wWinMain(), CreateAndAttachConsole(), GetCommandLineArguments(), Utf8FromUtf16()

### Community 68 - "Try-on Entry Points"
Cohesion: 0.14
Nodes (13): build, _openTryOn, _previewInCamera, _upload, build, _addToBag, build, _openTryOn (+5 more)

### Community 69 - "Win32 Window Creation"
Cohesion: 0.19
Nodes (7): FlutterWindow::OnCreate(), Win32Window::Destroy(), Win32Window::OnCreate(), Win32Window, child_content_, quit_on_close_, window_handle_

### Community 70 - "Asset QA Helpers"
Cohesion: 0.15
Nodes (5): enum_ids(), import_asset(), layer_materials(), node(), revealed()

### Community 71 - "Blender QA & Clothing Docs"
Cohesion: 0.18
Nodes (12): Blender asset QA skill, Mesh defect priorities, QA profiles (game, render, print, roblox), Blender clothing skill, Fitted garment shell, Clothing penetration check in motion, Blender tool routing, Roblox asset handoff (+4 more)

### Community 72 - "Clothing Script Output"
Cohesion: 0.15
Nodes (6): argv(), cli(), _default(), emit(), parser(), SkillParser

### Community 73 - "Clothing Layer Tracking"
Cohesion: 0.15
Nodes (7): check_layer_links(), clear_generated(), layer_node(), output_socket(), owns(), remove_layer(), tag()

### Community 74 - "Blender Core Script Output"
Cohesion: 0.15
Nodes (6): argv(), cli(), _default(), emit(), parser(), SkillParser

### Community 75 - "Blender Core Layer Tracking"
Cohesion: 0.15
Nodes (7): check_layer_links(), clear_generated(), layer_node(), output_socket(), owns(), remove_layer(), tag()

### Community 76 - "Retopology Helpers"
Cohesion: 0.15
Nodes (5): enum_ids(), frame_numbers(), mesh_tris(), node(), revealed()

### Community 77 - "Login & Dashboard Node Tests"
Cohesion: 0.19
Nodes (6): page, source, forgot(), handlers, logIn(), post()

### Community 78 - "Camera Start & Render Loop"
Cohesion: 0.17
Nodes (11): ClosetX Try-On Page (web/tryon/index.html), applyGarmentMorphs(), createLandmarker(), MediaPipe Pose Landmarker (tasks-vision 1.0.1, loaded from jsDelivr), openCamera(), pose_landmarker_lite.task (loaded from Google storage), Render loop, showSide() (+3 more)

### Community 79 - "Pose Solver & Hem Limit"
Cohesion: 0.18
Nodes (8): aimBone(), followHem(), loadGarmentModel(), resize(), rig (rest-pose skeleton measurements), setWorldRotation(), solve() pose retargeting solver, three.js 0.186.1 (loaded from jsDelivr)

### Community 80 - "Supabase Config"
Cohesion: 0.17
Nodes (9): _anonKey, avatarsBucket, closetxWebUrl, designImagesBucket, initialize, initializeSupabase, isSupabaseConfigured, _projectUrl (+1 more)

### Community 81 - "Shirt Mockup Fixture"
Cohesion: 0.17
Nodes (11): ArtworkRaster, art, blackShirtOnGrid, blankArt, fill, mockupFabric, pump, raster (+3 more)

### Community 82 - "Designs & Saves Schema"
Cohesion: 0.26
Nodes (9): designs_designer_idx, designs_published_created_idx, public.designs, public.get_design_save_counts(), public.saved_designs, saved_designs_shopper_idx, public.get_published_design_save_counts(), public.notify_designer_of_saved_design() (+1 more)

### Community 84 - "App Theme & Styling"
Cohesion: 0.18
Nodes (10): accent, brandX, buildClosetTheme, headingStyle, ink, line, muted, paper (+2 more)

### Community 85 - "Web PWA Manifest"
Cohesion: 0.18
Nodes (10): background_color, description, display, icons, name, orientation, prefer_related_applications, short_name (+2 more)

### Community 86 - "Garment Rig Rules"
Cohesion: 0.29
Nodes (10): 3D try-on garment rules, ClosetX garment skill, What the try-on page needs from a model, Second UV set in metres for fabric, 16-bone garment rig, Garment rig: 16 bones, shape keys, Body_Occluder, Body_Occluder depth-only body, setGarmentSize() (+2 more)

### Community 87 - "Windows Flutter Window"
Cohesion: 0.20
Nodes (5): FlutterWindow::OnDestroy(), FlutterWindow, flutter_controller_, project_, Win32Window::OnDestroy()

### Community 88 - "Admin Workflow Schema"
Cohesion: 0.24
Nodes (9): _signUp, Sign-up email confirmation (Gmail SMTP), designs_protect_closetx_review, profiles_protect_closetx_review_fields, public.create_closetx_profile(), public.feedback, public.is_closetx_designer(), public.protect_closetx_design_review() (+1 more)

### Community 90 - "Print Bounds & Hem Tests"
Cohesion: 0.24
Nodes (7): Fabric pattern for dresses and gowns, angleTo(), context, page, rotateTowards(), slerp(), fabricTile()

### Community 91 - "Local Web Server"
Cohesion: 0.24
Nodes (7): MIME_TYPES, NO_CACHE, port, resolveFile(), ROOT, sendFile(), server

### Community 93 - "Blender Environment Report"
Cohesion: 0.28
Nodes (3): r(), _gpu(), run()

### Community 94 - "Try-on Messages & Model Choice"
Cohesion: 0.25
Nodes (9): Try-on parameter flow (postMessage), Garment install workflow, modelFileNameFor, $FLUTTER_BASE_HREF placeholder, flutter_bootstrap.js, manifest.json (PWA manifest), Flutter web host page (web/index.html), closetx:design postMessage (live preview) (+1 more)

### Community 96 - "System Notifications"
Cohesion: 0.22
Nodes (5): inactivityWindow, lastActiveKey, sync, SystemNotifications, updateNotifiedKey

### Community 97 - "Asset QA Layer Tracking"
Cohesion: 0.22
Nodes (5): check_layer_links(), clear_generated(), output_socket(), owns(), remove_layer()

### Community 98 - "Retopology Layer Tracking"
Cohesion: 0.22
Nodes (5): check_layer_links(), clear_generated(), output_socket(), owns(), remove_layer()

### Community 99 - "Win32 Window Class"
Cohesion: 0.22
Nodes (3): WindowClassRegistrar, class_registered_, instance_

### Community 100 - "Agent & Project Rules"
Cohesion: 0.33
Nodes (6): ClosetX Agent Guide, Design lifecycle flow, Hard rules, Project rules (CLAUDE.md), Ask-first rule, Capstone manuscript rules

### Community 101 - "System Diagram v1.3.0"
Cohesion: 0.48
Nodes (7): ClosetX system diagram for v1.3.0 (source page), ClosetX app (Flutter, Android and web), Admin dashboard 1.2.10, Guests, Outside services (EmailJS, jsDelivr, Google, Vercel, GitHub Releases), ClosetX system diagram v1.3.0 (PNG), ClosetX system diagram v1.3.0 (SVG)

### Community 102 - "Asset QA Script Output"
Cohesion: 0.29
Nodes (4): argv(), cli(), _default(), emit()

### Community 103 - "Retopology Script Output"
Cohesion: 0.29
Nodes (4): argv(), cli(), _default(), emit()

### Community 104 - "Review Names & Stats Schema"
Cohesion: 0.33
Nodes (3): design_reviews_set_author_name, public.set_design_review_author_name(), public.get_published_design_stats()

### Community 105 - "Dart Lint Config"
Cohesion: 0.33
Nodes (5): analyzer, exclude, include, linter, rules

### Community 108 - "Avatar Move Script"
Cohesion: 0.33
Nodes (3): apply, headers, { SUPABASE_URL: url }

### Community 109 - "Own Photo URL Guards"
Cohesion: 0.47
Nodes (4): brands_protect_logo_url, profiles_protect_avatar_url, public.protect_brand_logo_url(), public.protect_profile_avatar_url()

### Community 111 - "Asset QA Agent Config"
Cohesion: 0.40
Nodes (4): interface, default_prompt, display_name, short_description

### Community 112 - "Clothing Agent Config"
Cohesion: 0.40
Nodes (4): interface, default_prompt, display_name, short_description

### Community 113 - "Blender Core Agent Config"
Cohesion: 0.40
Nodes (4): interface, default_prompt, display_name, short_description

### Community 114 - "Export Agent Config"
Cohesion: 0.40
Nodes (4): interface, default_prompt, display_name, short_description

### Community 115 - "Retopology Agent Config"
Cohesion: 0.40
Nodes (4): interface, default_prompt, display_name, short_description

### Community 116 - "Privacy Policy"
Cohesion: 0.40
Nodes (4): ClosetX Privacy Policy, Collected data, Guest chat token, Services used

### Community 117 - "Print Projection Shader"
Cohesion: 0.40
Nodes (4): applyPrintTexture(), fitRect(), printUniforms (shader uniforms), shirtMaterial (print-projecting shader material)

### Community 122 - "Design Reviews Schema"
Cohesion: 0.83
Nodes (3): design_reviews_design_idx, design_reviews_set_updated_at, public.design_reviews

### Community 123 - "Win32 Point"
Cohesion: 0.50
Nodes (3): Point, x, y

### Community 124 - "Win32 Size"
Cohesion: 0.50
Nodes (3): Size, height, width

## Knowledge Gaps
- **1101 isolated node(s):** `dart_entrypoint_arguments`, `parent_instance`, `class_registered_`, `instance_`, `flutter_controller_` (+1096 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 1737 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **59 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `Garment install workflow` connect `Try-on Messages & Model Choice` to `Admin Dashboard Logic`, `Garment Rig Rules`, `Try-on Preview Script`, `Nine Garment Models & Gowns`, `Garment Fit Helpers`?**
  _High betweenness centrality (0.183) - this node is a cross-community bridge._
- **What connects `dart_entrypoint_arguments`, `parent_instance`, `class_registered_` to the rest of the system?**
  _1101 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `Account Screens UI` be split into smaller, more focused modules?**
  _Cohesion score 0.010869565217391304 - nodes in this community are weakly interconnected._
- **Why does `modelFileNameFor` connect `Try-on Messages & Model Choice` to `Garment Data Model`, `Nine Garment Models & Gowns`?**
  _High betweenness centrality (0.174) - this node is a cross-community bridge._
- **Should `Account & Messaging Models` be split into smaller, more focused modules?**
  _Cohesion score 0.021052631578947368 - nodes in this community are weakly interconnected._
- **Why does `ClosetX Agent Guide` connect `Agent & Project Rules` to `Discover & Notifications`, `Notification & Reset Functions`, `State Scopes & Product Tests`, `Five Edge Functions`, `Data Shape & Messaging Schema`, `README Setup & Operations`, `Try-on Messages & Model Choice`, `Notification Tests`?**
  _High betweenness centrality (0.101) - this node is a cross-community bridge._
- **Should `Garment Data Model` be split into smaller, more focused modules?**
  _Cohesion score 0.02631578947368421 - nodes in this community are weakly interconnected._