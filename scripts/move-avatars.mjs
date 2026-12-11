// One-off: move existing profile photos from design-images/{id}/profile/...
// to avatars/{id}/..., repoint profiles.avatar_url / avatar_path, then delete
// the old file. Run after migration 20261222000000_avatars_bucket.sql.
//
//   $env:SUPABASE_SERVICE_ROLE_KEY = '<service role key>'   # never commit it
//   node scripts/move-avatars.mjs            # dry run: lists what would move
//   node scripts/move-avatars.mjs --apply    # does it
//
// Safe to rerun: a photo already copied is reused, and a profile whose photo
// changed meanwhile is left alone. The URL comes from supabase.env.json.
import { readFileSync } from 'node:fs';

const apply = process.argv.includes('--apply');
const { SUPABASE_URL: url } = JSON.parse(
  readFileSync(new URL('../supabase.env.json', import.meta.url), 'utf8'),
);
const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
if (!url || !key) {
  console.error('Need SUPABASE_URL in supabase.env.json and SUPABASE_SERVICE_ROLE_KEY in the environment.');
  process.exit(1);
}
const headers = { apikey: key, Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' };

async function call(path, init = {}) {
  // Some networks drop one of Supabase's addresses: retry connection failures.
  // Every step here is safe to repeat (copy reuse, conditional update, delete).
  let response;
  for (let attempt = 1; ; attempt++) {
    try {
      response = await fetch(`${url}${path}`, { ...init, headers: init.headers ?? headers });
      break;
    } catch (error) {
      if (attempt >= 5) throw error;
      console.error(`  connection failed (${error.cause?.code ?? error.message}), retry ${attempt}/4...`);
      await new Promise((resolve) => setTimeout(resolve, 2000));
    }
  }
  const text = await response.text();
  return { ok: response.ok, status: response.status, body: text ? JSON.parse(text) : null };
}

const profiles = await call('/rest/v1/profiles?select=id,avatar_path&avatar_path=like.*/profile/*');
if (!profiles.ok) throw new Error(`Could not list profiles: ${JSON.stringify(profiles.body)}`);
console.log(`${profiles.body.length} profile photo(s) still in design-images.`);

let moved = 0;
let failed = 0;
for (const { id, avatar_path: oldPath } of profiles.body) {
  // avatar_path is user-writable: never touch a file outside the owner's folder.
  if (!oldPath.startsWith(`${id}/profile/`) || oldPath.includes('..')) {
    console.error(`Skipping ${id}: avatar_path is outside their own folder (${oldPath}).`);
    failed++;
    continue;
  }
  const newPath = `${id}/${oldPath.split('/').pop()}`;
  console.log(`${apply ? 'Moving' : 'Would move'} design-images/${oldPath} -> avatars/${newPath}`);
  if (!apply) continue;

  const copy = await call('/storage/v1/object/copy', {
    method: 'POST',
    body: JSON.stringify({
      bucketId: 'design-images',
      sourceKey: oldPath,
      destinationBucket: 'avatars',
      destinationKey: newPath,
    }),
  });
  if (!copy.ok && !/already exists/i.test(JSON.stringify(copy.body))) {
    console.error(`  copy failed (${copy.status}):`, copy.body);
    failed++;
    continue;
  }

  // Only repoint if the profile still uses the old file.
  const update = await call(
    `/rest/v1/profiles?id=eq.${id}&avatar_path=eq.${encodeURIComponent(oldPath)}`,
    {
      method: 'PATCH',
      headers: { ...headers, Prefer: 'return=representation' },
      body: JSON.stringify({
        avatar_url: `${url}/storage/v1/object/public/avatars/${newPath}`,
        avatar_path: newPath,
      }),
    },
  );
  if (!update.ok || update.body.length !== 1) {
    console.error(`  profile not updated (${update.status}); old file kept:`, update.body);
    failed++;
    continue;
  }

  const remove = await call('/storage/v1/object/design-images', {
    method: 'DELETE',
    body: JSON.stringify({ prefixes: [oldPath] }),
  });
  if (!remove.ok) console.error('  moved, but the old file could not be deleted:', remove.body);
  moved++;
}

if (apply) console.log(`Done: ${moved} moved, ${failed} failed.`);
else console.log('Dry run only. Rerun with --apply to move them.');
// exitCode, not process.exit(): exiting while fetch connections close crashes Node on Windows.
process.exitCode = failed ? 1 : 0;
