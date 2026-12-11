-- L1: "revoke ... from public" leaves Supabase's default EXECUTE grant to anon.
-- These RPCs are for signed-in users only (each already checks auth.uid()),
-- so take anon's grant away too. is_closetx_admin()/is_closetx_designer() are
-- left alone: RLS policies that anon queries run through call them.
revoke execute on function
  public.get_design_save_counts(),
  public.set_initial_google_role(text),
  public.admin_unlock_account(uuid),
  public.set_conversation_unread(uuid, boolean),
  public.hide_conversation(uuid),
  public.add_system_notification(text, text),
  public.get_conversation_shopper_profiles()
from anon;

-- L2: replacing or deleting design artwork now needs an approved designer,
-- same as uploading. Deletes under {uid}/profile/ stay open to every owner so
-- shoppers can still clear old profile photos left in this bucket.
drop policy design_images_update_own_folder on storage.objects;
create policy design_images_update_own_folder
on storage.objects for update to authenticated
using (
  bucket_id = 'design-images'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and (select public.is_closetx_designer())
);

drop policy design_images_delete_own_folder on storage.objects;
create policy design_images_delete_own_folder
on storage.objects for delete to authenticated
using (
  bucket_id = 'design-images'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and (
    (select public.is_closetx_designer())
    or (storage.foldername(name))[2] = 'profile'
  )
);
