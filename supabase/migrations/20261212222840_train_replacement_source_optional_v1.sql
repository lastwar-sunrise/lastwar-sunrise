CREATE OR REPLACE FUNCTION public.record_train_assignment_event(
 p_assignment_id bigint,
 p_event_type text,
 p_reason text DEFAULT NULL::text,
 p_details jsonb DEFAULT '{}'::jsonb,
 p_replacement_member_id bigint DEFAULT NULL::bigint,
 p_replacement_source text DEFAULT NULL::text
)
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
declare
 v_assignment public.train_schedule_assignments%rowtype;
 v_event_id bigint;
 v_new_status text;
 v_replacement_name text;
begin
 if auth.uid() is null or not public.is_r4_or_admin() then raise exception 'R4/admin permission required'; end if;
 select * into v_assignment from public.train_schedule_assignments where id=p_assignment_id for update;
 if not found then raise exception 'Assignment not found'; end if;
 if p_event_type not in ('checked_in','r4_assigned','completed','no_show','below_vs','replacement','canceled') then raise exception 'Unsupported event type'; end if;
 if p_event_type='replacement' then
  if p_replacement_member_id is null then raise exception 'Replacement member is required'; end if;
  if p_replacement_source is not null and p_replacement_source not in ('mvp3','onsite') then raise exception 'Unsupported replacement source'; end if;
  update public.train_schedule_assignments set original_member_id=coalesce(original_member_id,member_id),member_id=p_replacement_member_id,member_timezone_snapshot=(select time_zone from public.members where id=p_replacement_member_id),assignment_source='replacement',replacement_source=p_replacement_source,status='scheduled',updated_at=now(),updated_by=auth.uid() where id=p_assignment_id;
  insert into public.train_assignment_events(assignment_id,train_week_id,member_id,event_type,reason,actor_id,details)
  values(p_assignment_id,v_assignment.train_week_id,v_assignment.member_id,'replacement',p_reason,auth.uid(),coalesce(p_details,'{}'::jsonb)||jsonb_build_object('replacement_member_id',p_replacement_member_id,'replacement_source',p_replacement_source))
  returning id into v_event_id;
  return v_event_id;
 end if;
 v_new_status:=case p_event_type when 'checked_in' then 'checked_in' when 'r4_assigned' then 'assigned' when 'completed' then 'completed' when 'no_show' then 'no_show' when 'below_vs' then 'below_vs' when 'canceled' then 'canceled' end;
 update public.train_schedule_assignments set status=v_new_status,updated_at=now(),updated_by=auth.uid() where id=p_assignment_id;
 insert into public.train_assignment_events(assignment_id,train_week_id,member_id,event_type,reason,actor_id,details)
 values(p_assignment_id,v_assignment.train_week_id,v_assignment.member_id,p_event_type,p_reason,auth.uid(),coalesce(p_details,'{}'::jsonb))
 returning id into v_event_id;
 if p_event_type in ('no_show','below_vs') then
  insert into public.train_member_restrictions(member_id,source_assignment_id,reason,started_at,eligible_again_at,created_by,note)
  values(v_assignment.member_id,p_assignment_id,case when p_event_type='no_show' then 'no_show' else 'failed_or_below_vs' end,now(),
   case when p_event_type='no_show'
    then ((date_trunc('day',timezone('Asia/Taipei',now()))+interval '14 days') at time zone 'Asia/Taipei')
    else ((timezone('Asia/Taipei',now())::date+interval '1 month') at time zone 'Asia/Taipei')
   end,auth.uid(),p_reason);
 end if;
 return v_event_id;
end;
$function$;