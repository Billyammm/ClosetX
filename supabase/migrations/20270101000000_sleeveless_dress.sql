-- Lets designers submit the sleeveless dress. Only widens the check, so every
-- existing design stays valid. Apply before releasing the app version that
-- offers this garment.
begin;

alter table public.designs
  drop constraint designs_garment_template_check,
  add constraint designs_garment_template_check check (garment_template in (
    'tshirt', 'crop_top', 'polo', 'button_down_polo', 'blouse', 'dress',
    'dress_sleeveless', 'skirt', 'hoodie'
  ));

commit;
