-- S1: designers could publish a design without admin review.
--
-- is_published was in the designs INSERT grant, and the review trigger
-- (designs_protect_closetx_review) only runs on UPDATE, so inserting a row
-- with is_published = true made it public while review_status was still
-- 'pending'. The app never sends is_published on insert (the column defaults
-- to false), so revoking it changes nothing for the app. Publishing now only
-- happens through admin approval, as intended.

begin;

revoke insert (is_published) on public.designs from authenticated;

-- Hide anything that already went live without approval. The review trigger
-- would reject this update (no admin JWT here), so it is paused around it,
-- as in 20261019190000. Rows are only unpublished, never deleted: an admin
-- can still review them.
alter table public.designs disable trigger designs_protect_closetx_review;

update public.designs
  set is_published = false
  where is_published
    and review_status <> 'approved';

alter table public.designs enable trigger designs_protect_closetx_review;

commit;
