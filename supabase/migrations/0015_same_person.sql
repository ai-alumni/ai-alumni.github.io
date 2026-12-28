-- =====================================================================
-- 0015 한 사람이 두 번 가입하는 일 막기 (2026-12-28)
-- - 승인할 때 같은 이름의 회원이 이미 있으면, 관리자가 "다른 분"이라고 확인해야 승인돼요.
--   (0014 는 아직 아무도 연결하지 않은 명단만 봐서, 이미 가입한 분의 두 번째 계정을 놓쳤어요)
-- - 같은 분이 새 계정을 쓰려면 관리자가 명단 연결을 새 계정으로 옮기고, 기존 계정은 탈퇴 상태로 바꿔요.
-- - 명단 없이 만든 초대 코드도 같은 이름의 회원이 있으면 바로 승인하지 않고 관리자 확인으로 넘겨요.
-- - 가입 화면에서 코드를 보내기 전에 명단 이메일을 가려서 보여 줘요. 한 사람이 하루에 5명까지만 볼 수 있어요.
-- - 코드를 보낼 수 없는 이유(명단에 없음, 이메일 없음, 이미 가입함)는 가입하는 사람에게 알리지 않아요.
-- 0014 뒤에, 새 화면을 배포하기 전에 SQL Editor 에서 한 번 실행하세요. 여러 번 실행해도 괜찮아요.
-- =====================================================================

-- 같은 이름으로 이미 가입한 다른 계정 (띄어쓰기는 무시).
-- 승인·정지된 회원과, 상태가 무엇이든 명단을 차지하고 있는 회원을 봐요.
create or replace function public._same_name_members(p_name text, p_except uuid) returns setof uuid
language sql stable security definer set search_path = public as $$
  select m.id from public.members m
   where m.id <> p_except
     and replace(m.name, ' ', '') = replace(p_name, ' ', '') and trim(m.name) <> ''
     and (m.status in ('approved', 'suspended') or (m.status <> 'pending' and m.roster_id is not null));
$$;
revoke execute on function public._same_name_members(text, uuid) from public, anon, authenticated;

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
  if p_status = 'approved' and m.status in ('pending', 'rejected', 'withdrawn') then
    p_roster := coalesce(p_roster, m.roster_id);  -- 전에 연결했던 명단이 있으면 그 기수로
    if not p_other_person then
      if exists (select 1 from public._same_name_members(m.name, p_member)) then
        raise exception '같은 이름의 회원이 이미 있어요. 가입 승인 화면에서 같은 분인지 확인해 주세요';
      end if;
      if p_roster is null then
        same := public._roster_same_name(m.name);
        if cardinality(same) > 0 then
          raise exception '명단에 같은 이름이 있어요(%기). 가입 승인 화면에서 명단과 연결하거나, 다른 분인지 확인해 주세요', array_to_string(same, '기, ');
        end if;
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

-- 가입 승인 화면: 기다리는 신청마다 같은 이름으로 이미 가입한 계정
create or replace function public.admin_signup_duplicates()
returns table (pending_id uuid, member_id uuid, name text, cohort smallint, email text, status public.member_status,
               created_at timestamptz, roster_id bigint, posts bigint, comments bigint)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception '관리자만 할 수 있어요'; end if;
  return query
    select p.id, m.id, m.name, m.cohort, m.email, m.status, m.created_at, m.roster_id,
           (select count(*) from public.posts x where x.author_id = m.id),
           (select count(*) from public.comments x where x.author_id = m.id)
      from public.members p
      cross join lateral public._same_name_members(p.name, p.id) s(id)
      join public.members m on m.id = s.id
     where p.status = 'pending'
     order by m.created_at;
end $$;
revoke execute on function public.admin_signup_duplicates() from public, anon;
grant execute on function public.admin_signup_duplicates() to authenticated;

-- 같은 분이 새 계정을 쓸 때: 명단 연결과 과정을 새 계정으로 옮겨 승인하고, 기존 계정은 탈퇴 상태로 바꿔요.
-- 기존 계정의 글, 소모임, 프로필은 그대로 남고 옮겨지지 않아요. p_roster 는 기존 계정에 명단이 없을 때만 써요.
create or replace function public.admin_move_account(p_old uuid, p_new uuid, p_roster bigint default null)
returns void language plpgsql security definer set search_path = public as $$
declare
  o public.members%rowtype;
  n public.members%rowtype;
  rid bigint;
begin
  if not public.is_admin() then raise exception '관리자만 할 수 있어요'; end if;
  if p_old = p_new then raise exception '서로 다른 계정을 골라 주세요'; end if;
  perform 1 from public.members where id in (p_old, p_new) order by id for update;
  select * into o from public.members where id = p_old;
  select * into n from public.members where id = p_new;
  if n.status is distinct from 'pending' then raise exception '승인을 기다리는 신청에만 옮길 수 있어요'; end if;
  if not exists (select 1 from public._same_name_members(n.name, p_new) s(id) where s.id = p_old) then
    raise exception '이름이 같은 기존 회원에게서만 옮길 수 있어요';
  end if;
  if o.role = 'admin' then raise exception '기존 계정이 관리자예요. 먼저 회원 화면에서 역할을 바꿔 주세요'; end if;
  if exists (select 1 from public.groups where leader_id = p_old and status in ('pending', 'active')) then
    raise exception '기존 계정이 소모임 모임장이에요. 먼저 모임장을 넘겨 주세요';
  end if;

  rid := coalesce(o.roster_id, p_roster);
  if rid is null and cardinality(public._roster_same_name(n.name)) > 0 then
    raise exception '명단에 같은 이름이 있어요. 연결할 명단을 골라 주세요';
  end if;
  update public.members set status = 'withdrawn', roster_id = null where id = p_old;
  if rid is not null then
    update public.roster set claimed_by = null, claimed_at = null where id = rid and claimed_by = p_old;
    perform public._approve_with_roster(p_new, rid, 'manual');
    -- 기존 계정에만 있던 과정은 명단 과정으로 대신해요.
    delete from public.enrollments where member_id = p_old;
  else
    delete from public.enrollments where member_id = p_new;
    update public.enrollments set member_id = p_new where member_id = p_old;
    update public.members set status = 'approved', verified_via = 'manual' where id = p_new;
  end if;
  perform public.log_admin('move_account', p_new::text, jsonb_build_object('from', p_old, 'roster', rid));
end $$;
revoke execute on function public.admin_move_account(uuid, uuid, bigint) from public, anon;
grant execute on function public.admin_move_account(uuid, uuid, bigint) to authenticated;

-- ---------------------------------------------------------------------
-- 명단 이메일 찾기: 가린 주소 보여 주기와 코드 보내기가 같이 써요.
-- 서로 다른 이름·기수로 하루 5명까지만 찾아 줘요. 넘으면 명단에 없는 것과 똑같이 답해요.
-- ---------------------------------------------------------------------
create or replace function public._roster_email_line(p_member uuid, p_name text, p_cohort smallint) returns bigint
language plpgsql security definer set search_path = public as $$
declare
  rid bigint;
begin
  perform 1 from public.members where id = p_member and status in ('pending', 'rejected') for update;
  if not found then return null; end if;
  select ro.id into rid from public.roster ro
   where (ro.cohort = p_cohort or exists (select 1 from public.enrollments e where e.roster_id = ro.id and e.cohort = p_cohort))
     and replace(ro.name, ' ', '') = replace(trim(p_name), ' ', '')
     and ro.claimed_by is null and ro.email is not null
   order by ro.id limit 1;
  if rid is null then return null; end if;
  if not exists (select 1 from public.admin_logs where actor_id = p_member and action = 'roster_email_lookup'
                    and target = rid::text and created_at > now() - interval '1 day') then
    if (select count(*) from public.admin_logs where actor_id = p_member and action = 'roster_email_lookup'
           and created_at > now() - interval '1 day') >= 5 then return null; end if;
    insert into public.admin_logs (actor_id, action, target) values (p_member, 'roster_email_lookup', rid::text);
  end if;
  return rid;
end $$;
revoke execute on function public._roster_email_line(uuid, text, smallint) from public, anon, authenticated;

-- 가입 화면: 내가 적은 이름·기수의 명단 이메일을 가려서 (예: y***@naver.com). 보낼 수 없으면 null 이에요.
create or replace function public.signup_email_hint() returns text
language plpgsql security definer set search_path = public as $$
declare
  m public.members%rowtype;
begin
  select * into m from public.members where id = auth.uid();
  if not found or m.consent_at is null then return null; end if;
  return (select left(r.email, 1) || '***@' || split_part(r.email, '@', 2) from public.roster r
           where r.id = public._roster_email_line(m.id, m.name, m.cohort));
end $$;
revoke execute on function public.signup_email_hint() from public, anon;
grant execute on function public.signup_email_hint() to authenticated;

create or replace function public.issue_roster_code(p_member uuid, p_name text, p_cohort smallint)
returns table (code text, email text)
language plpgsql security definer set search_path = public, extensions as $$
declare
  r public.roster%rowtype;
  c text;
  recent int;
begin
  select count(*) into recent from public.verification_codes vc
   where vc.member_id = p_member and vc.created_at > now() - interval '1 hour';
  if recent >= 5 then raise exception '코드를 너무 많이 요청했어요. 1시간 뒤에 다시 시도해 주세요'; end if;

  select * into r from public.roster ro where ro.id = public._roster_email_line(p_member, p_name, p_cohort);
  if not found then
    raise exception '코드를 보낼 수 없어요. 전에 가입했다면 그때 쓴 이메일로 로그인해 보세요. 아니면 초대 코드나 관리자 승인을 이용해 주세요';
  end if;

  c := lpad((floor(random() * 1000000))::int::text, 6, '0');
  insert into public.verification_codes (member_id, roster_id, code_hash, expires_at)
  values (p_member, r.id, encode(digest(c || p_member::text, 'sha256'), 'hex'), now() + interval '10 minutes');
  return query select c, r.email;
end $$;
revoke execute on function public.issue_roster_code(uuid, text, smallint) from public, anon, authenticated;

-- 초대 코드: 같은 이름의 회원이 있어도 관리자 확인으로 넘겨요. 정지·탈퇴한 계정은 쓸 수 없어요.
create or replace function public.redeem_invite(p_code text) returns boolean
language plpgsql security definer set search_path = public, extensions as $$
declare
  i public.invite_codes%rowtype;
  uid uuid := auth.uid();
  recent int;
begin
  if exists (select 1 from public.members where id = uid and status in ('suspended', 'withdrawn')) then
    raise exception '이용할 수 없는 계정이에요. 관리자에게 문의해 주세요';
  end if;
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
    -- 가입하는 사람에게는 명단이나 회원 중에 무엇이 있는지 알리지 않아요.
    update public.members
       set status = 'pending', request_note = '초대 코드를 입력했어요. 운영진 확인을 기다려요.'
     where id = uid and status in ('pending', 'rejected')
       and (cardinality(public._roster_same_name(name)) > 0 or exists (select 1 from public._same_name_members(name, uid)));
    if not found then
      update public.members set status = 'approved', verified_via = 'invite' where id = uid;
    end if;
    perform set_config('app.trusted', 'off', true);
  end if;
  return true;
end $$;

-- 승인 요청 알림: 같은 이름의 회원이 있으면 제목에 적어요. (나머지는 0014 와 같아요)
create or replace function public.notify_member() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  same smallint[];
begin
  if new.status is distinct from old.status and auth.uid() is distinct from new.id then
    if new.status = 'approved' and old.status in ('pending', 'rejected') then
      perform public.enqueue_notification('account', 'member', '가입이 승인됐어요',
        '이제 동문 명부, 게시판, 일정을 볼 수 있어요.', '#/', new.id);
    elsif new.status = 'rejected' and old.status = 'pending' then
      perform public.enqueue_notification('account', 'member', '가입 요청이 승인되지 않았어요',
        '전에 가입한 적이 있다면 그때 쓴 이메일로 로그인해 보세요. 궁금한 점은 운영진에게 문의해 주세요.', '#/', new.id);
    end if;
  end if;
  if new.status = 'pending' and nullif(trim(new.request_note), '') is not null
     and new.request_note is distinct from old.request_note then
    -- 명단에 같은 이름이 있는데 기수가 모두 다르면 관리자가 알아채게 제목을 바꿔요.
    same := public._roster_same_name(new.name);
    if exists (select 1 from public._same_name_members(new.name, new.id)) then
      perform public.enqueue_notification('admin_signup', 'admins', '새 가입 신청: 같은 이름의 회원이 있음',
        new.name || coalesce(' · 신청 ' || new.cohort || '기', '') || '. 이미 가입한 분인지 확인해 주세요.', '#/admin', null, new.id);
    elsif cardinality(same) > 0 and public._roster_cohort_differs(new.name, new.cohort) then
      perform public.enqueue_notification('admin_signup', 'admins', '새 가입 신청: 명단과 기수가 다름',
        new.name || ' · 신청 ' || coalesce(new.cohort || '기', '기수 없음') || ', 명단 ' || array_to_string(same, '기, ') || '기', '#/admin', null, new.id);
    else
      perform public.enqueue_notification('admin_signup', 'admins', '새 가입 신청',
        coalesce(nullif(new.name, ''), '이름 없음') || coalesce(' · ' || new.cohort || '기', ''), '#/admin', null, new.id);
    end if;
  end if;
  return new;
end $$;
