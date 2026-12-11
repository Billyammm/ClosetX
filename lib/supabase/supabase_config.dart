import 'package:supabase_flutter/supabase_flutter.dart';

const _projectUrl = String.fromEnvironment('SUPABASE_URL');
const _anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
const closetxWebUrl = String.fromEnvironment(
  'CLOSETX_WEB_URL',
  defaultValue: 'https://closetxapp.vercel.app',
);

/// Public storage bucket that holds designers' front/back artwork.
const designImagesBucket = 'design-images';

/// Public storage bucket that holds every account's profile photo.
const avatarsBucket = 'avatars';

bool get isSupabaseConfigured =>
    _projectUrl.trim().isNotEmpty && _anonKey.trim().isNotEmpty;

Future<void> initializeSupabase() async {
  if (!isSupabaseConfigured) {
    throw StateError(
      'Supabase is not configured. Run the app with '
      '--dart-define-from-file=supabase.env.json.',
    );
  }

  await Supabase.initialize(url: _projectUrl, publishableKey: _anonKey);
}

SupabaseClient? get supabaseClient =>
    isSupabaseConfigured ? Supabase.instance.client : null;
