-- =====================================================================
-- 0014 명단에 있는 동문은 명단의 기수로만 승인 (2026-12-28)
-- - 가입 화면에서 기수를 잘못 골라도, 명단에 같은 이름이 있으면 명단과 연결해야 승인돼요.
--   연결하면 이름, 기수, 석사·박사가 명단대로 정해지고 본인은 바꿀 수 없어요.
-- - 가입할 때 고른 기수가 명단과 다르면 본인에게 한 번 더 확인해요. 명단의 기수가 몇 기인지는 알리지 않아요.
-- - 이름만 같은 다른 분이면 관리자가 "다른 분"이라고 확인한 경우에만 연결 없이 승인돼요.
-- - 명단 없이 만든 초대 코드도 명단에 같은 이름이 있으면 바로 승인하지 않고 관리자 확인으로 넘겨요.
--   (자동으로 연결하면 이름만 같은 사람이 남의 정리본을 볼 수 있어서 사람이 확인해요)
-- 0009 뒤에, 새 화면을 배포하기 전에 SQL Editor 에서 한 번 실행하세요. 여러 번 실행해도 괜찮아요.
-- =====================================================================

-- 아직 아무도 연결하지 않은 명단 줄 가운데 이름이 같은 줄의 기수 (띄어쓰기는 무시)
create or replace function public._roster_same_name(p_name text) returns smallint[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct r.cohort order by r.cohort), '{}')
    from public.roster r
   where r.claimed_by is null and replace(r.name, ' ', '') = replace(p_name, ' ', '');
$$;
revoke execute on function public._roster_same_name(text) from public, anon, authenticated;

drop function if exists public.admin_set_status(uuid, public.member_status, bigint);
create or replace function public.admin_set_status(
  p_member uuid, p_status public.member_status, p_roster bigint default null, p_other_person boolean default false)
returns void language plpgsql security definer set search_path = public as $$
declare
  m public.members%rowtype;
  same smallint[];
begin
  if not public.is_admin() then raise exception '관리자만 할 수 있어요'; end if;
  if p_member = auth.uid() and p_status <> 'approved' then raise exception '자기 자신의 상태는 바꿀 수 없어요'; end if;
  select * into m from public.members where id = p_member for update;
  if p_status = 'approved' and m.status in ('pending', 'rejected') then
    p_roster := coalesce(p_roster, m.roster_id);  -- 전에 연결했던 명단이 있으면 그 기수로
    if p_roster is null and not p_other_person then
      same := public._roster_same_name(m.name);
      if cardinality(same) > 0 then
        raise exception '명단에 같은 이름이 있어요(%기). 가입 승인 화면에서 명단과 연결하거나, 다른 분인지 확인해 주세요', array_to_string(same, '기, ');
      end if;
    end if;
  end if;
  if p_roster is not null then
    perform public._approve_with_roster(p_member, p_roster, 'manual');
  end if;
  update public.members
     set status = p_status,
         verified_via = case when p_status = 'approved' and verified_via is null then 'manual' else verified_via end
   where id = p_member;
  if p_status = 'approved' then
    insert into public.enrollments (member_id, cohort)
    select x.id, x.cohort from public.members x
     where x.id = p_member and x.cohort is not null
       and not exists (select 1 from public.enrollments e where e.member_id = p_member);
  end if;
  perform public.log_admin('set_status', p_member::text,
    jsonb_build_object('status', p_status, 'roster', p_roster) || case when p_other_person then '{"other_person": true}'::jsonb else '{}'::jsonb end);
end $$;
revoke execute on function public.admin_set_status(uuid, public.member_status, bigint, boolean) from public, anon;
grant execute on function public.admin_set_status(uuid, public.member_status, bigint, boolean) to authenticated;

create or replace function public.redeem_invite(p_code text) returns boolean
language plpgsql security definer set search_path = public, extensions as $$
declare
  i public.invite_codes%rowtype;
  uid uuid := auth.uid();
  recent int;
begin
  select count(*) into recent from public.admin_logs
   where actor_id = uid and action = 'invite_fail' and created_at > now() - interval '1 hour';
  if recent >= 10 then raise exception '시도 횟수를 넘었어요. 1시간 뒤에 다시 시도해 주세요'; end if;

  select * into i from public.invite_codes
   where code_hash = encode(digest(upper(replace(trim(p_code), '-', '')), 'sha256'), 'hex')
   for update;
  if not found or i.used_at is not null or i.expires_at < now() then
    insert into public.admin_logs (actor_id, action, target) values (uid, 'invite_fail', null);
    return false;
  end if;

  update public.invite_codes set used_by = uid, used_at = now() where id = i.id;
  if i.roster_id is not null then
    perform public._approve_with_roster(uid, i.roster_id, 'invite');
  else
    perform set_config('app.trusted', 'on', true);
    -- 가입하는 사람에게는 명단에 무엇이 있는지 알리지 않아요.
    update public.members
       set status = 'pending', request_note = '초대 코드를 입력했어요. 운영진 확인을 기다려요.'
     where id = uid and status in ('pending', 'rejected')
       and cardinality(public._roster_same_name(name)) > 0;
    if not found then
      update public.members set status = 'approved', verified_via = 'invite' where id = uid;
    end if;
    perform set_config('app.trusted', 'off', true);
  end if;
  return true;
end $$;

-- 가입 화면: 고른 기수가 명단과 다른지. 명단에 이름이 없거나 한 줄이라도 맞으면 false 예요.
-- 명단을 알아내는 데 쓰지 못하게 승인 전 회원만, 하루 5번까지만 "다르다"고 알려요. 넘으면 관리자가 승인 때 확인해요.
create or replace function public.signup_cohort_differs(p_name text, p_cohort smallint) returns boolean
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
begin
  if not exists (select 1 from public.members where id = uid and status in ('pending', 'rejected')) then return false; end if;
  if cardinality(public._roster_same_name(p_name)) = 0 then return false; end if;
  if exists (select 1 from public.roster r
              where r.claimed_by is null and replace(r.name, ' ', '') = replace(p_name, ' ', '')
                and (r.cohort = p_cohort or exists (select 1 from public.enrollments e where e.roster_id = r.id and e.cohort = p_cohort))) then
    return false;
  end if;
  if (select count(*) from public.admin_logs
       where actor_id = uid and action = 'cohort_differs' and created_at > now() - interval '1 day') >= 5 then return false; end if;
  insert into public.admin_logs (actor_id, action, target) values (uid, 'cohort_differs', null);
  return true;
end $$;
revoke execute on function public.signup_cohort_differs(text, smallint) from public, anon;
grant execute on function public.signup_cohort_differs(text, smallint) to authenticated;
