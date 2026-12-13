-- Adds the polo and button-down polo, and lets designers place small chest
-- logos: prints from 20% (was 50%), moved up to 100% of the print area (was 50%).
-- Only widens checks, so every existing design stays valid. 'hoodie' was already
-- allowed. Apply before releasing the app version that offers these garments.
begin;

alter table public.designs
  drop constraint designs_garment_template_check,
  add constraint designs_garment_template_check check (garment_template in (
    'tshirt', 'crop_top', 'polo', 'button_down_polo', 'blouse', 'dress', 'skirt', 'hoodie'
  )),
  drop constraint designs_front_print_scale_check,
  add constraint designs_front_print_scale_check
    check (front_print_scale between 0.2 and 2),
  drop constraint designs_front_print_offset_x_check,
  add constraint designs_front_print_offset_x_check
    check (front_print_offset_x between -1 and 1),
  drop constraint designs_front_print_offset_y_check,
  add constraint designs_front_print_offset_y_check
    check (front_print_offset_y between -1 and 1),
  drop constraint designs_back_print_scale_check,
  add constraint designs_back_print_scale_check
    check (back_print_scale between 0.2 and 2),
  drop constraint designs_back_print_offset_x_check,
  add constraint designs_back_print_offset_x_check
    check (back_print_offset_x between -1 and 1),
  drop constraint designs_back_print_offset_y_check,
  add constraint designs_back_print_offset_y_check
    check (back_print_offset_y between -1 and 1);

commit;
