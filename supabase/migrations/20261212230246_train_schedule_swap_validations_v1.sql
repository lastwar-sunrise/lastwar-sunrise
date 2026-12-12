CREATE OR REPLACE FUNCTION public.swap_train_schedule_assignments(
 p_first_assignment_id bigint,
 p_second_assignment_id bigint,
 p_reason text DEFAULT NULL::text
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
declare
 v_first public.train_schedule_assignments%rowtype;
 v_second public.train_schedule_assignments%rowtype;
 v_assignment_count integer;
 v_weekend_count integer;
begin
 if auth.uid() is null or not public.is_r4_or_admin() then
  raise exception 'R4/admin permission required';
 end if;
 if p_first_assignment_id is null or p_second_assignment_id is null or p_first_assignment_id=p_second_assignment_id then
  raise exception 'Select two different train assignments';
 end if;

 perform id
 from public.train_schedule_assignments
 where id in (p_first_assignment_id,p_second_assignment_id)
 order by id
 for update;

 select * into v_first from public.train_schedule_assignments where id=p_first_assignment_id;
 if not found then raise exception 'First assignment not found'; end if;
 select * into v_second from public.train_schedule_assignments where id=p_second_assignment_id;
 if not found then raise exception 'Second assignment not found'; end if;
 if v_first.train_week_id<>v_second.train_week_id then raise exception 'Assignments must belong to the same week'; end if;
 if v_first.weekday=v_second.weekday then raise exception 'Choose a member from a different day'; end if;

 select count(*) into v_assignment_count
 from public.train_schedule_assignments
 where train_week_id=v_first.train_week_id;
 if v_assignment_count<>14 then raise exception 'Save all 14 train assignments before swapping'; end if;

 select count(*) into v_weekend_count
 from public.train_schedule_assignments
 where train_week_id=v_first.train_week_id
  and weekday in (6,7)
  and member_id is not null;
 if v_weekend_count<>4 then raise exception 'Set and save all Saturday and Sunday train members before swapping'; end if;

 if exists(
  select 1 from public.train_schedule_assignments
  where train_week_id=v_first.train_week_id and status<>'scheduled'
 ) then
  raise exception 'Swapping is only allowed before any status is updated this week';
 end if;

 if v_first.assignment_source not in ('draw','r4_duty','mvp')
  or v_second.assignment_source not in ('draw','r4_duty','mvp') then
  raise exception 'Only drawn or weekend roster members can be swapped';
 end if;
 if v_first.member_id=v_second.member_id then raise exception 'The selected assignments have the same member'; end if;
 if exists(
  select 1 from public.train_schedule_assignments
  where train_week_id=v_first.train_week_id
   and weekday=v_first.weekday
   and slot_no<>v_first.slot_no
   and member_id=v_second.member_id
 ) or exists(
  select 1 from public.train_schedule_assignments
  where train_week_id=v_second.train_week_id
   and weekday=v_second.weekday
   and slot_no<>v_second.slot_no
   and member_id=v_first.member_id
 ) then
  raise exception 'Swap would assign the same member to both trains on one day';
 end if;

 update public.train_schedule_assignments
 set original_member_id=coalesce(original_member_id,member_id),
  member_id=case when id=p_first_assignment_id then v_second.member_id else v_first.member_id end,
  member_timezone_snapshot=case when id=p_first_assignment_id then v_second.member_timezone_snapshot else v_first.member_timezone_snapshot end,
  assignment_source=case when id=p_first_assignment_id then v_second.assignment_source else v_first.assignment_source end,
  draw_order=case when id=p_first_assignment_id then v_second.draw_order else v_first.draw_order end,
  replacement_source=case when id=p_first_assignment_id then v_second.replacement_source else v_first.replacement_source end,
  updated_at=now(),
  updated_by=auth.uid()
 where id in (p_first_assignment_id,p_second_assignment_id);

 insert into public.train_assignment_events(assignment_id,train_week_id,member_id,event_type,reason,actor_id,details)
 values
  (v_first.id,v_first.train_week_id,v_first.member_id,'swap',p_reason,auth.uid(),jsonb_build_object('swapped_with_assignment_id',v_second.id,'swapped_with_member_id',v_second.member_id)),
  (v_second.id,v_second.train_week_id,v_second.member_id,'swap',p_reason,auth.uid(),jsonb_build_object('swapped_with_assignment_id',v_first.id,'swapped_with_member_id',v_first.member_id));
 return 2;
end;
$function$;