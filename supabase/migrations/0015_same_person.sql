-- =====================================================================
-- 0015 전화번호로 본인 확인, 한 사람이 두 번 가입하는 일 막기 (2026-12-29)
-- - 명단에 전화번호를 두고, 가입하는 분이 이름과 전체 번호를 맞게 넣으면 관리자 없이 바로 승인해요.
--   기수를 잘못 골라도 명단의 기수로 바로잡아요. 문자는 보내지 않아요.
-- - 전화번호 하나에 명단 한 줄, 명단 한 줄에 계정 하나예요. 이미 가입한 번호면 가입한 이메일을 가려서 알려 줘요.
-- - 틀린 번호는 한 계정이 하루 5번, 같은 이름으로는 모두 합쳐 하루 10번까지만 넣을 수 있어요.
-- - 관리자는 이름, 기수, 전화번호를 한꺼번에 붙여 넣어 명단을 채울 수 있어요.
-- - 승인할 때 같은 이름의 회원이 이미 있으면, 관리자가 "다른 분"이라고 확인해야 승인돼요.
--   (0014 는 아직 아무도 연결하지 않은 명단만 봐서, 이미 가입한 분의 두 번째 계정을 놓쳤어요)
-- - 같은 분이 새 계정을 쓰려면 관리자가 명단 연결을 새 계정으로 옮기고, 기존 계정은 탈퇴 상태로 바꿔요.
-- - 명단 없이 만든 초대 코드도 같은 이름의 회원이 있으면 바로 승인하지 않고 관리자 확인으로 넘겨요.
-- - 가입 화면에서 명단의 전화번호와 이메일을 가려서 보여 줘요. 한 사람이 하루에 5명까지만 볼 수 있어요.
-- - 코드를 보낼 수 없는 이유(명단에 없음, 이메일 없음, 이미 가입함)는 가입하는 사람에게 알리지 않아요.
-- 0014 뒤에, 새 화면을 배포하기 전에 SQL Editor 에서 한 번 실행하세요. 여러 번 실행해도 괜찮아요.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 명단 전화번호 (숫자만, 휴대전화만). 관리자만 볼 수 있어요.
-- ---------------------------------------------------------------------
create or replace function public._norm_phone(p text) returns text
language sql immutable set search_path = public as $$
  select case when d ~ '^(010[0-9]{8}|01[16789][0-9]{7,8})$' then d end
    from (select regexp_replace(regexp_replace(coalesce(p, ''), '[^0-9]', '', 'g'), '^(82)?0?1', '01') as d) x;
$$;

alter table public.roster add column if not exists phone text;
alter table public.roster drop constraint if exists roster_phone_check;
alter table public.roster add constraint roster_phone_check check (phone is null or phone = public._norm_phone(phone));
create unique index if not exists roster_phone_uniq on public.roster (phone) where phone is not null;

-- 자기소개 자료의 번호로 채워요. 두 줄에 같은 번호가 있으면 어느 쪽도 채우지 않아요(명단 화면에 비어 보여요).
update public.roster r set phone = x.phone
  from (select min(pf.roster_id) as roster_id, public._norm_phone(pf.phone) as phone
          from public.roster_prefill pf where public._norm_phone(pf.phone) is not null
         group by 2 having count(*) = 1) x
 where r.id = x.roster_id and r.phone is null and r.withdrawn_at is null
   and not exists (select 1 from public.roster o where o.phone = x.phone);

-- 앞으로 넣는 자기소개 자료의 번호도 명단이 비어 있으면 채워요.
create or replace function public.roster_phone_from_prefill() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update public.roster r set phone = public._norm_phone(new.phone)
   where r.id = new.roster_id and r.phone is null and public._norm_phone(new.phone) is not null
     and not exists (select 1 from public.roster o where o.phone = public._norm_phone(new.phone));
  return null;
end $$;
drop trigger if exists roster_prefill_phone on public.roster_prefill;
create trigger roster_prefill_phone after insert or update of phone on public.roster_prefill
  for each row execute function public.roster_phone_from_prefill();

-- 탈퇴하면 명단의 전화번호도 지워요. (명단에는 이름, 기수, 과정, 이메일만 남아요)
create or replace function public.roster_withdrawn_phone() returns trigger
language plpgsql set search_path = public as $$
begin
  if new.withdrawn_at is distinct from old.withdrawn_at and new.withdrawn_at is not null then new.phone := null; end if;
  return new;
end $$;
drop trigger if exists roster_withdrawn_phone on public.roster;
create trigger roster_withdrawn_phone before update on public.roster
  for each row execute function public.roster_withdrawn_phone();

-- 관리자: 명단을 한꺼번에 넣거나 채워요. 이름과 기수가 같은 줄이 있으면 적은 이메일·전화번호로 고치고, 없으면 새로 넣어요.
create or replace function public.admin_import_roster(p_rows jsonb)
returns table (added int, updated int) language plpgsql security definer set search_path = public as $$
declare
  x record;
  ids bigint[];
  ph text;
  em text;
  other text;
begin
  if not public.is_admin() then raise exception '관리자만 할 수 있어요'; end if;
  added := 0; updated := 0;
  for x in select * from jsonb_to_recordset(p_rows) as t(name text, cohort smallint, email text, phone text) loop
    ph := public._norm_phone(x.phone);
    em := nullif(lower(trim(x.email)), '');
    if nullif(trim(x.phone), '') is not null and ph is null then raise exception '%님의 전화번호를 확인해 주세요', x.name; end if;
    select coalesce(array_agg(r.id), '{}') into ids from public.roster r
     where replace(r.name, ' ', '') = replace(x.name, ' ', '')
       and (r.cohort = x.cohort or exists (select 1 from public.enrollments e where e.roster_id = r.id and e.cohort = x.cohort));
    if cardinality(ids) > 1 then raise exception '%기에 %님이 두 명 이상 있어요. 이 줄은 빼고 넣어 주세요', x.cohort, x.name; end if;
    select r.cohort || '기 ' || r.name into other from public.roster r
     where (r.phone = ph or lower(r.email) = em) and r.id <> all (ids) limit 1;
    if other is not null then raise exception '%님의 전화번호나 이메일이 이미 %님 명단에 있어요. 고친 뒤 다시 눌러 주세요. 아직 아무것도 바꾸지 않았어요', x.name, other; end if;
    if cardinality(ids) = 1 then
      update public.roster set phone = coalesce(ph, phone), email = coalesce(em, email) where id = ids[1];
      updated := updated + 1;
    else
      insert into public.roster (name, cohort, email, phone) values (trim(x.name), x.cohort, em, ph);
      added := added + 1;
    end if;
  end loop;
  perform public.log_admin('import_roster', null, jsonb_build_object('added', added, 'updated', updated));
  return next;
end $$;
revoke execute on function public.admin_import_roster(jsonb) from public, anon;
grant execute on function public.admin_import_roster(jsonb) to authenticated;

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
-- 전화번호로 확인: 이름과 전체 번호가 명단과 맞으면 바로 승인해요. 기수는 명단대로 정해져요.
-- result: approved(승인), taken(이미 가입한 번호, email 은 가린 가입 이메일), no(맞지 않음), locked(횟수 넘음)
-- ---------------------------------------------------------------------
create or replace function public._mask_email(p text) returns text
language sql immutable set search_path = public as $$
  select left(p, 1) || '***@' || split_part(p, '@', 2);
$$;

create or replace function public.verify_roster_phone(p_phone text) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare
  m public.members%rowtype;
  r public.roster%rowtype;
  nm text;
  ph text := public._norm_phone(p_phone);
  key text;
begin
  select * into m from public.members where id = auth.uid() for update;
  if not found or m.status <> 'pending' or m.consent_at is null then
    raise exception '지금은 전화번호로 확인할 수 없어요. 관리자에게 문의해 주세요';
  end if;
  if ph is null then raise exception '휴대전화 번호를 숫자로 다시 확인해 주세요'; end if;
  nm := replace(m.name, ' ', '');
  -- 관리 기록에 이름이나 번호를 남기지 않으려고 이름은 해시로만 적어요.
  key := left(encode(digest(nm, 'sha256'), 'hex'), 16);
  perform pg_advisory_xact_lock(hashtext('verify_phone:' || key));
  if (select count(*) from public.admin_logs where actor_id = m.id and action = 'phone_fail' and created_at > now() - interval '1 day') >= 5
     or (select count(*) from public.admin_logs where target = key and action = 'phone_fail' and created_at > now() - interval '1 day') >= 10 then
    return jsonb_build_object('result', 'locked');
  end if;
  select * into r from public.roster where phone = ph and replace(name, ' ', '') = nm;
  if found and r.claimed_by is null then
    perform public._approve_with_roster(m.id, r.id, 'phone');
    return jsonb_build_object('result', 'approved');
  end if;
  insert into public.admin_logs (actor_id, action, target) values (m.id, 'phone_fail', key);
  if r.id is not null then
    return jsonb_build_object('result', 'taken', 'email', (select public._mask_email(u.email) from auth.users u where u.id = r.claimed_by));
  end if;
  return jsonb_build_object('result', 'no');
end $$;
revoke execute on function public.verify_roster_phone(text) from public, anon;
grant execute on function public.verify_roster_phone(text) to authenticated;

-- ---------------------------------------------------------------------
-- 이름·기수로 명단 찾기: 가린 번호·이메일 보여 주기와 코드 보내기가 같이 써요.
-- 서로 다른 명단 줄로 하루 5명까지만 찾아 줘요. 넘으면 명단에 없는 것과 똑같이 답해요.
-- ---------------------------------------------------------------------
create or replace function public._signup_roster_line(p_member uuid, p_name text, p_cohort smallint) returns bigint
language plpgsql security definer set search_path = public as $$
declare
  rid bigint;
begin
  perform 1 from public.members where id = p_member and status in ('pending', 'rejected') for update;
  if not found then return null; end if;
  select ro.id into rid from public.roster ro
   where (ro.cohort = p_cohort or exists (select 1 from public.enrollments e where e.roster_id = ro.id and e.cohort = p_cohort))
     and replace(ro.name, ' ', '') = replace(trim(p_name), ' ', '')
     and ro.claimed_by is null and (ro.email is not null or ro.phone is not null)
   order by ro.id limit 1;
  if rid is null then return null; end if;
  if not exists (select 1 from public.admin_logs where actor_id = p_member and action = 'roster_lookup'
                    and target = rid::text and created_at > now() - interval '1 day') then
    if (select count(*) from public.admin_logs where actor_id = p_member and action = 'roster_lookup'
           and created_at > now() - interval '1 day') >= 5 then return null; end if;
    insert into public.admin_logs (actor_id, action, target) values (p_member, 'roster_lookup', rid::text);
  end if;
  return rid;
end $$;
revoke execute on function public._signup_roster_line(uuid, text, smallint) from public, anon, authenticated;

-- 가입 화면: 내가 적은 이름·기수의 명단 번호와 이메일을 가려서 (예: 010-****-**09, y***@naver.com). 없으면 null 이에요.
create or replace function public.signup_hint() returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  m public.members%rowtype;
  r public.roster%rowtype;
begin
  select * into m from public.members where id = auth.uid();
  if found and m.consent_at is not null then
    select * into r from public.roster where id = public._signup_roster_line(m.id, m.name, m.cohort);
  end if;
  return jsonb_build_object('phone', left(r.phone, 3) || '-****-**' || right(r.phone, 2), 'email', public._mask_email(r.email));
end $$;
revoke execute on function public.signup_hint() from public, anon;
grant execute on function public.signup_hint() to authenticated;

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

  select * into r from public.roster ro where ro.id = public._signup_roster_line(p_member, p_name, p_cohort) and ro.email is not null;
  if not found then
    raise exception '코드를 보낼 수 없어요. 전에 가입했다면 그때 쓴 이메일로 로그인해 보세요. 아니면 다른 방법으로 확인해 주세요';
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

-- 처리방침에 전화번호로 본인을 확인한다는 내용을 더했으므로 버전을 올립니다. src/lib/legal.ts 의 TERMS_VERSION 과 같아야 해요.
create or replace function public.current_terms_version() returns text
language sql immutable as $$ select '2026-12-29.1'::text $$;
