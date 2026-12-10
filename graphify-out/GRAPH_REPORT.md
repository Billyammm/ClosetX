# Graph Report - Updated ClosetX NEW  (2026-12-10)

## Corpus Check
- 123 files · ~69,236 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 65 file(s) not represented in the graph (top: (none) 18, .xcconfig 8, .plist 7)
- WARNING: 65 of 188 files seen (35%) have no supported extractor and are missing from this graph entirely. It may look complete while representing only part of the codebase.

## Summary
- 1633 nodes · 2304 edges · 93 communities (67 shown, 26 thin omitted)
- Extraction: 97% EXTRACTED · 2% INFERRED · 0% AMBIGUOUS · INFERRED: 56 edges (avg confidence: 0.83)
- Token cost: 254,264 input · 0 output

## Community Hubs (Navigation)
- Account Screens UI
- Account & Messaging Models
- Supabase Repository
- Closet Shopping Screens
- Admin Dashboard Logic
- Garment Data Model
- Community Designs Catalog
- App Theme & Styling
- Apple Platform Runners
- Try-on Native Preview Stub
- Unity AR MVP
- Session & Auth State
- Closet Store & Cart
- Android Release CI
- Linux Desktop Runner
- Web Deploy CI
- Messaging Screens
- Flutter Dependencies
- Admin Edge Functions
- System Overview Diagram
- State Scopes & Tests
- Shared Closet Widgets
- Try-on Web Iframe Bridge
- Win32 Window Lifecycle
- Account Screen Widgets
- Profile & Cart Sections
- Windows Flutter Window
- Fit Profile Editor
- Signup & Review Triggers
- Admin Shell & PR Template
- App Shell & Navigation
- App Update Service
- Core Schema & Admin Guards
- Dev Server & Try-on Prep
- Brands & Designs Schema
- Agent Guide Flows
- Admin Login & Reset
- Admin Dashboard Sections
- Architecture Overview Docs
- Windows Console Utils
- Try-on Params & Print Fit
- Win32 Window Creation
- Sizing Recommendation
- Try-on Screen
- Garment Model Loading
- Camera Pose Tracking
- Supabase Config
- Account Security Schema
- Sizing & Messaging Schema
- Try-on Docs & Color Matching
- Admin Workflow Schema
- Web PWA Manifest
- Try-on Entry Points
- Win32 Message Handling
- Windows Plugin Registry
- Print Projection Shader
- App Startup
- Release & Deploy Docs
- Designer Notifications Schema
- Admin Charts
- Dart Lint Config
- Artwork Color Sampling
- Widget Smoke Test
- Pose Retargeting Solver
- Garment Size Morphs
- Camera Startup & Status
- Try-on Page Shell
- Design Reviews Schema
- Win32 Point
- Win32 Size
- Admin Vercel Config
- Android Main Activity
- Search Screen
- Designer Notifications Button
- Local Edit Card
- Vercel Headers

## God Nodes (most connected - your core abstractions)
1. `public.profiles` - 27 edges
2. `Win32Window` - 27 edges
3. `public.designs` - 20 edges
4. `Admin Dashboard Page (dashboard.html)` - 15 edges
5. `loadDashboard()` - 14 edges
6. `dependencies` - 14 edges
7. `loadGarmentModel()` - 14 edges
8. `Supabase Backend` - 14 edges
9. `renderNotifications()` - 13 edges
10. `BodyTrackingManager` - 13 edges

## Surprising Connections (you probably didn't know these)
- `Recalculate All Shirt Colors action` --semantically_similar_to--> `Automatic Shirt Colour Matching from Artwork`  [INFERRED] [semantically similar]
  admin-dashboard/dashboard.html → README.md
- `Admin Dashboard (separate deployment)` --references--> `Admin Dashboard Page (dashboard.html)`  [INFERRED]
  ClosetX-Architecture-Graph.html → admin-dashboard/dashboard.html
- `Unity AR MVP (not wired)` --references--> `Unity AR Clothing Try-On MVP`  [INFERRED]
  ClosetX-Architecture-Graph.html → unity-mvp/README.md
- `_MockSessionStore` --inherits--> `SessionStore`  [EXTRACTED]
  test/product_detail_test.dart → lib/state/session_store.dart
- `PR Safety Checklist (no credentials, redirect URLs, VERSION bump)` --references--> `Admin Dashboard Versioning (VERSION, semver tags)`  [INFERRED]
  .github/pull_request_template.md → README.md

## Import Cycles
- None detected.

## Hyperedges (group relationships)
- **Camera try-on pose tracking pipeline** — web_tryon_index_trackpose, web_tryon_index_applypose, web_tryon_index_filtered, web_tryon_index_solve, web_tryon_index_easepose, web_tryon_index_holdorhide [EXTRACTED 1.00]
- **Design application flow (print + color + size)** — web_tryon_index_applydesign, web_tryon_index_loadprint, web_tryon_index_applydesigncolors, web_tryon_index_setgarmentsize, web_tryon_index_sampleartworkcolor [EXTRACTED 1.00]
- **Hiding garment outside the wearer's body** — web_tryon_index_updatemask, web_tryon_index_body_occluder, web_tryon_index_printuniforms, web_tryon_index_shirtmaterial [INFERRED 0.85]
- **Admin dashboard sign-in flow** — admin_dashboard_index_loading_splash, admin_dashboard_login_login_page, admin_dashboard_js_auth, readme_closetx_admin_claim, admin_dashboard_dashboard_dashboard_page [INFERRED 0.85]
- **Try-on runtime stack** — readme_tryon_page, readme_threejs, readme_mediapipe_pose, readme_shirt_glb, agent_guide_tryon_view_bridge [EXTRACTED 1.00]
- **Admin moderation Edge Functions** — readme_admin_remove_designer, readme_admin_remove_design, readme_review_designer_application, agent_guide_is_closetx_admin [INFERRED 0.85]
- **Users -> ClosetX app -> Supabase primary path** — closetx_system_graph_shoppers, closetx_system_graph_designers, closetx_system_graph_closetx_app, closetx_system_graph_supabase [EXTRACTED 1.00]
- **Try-on flow (artwork + GLB to 3D/camera)** — closetx_system_graph_supabase, closetx_system_graph_tryon_runtime, closetx_system_graph_3d_view, closetx_system_graph_camera_tryon, closetx_system_graph_closetx_app [INFERRED 0.85]
- **Supabase backend services** — closetx_system_graph_auth_security, closetx_system_graph_postgres_rls, closetx_system_graph_storage, closetx_system_graph_realtime_rpc_functions [EXTRACTED 1.00]
- **Users to app to Supabase flow** — closetx_system_graph_shoppers, closetx_system_graph_designers, closetx_system_graph_closetx_app, closetx_system_graph_supabase [EXTRACTED 1.00]
- **Supabase backend modules** — closetx_system_graph_auth_security, closetx_system_graph_postgres_rls, closetx_system_graph_storage, closetx_system_graph_realtime_rpc_functions, closetx_system_graph_data_tables [EXTRACTED 1.00]
- **Try-on asset delivery** — closetx_system_graph_closetx_app, closetx_system_graph_supabase, closetx_system_graph_try_on_runtime [INFERRED 0.85]

## Communities (93 total, 26 thin omitted)

### Community 0 - "Account Screens UI"
Cohesion: 0.01
Nodes (133): _adjustedSide, _applyPreset, _back, _backAdjustment, _backPreviewUrl, _bioController, bytes, _category (+125 more)

### Community 1 - "Account & Messaging Models"
Cohesion: 0.03
Nodes (68): AccountRole, answer, answeredAt, authorName, bio, ChatMessage, chestCm, contact (+60 more)

### Community 2 - "Supabase Repository"
Cohesion: 0.03
Nodes (65): answerDesignQuestion, _averageRating, back, backPrintAdjustment, _brandColumns, bytes, category, _colorFromHex (+57 more)

### Community 3 - "Closet Shopping Screens"
Cohesion: 0.03
Nodes (57): _askPublicQuestion, _category, _confirmSignOut, _contactController, createState, designId, didChangeDependencies, _displayLabel (+49 more)

### Community 4 - "Admin Dashboard Logic"
Cohesion: 0.10
Nodes (61): accountNotifications, allDesigners, allDesignReviews, allDesigns, allFeedback, appendStarRating(), applyCurrentSearch(), artworkImageUrl() (+53 more)

### Community 5 - "Garment Data Model"
Cohesion: 0.03
Nodes (59): authorName, availableGarmentModels, backImageUrl, backPrintAdjustment, category, chest, color, comment (+51 more)

### Community 6 - "Community Designs Catalog"
Cohesion: 0.04
Nodes (40): _catalogRefreshTimer, _category, _channel, CommunityDesignsScreen, _CommunityDesignsScreenState, createState, _designChangesChannel, designerId (+32 more)

### Community 7 - "App Theme & Styling"
Cohesion: 0.05
Nodes (29): accent, brandX, buildClosetTheme, headingStyle, ink, line, muted, paper (+21 more)

### Community 8 - "Apple Platform Runners"
Cohesion: 0.06
Nodes (19): app_links, Cocoa, file_selector_macos, Flutter, flutter_local_notifications, FlutterMacOS, Foundation, AppDelegate (+11 more)

### Community 9 - "Try-on Native Preview Stub"
Cohesion: 0.05
Nodes (29): backAdjustment, backArtworkBytes, backArtworkMimeType, build, _controller, createPreviewUrl, createState, didUpdateWidget (+21 more)

### Community 10 - "Unity AR MVP"
Cohesion: 0.08
Nodes (7): Unity AR MVP (not wired), MediaPipe Pose Landmarker, BodyTrackingManager, GarmentModel, UiManager, AR Foundation / ARCore XR Plugin, Unity AR Clothing Try-On MVP

### Community 11 - "Session & Auth State"
Cohesion: 0.06
Nodes (32): ClosetXRepository, Brand, UserProfile, adminLocked, _authSubscription, body, _brand, chooseGoogleRole (+24 more)

### Community 12 - "Closet Store & Cart"
Cohesion: 0.06
Nodes (24): addToCart, cartCount, CartItem, _cartItems, _catalogError, clearCart, copyWith, garment (+16 more)

### Community 13 - "Android Release CI"
Cohesion: 0.06
Nodes (31): concurrency, cancel-in-progress, group, ANDROID_KEY_ALIAS, ANDROID_KEY_PASSWORD, ANDROID_KEYSTORE_BASE64, ANDROID_STORE_PASSWORD, GH_TOKEN (+23 more)

### Community 14 - "Linux Desktop Runner"
Cohesion: 0.08
Nodes (13): fl_register_plugins(), main(), my_application_activate(), my_application_class_init(), my_application_dispose(), my_application_init(), my_application_local_command_line(), my_application_new() (+5 more)

### Community 15 - "Web Deploy CI"
Cohesion: 0.07
Nodes (29): cancel-in-progress, group, concurrency, if, name, runs-on, steps, SUPABASE_ANON_KEY (+21 more)

### Community 16 - "Messaging Screens"
Cohesion: 0.08
Nodes (26): Conversation, _answer, ChatThreadScreen, _ChatThreadScreenState, _controller, conversation, conversationId, _ConversationList (+18 more)

### Community 17 - "Flutter Dependencies"
Cohesion: 0.07
Nodes (28): dependencies, cupertino_icons, flutter, flutter_local_notifications, http, image_picker, package_info_plus, permission_handler (+20 more)

### Community 18 - "Admin Edge Functions"
Cohesion: 0.07
Nodes (8): corsHeaders, corsHeaders, corsHeaders, corsHeaders, corsHeaders, corsHeaders, corsHeaders, corsHeaders

### Community 19 - "System Overview Diagram"
Cohesion: 0.15
Nodes (27): ClosetX System Overview Diagram, 3D Viewer (GLB shirt + front/back art), Admin Dashboard (HTML/JS), Administrators, Auth & Security, Camera try-on (body tracking), Camera Try-on (body tracking + overlay), ClosetStore (+19 more)

### Community 20 - "State Scopes & Tests"
Cohesion: 0.09
Nodes (16): ClosetStore, ClosetStoreScope, SessionScope, SessionStore, main, store, ensureProfileLoaded, isShopper (+8 more)

### Community 21 - "Shared Closet Widgets"
Cohesion: 0.08
Nodes (22): background, build, CartCountButton, ClosetLogo, EmptyState, FashionImage, garment, GarmentCard (+14 more)

### Community 22 - "Try-on Web Iframe Bridge"
Cohesion: 0.08
Nodes (19): backAdjustment, backArtworkBytes, backArtworkMimeType, blob, build, createPreviewUrl, createState, didUpdateWidget (+11 more)

### Community 23 - "Win32 Window Lifecycle"
Cohesion: 0.11
Nodes (8): Win32Window::Destroy(), Win32Window::Show(), EnableNonClientDpiScaling, Scale(), Win32Window::Win32Window(), WindowClassRegistrar, class_registered_, instance_

### Community 24 - "Account Screen Widgets"
Cohesion: 0.12
Nodes (20): BrandEditorScreen, _BrandEditorScreenState, DesignerStudioScreen, _DesignerStudioScreenState, FeedbackScreen, _FeedbackScreenState, FitProfileScreen, _FitProfileScreenState (+12 more)

### Community 25 - "Profile & Cart Sections"
Cohesion: 0.10
Nodes (20): _ArtworkFitSlider, _ArtworkPicker, _AccountCard, CartScreen, _DesignerSection, _DesignReviews, _DetailBadge, _ImpactRow (+12 more)

### Community 26 - "Windows Flutter Window"
Cohesion: 0.11
Nodes (6): FlutterWindow::OnDestroy(), FlutterWindow, flutter_controller_, FlutterWindow::FlutterWindow(), project_, Win32Window::OnDestroy()

### Community 27 - "Fit Profile Editor"
Cohesion: 0.11
Nodes (17): FitProfile, build, _chestController, _controller, createState, dispose, FitProfileEditorSheet, _FitProfileEditorSheetState (+9 more)

### Community 28 - "Signup & Review Triggers"
Cohesion: 0.16
Nodes (12): closetx_create_profile_after_signup, designs_notify_designer_of_review, public.create_closetx_profile(), public.guard_designer_verification(), public.notify_designer_of_review(), closetx_create_profile_after_signup, public.create_closetx_profile(), public.set_initial_google_role() (+4 more)

### Community 29 - "Admin Shell & PR Template"
Cohesion: 0.11
Nodes (8): Pull Request Template, Admin Loading Splash (redirects to login.html), closetxSupabaseReady, Admin Login Form, Admin Login Page (login.html), Choose New Password Form (recovery link), Reset Admin Password Form, Admin Dashboard Versioning (VERSION, semver tags)

### Community 30 - "App Shell & Navigation"
Cohesion: 0.13
Nodes (10): build, ClosetShell, _ClosetShellState, ClosetXApp, _ClosetXAppState, createState, dispose, _selectedIndex (+2 more)

### Community 31 - "App Update Service"
Cohesion: 0.12
Nodes (10): AppUpdateService, checkAndNotify, initialize, _isNewer, _lastNotifiedTagKey, _latestReleaseApi, _notificationId, _notifications (+2 more)

### Community 32 - "Core Schema & Admin Guards"
Cohesion: 0.16
Nodes (11): design_comments_set_updated_at, designer_profiles_guard_verification, designer_profiles_set_updated_at, designs_guard_review_status, designs_set_updated_at, profiles_set_updated_at, public.guard_design_review_status(), public.is_closetx_admin() (+3 more)

### Community 33 - "Dev Server & Try-on Prep"
Cohesion: 0.15
Nodes (9): dashboardDirectory, sourceDirectory, MIME_TYPES, NO_CACHE, port, resolveFile(), ROOT, sendFile() (+1 more)

### Community 34 - "Brands & Designs Schema"
Cohesion: 0.23
Nodes (13): brands_name_unique, brands_set_updated_at, designs_designer_idx, designs_published_created_idx, designs_set_updated_at, profiles_set_updated_at, public.brands, public.designs (+5 more)

### Community 35 - "Agent Guide Flows"
Cohesion: 0.13
Nodes (13): Applications Section, Admin Moderation Flow, ClosetX Agent Guide, Design Lifecycle Flow, Designer Application Approval Flow, profiles.designer_status (pending/approved/rejected), Fitting List (save-for-inquiry cart, no checkout), Conversations and Messages (+5 more)

### Community 36 - "Admin Login & Reset"
Cohesion: 0.14
Nodes (12): backToLoginBtn, forgotPasswordLink, loginForm, passwordUpdateForm, passwordUpdateSection, redirectIfAdminSessionExists(), resetForm, resetSection (+4 more)

### Community 37 - "Admin Dashboard Sections"
Cohesion: 0.18
Nodes (14): Permanent Removal Confirmation Modal, Admin Dashboard Page (dashboard.html), Designers Section, Feedback Section (design reviews + app feedback), Review Queue Notification Panel, Overview Section (stats, status & submissions charts), Shopper Saves Section, Admin Dashboard Setup (+6 more)

### Community 38 - "Architecture Overview Docs"
Cohesion: 0.23
Nodes (14): ClosetStore (lib/state/closet_store.dart), ClosetXRepository (lib/data/closetx_repository.dart), Domain Models (Garment, NewDesign, UserProfile), Repo Map, SessionStore (lib/state/session_store.dart), Admin Dashboard (separate deployment), ClosetX Flutter App (Android/iOS/web), Supabase Backend (Postgres+RLS, Auth, Storage, Realtime, Functions) (+6 more)

### Community 39 - "Windows Console Utils"
Cohesion: 0.18
Nodes (4): wWinMain(), CreateAndAttachConsole(), GetCommandLineArguments(), Utf8FromUtf16()

### Community 40 - "Try-on Params & Print Fit"
Cohesion: 0.14
Nodes (10): PrintFitAdjustment, autoRotate, backAdjustment, frontAdjustment, modelFileName, patternMode, size, tryOnDesignMessage (+2 more)

### Community 41 - "Win32 Window Creation"
Cohesion: 0.18
Nodes (7): FlutterWindow::OnCreate(), Win32Window::GetClientArea(), Win32Window::OnCreate(), Win32Window, child_content_, quit_on_close_, window_handle_

### Community 42 - "Sizing Recommendation"
Cohesion: 0.15
Nodes (9): _addDifference, fitMatchPercent, _guestProfileKey, loadFitProfile, recommendSize, saveFitProfile, size, SizeRecommendation (+1 more)

### Community 43 - "Try-on Screen"
Cohesion: 0.17
Nodes (10): Garment, build, createState, garment, initialMode, _mode, _selectedSize, TryOnScreen (+2 more)

### Community 44 - "Garment Model Loading"
Cohesion: 0.19
Nodes (12): $FLUTTER_BASE_HREF placeholder, flutter_bootstrap.js, manifest.json (PWA manifest), Flutter web host page (web/index.html), closetx:design postMessage (Flutter live preview), crop_top.glb garment model, GARMENTS print panel config, loadGarmentModel() (+4 more)

### Community 45 - "Camera Pose Tracking"
Cohesion: 0.17
Nodes (10): applyPose(), Body_Occluder depth-only mesh, createLandmarker(), filtered() One Euro filter, MediaPipe Pose Landmarker (tasks-vision 1.0.1), One Euro Filter (Casiez et al.), toScreen(), trackPose() (+2 more)

### Community 46 - "Supabase Config"
Cohesion: 0.17
Nodes (8): _anonKey, closetxWebUrl, designImagesBucket, initialize, initializeSupabase, isSupabaseConfigured, _projectUrl, supabaseClient

### Community 47 - "Account Security Schema"
Cohesion: 0.29
Nodes (10): admin_notifications_unresolved_account_idx, password_reset_tokens_user_idx, public.admin_audit_log, public.admin_notifications, public.admin_unlock_account(), public.login_ip_attempts, public.password_reset_requests, public.password_reset_tokens (+2 more)

### Community 48 - "Sizing & Messaging Schema"
Cohesion: 0.30
Nodes (11): conversations_designer_idx, conversations_shopper_idx, design_questions_design_idx, guest_inquiries_designer_idx, messages_conversation_created_idx, messages_sync_conversation, public.conversations, public.design_questions (+3 more)

### Community 49 - "Try-on Docs & Color Matching"
Cohesion: 0.20
Nodes (11): Design Overview Section (pending/approved/declined), Recalculate All Shirt Colors action, crop_top.glb garment model, Try-on Parameter Flow (postMessage), Try-on View Bridge (tryon_view_web.dart / tryon_view_stub.dart), Supabase Database Migrations, Print-fit Size/Offset Adjustments, Automatic Shirt Colour Matching from Artwork (+3 more)

### Community 51 - "Admin Workflow Schema"
Cohesion: 0.27
Nodes (9): public.is_closetx_designer(), public.profiles, designs_protect_closetx_review, profiles_protect_closetx_review_fields, public.create_closetx_profile(), public.feedback, public.is_closetx_designer(), public.protect_closetx_design_review() (+1 more)

### Community 52 - "Web PWA Manifest"
Cohesion: 0.18
Nodes (10): background_color, description, display, icons, name, orientation, prefer_related_applications, short_name (+2 more)

### Community 53 - "Try-on Entry Points"
Cohesion: 0.20
Nodes (9): build, _openTryOn, _upload, _addToBag, build, _openTryOn, build, _garmentCard (+1 more)

### Community 56 - "Print Projection Shader"
Cohesion: 0.28
Nodes (7): adjustmentFromParams(), applyDesign(), applyPrintTexture(), loadPrint(), printTextures state, printUniforms (shader uniforms), shirtMaterial (print-projecting shader material)

### Community 57 - "App Startup"
Cohesion: 0.25
Nodes (3): initialize, initializeSupabase, main

### Community 58 - "Release & Deploy Docs"
Cohesion: 0.32
Nodes (7): Android Release Workflow (v* tag -> signed APK GitHub Release), App Update Notifications (GitHub releases feed), ClosetX README, install-latest-app.cmd installer, Shopper Account, supabase.env.json configuration (SUPABASE_URL, SUPABASE_ANON_KEY), Web Deployment Workflow (main -> Vercel)

### Community 59 - "Designer Notifications Schema"
Cohesion: 0.39
Nodes (6): designer_application_notifications_owner_created_idx, profiles_notify_designer_application_decision, public.designer_application_notifications, public.notify_designer_application_decision(), public.notify_designer_of_saved_design(), saved_designs_notify_designer

### Community 60 - "Admin Charts"
Cohesion: 0.48
Nodes (4): chartThemeColor(), renderCharts(), renderStatusChart(), renderTimeChart()

### Community 61 - "Dart Lint Config"
Cohesion: 0.33
Nodes (5): analyzer, exclude, include, linter, rules

### Community 62 - "Artwork Color Sampling"
Cohesion: 0.33
Nodes (3): applyDesignColors(), DEFAULT_UNMATCHED_COLOR (#F2F2F2 legacy DB default), sampleArtworkColor()

### Community 64 - "Pose Retargeting Solver"
Cohesion: 0.50
Nodes (3): aimBone(), setWorldRotation(), solve() pose retargeting solver

### Community 65 - "Garment Size Morphs"
Cohesion: 0.40
Nodes (4): applyGarmentMorphs(), renderer animation loop, setGarmentSize(), Size morph targets (ChestWide/WaistWide/SleeveWide/Longer)

### Community 66 - "Camera Startup & Status"
Cohesion: 0.50
Nodes (5): holdOrHide(), openCamera(), setStatus(), startCamera(), tracking state

### Community 67 - "Try-on Page Shell"
Cohesion: 0.40
Nodes (3): ClosetX Try-On Page (web/tryon/index.html), showSide(), three.js 0.186.1 (OrbitControls, GLTFLoader)

### Community 68 - "Design Reviews Schema"
Cohesion: 0.83
Nodes (3): design_reviews_design_idx, design_reviews_set_updated_at, public.design_reviews

### Community 69 - "Win32 Point"
Cohesion: 0.50
Nodes (3): Point, x, y

### Community 70 - "Win32 Size"
Cohesion: 0.50
Nodes (3): Size, height, width

## Ambiguous Edges - Review These
- `ClosetX Agent Guide` → `ClosetX System Architecture Diagram`  [AMBIGUOUS]
  AGENT-GUIDE.md · relation: references
- `ClosetX App (Flutter)` → `Vercel Hosting`  [AMBIGUOUS]
  ClosetX-System-Graph.png · relation: conceptually_related_to
- `Supabase Backend` → `Unity AR MVP`  [AMBIGUOUS]
  ClosetX-System-Graph.svg · relation: conceptually_related_to

## Knowledge Gaps
- **703 isolated node(s):** `_store`, `_session`, `_selectedIndex`, `createState`, `dispose` (+698 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 1001 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **26 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `Unity AR Clothing Try-On MVP` connect `Unity AR MVP` to `Architecture Overview Docs`?**
  _High betweenness centrality (0.135) - this node is a cross-community bridge._
- **What connects `_store`, `_session`, `_selectedIndex` to the rest of the system?**
  _703 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `Account Screens UI` be split into smaller, more focused modules?**
  _Cohesion score 0.014598540145985401 - nodes in this community are weakly interconnected._
- **Why does `Unity AR MVP (not wired)` connect `Unity AR MVP` to `Architecture Overview Docs`?**
  _High betweenness centrality (0.082) - this node is a cross-community bridge._
- **Should `Account & Messaging Models` be split into smaller, more focused modules?**
  _Cohesion score 0.028169014084507043 - nodes in this community are weakly interconnected._

### Low-confidence Hints
_AMBIGUOUS edges — the extractor was unsure. Verify before acting on these._

- **What is the exact relationship between `ClosetX Agent Guide` and `ClosetX System Architecture Diagram`?**
  _Edge tagged AMBIGUOUS (relation: references) - confidence is low._
- **What is the exact relationship between `ClosetX App (Flutter)` and `Vercel Hosting`?**
  _Edge tagged AMBIGUOUS (relation: conceptually_related_to) - confidence is low._