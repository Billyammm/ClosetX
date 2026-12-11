-- S5: some design fields could change after approval without a new review.
--
-- Designers can update gender_target, garment_template, pattern_mode, fit_cut,
-- impact_tag (public free text), is_made_to_order and size_chart
-- (20261208000000), but the review trigger only watched the original columns,
-- so an approved design could change them and stay live. They now send the
-- design back to pending and unpublish it, like any other content edit.
-- Everything else is unchanged from 20261007120000. Admin edits (e.g. bulk
-- shirt colours) still skip this. The app never edits these after creating a
-- design, so nothing changes for designers using it.

create or replace function public.protect_closetx_design_review()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if not public.is_closetx_admin() then
    if new.review_status is distinct from old.review_status
       or new.rejection_reason is distinct from old.rejection_reason
       or new.reviewed_at is distinct from old.reviewed_at then
      raise exception 'Only a ClosetX admin can review designs.';
    end if;

    if new.title is distinct from old.title
       or new.description is distinct from old.description
       or new.price is distinct from old.price
       or new.category is distinct from old.category
       or new.shirt_color is distinct from old.shirt_color
       or new.thumbnail_url is distinct from old.thumbnail_url
       or new.thumbnail_path is distinct from old.thumbnail_path
       or new.front_image_url is distinct from old.front_image_url
       or new.back_image_url is distinct from old.back_image_url
       or new.front_image_path is distinct from old.front_image_path
       or new.back_image_path is distinct from old.back_image_path
       or new.gender_target is distinct from old.gender_target
       or new.garment_template is distinct from old.garment_template
       or new.pattern_mode is distinct from old.pattern_mode
       or new.fit_cut is distinct from old.fit_cut
       or new.impact_tag is distinct from old.impact_tag
       or new.is_made_to_order is distinct from old.is_made_to_order
       or new.size_chart is distinct from old.size_chart then
      new.review_status := 'pending';
      new.rejection_reason := null;
      new.reviewed_at := null;
      new.is_published := false;
    elsif new.is_published is distinct from old.is_published
       and old.review_status <> 'approved' then
      raise exception 'A design must be approved before it can be published.';
    end if;
  end if;
  return new;
end;
$$;
