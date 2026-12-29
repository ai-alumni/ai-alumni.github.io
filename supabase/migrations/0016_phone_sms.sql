-- =====================================================================
-- 0016 전화번호로 가입할 때 문자 인증 (2026-12-29)
-- 0015 뒤에 SQL Editor 에서 한 번 실행합니다. 여러 번 실행해도 괜찮아요.
-- 실행만 하면 가입 방법은 그대로예요. app_config 에 phone_sms(Firebase 웹 설정)를 넣는 순간 켜지고, 지우면 꺼져요.
-- 켜기 전에 할 일은 docs/SETUP.md 의 "문자 인증 켜기 (0016)" 에 있어요.
-- =====================================================================

-- 가입 화면에 문자 안내를 보일지만 알려요. 설정 값은 알리지 않아요.
create or replace function public.phone_sms_on() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.app_config where key = 'phone_sms');
$$;
revoke execute on function public.phone_sms_on() from public, anon;
grant execute on function public.phone_sms_on() to authenticated;

-- 이름과 전체 번호가 명단과 맞는지 봐요. 규칙은 0015 와 같아요. (안에서만 써요)
-- result: ok(맞음, roster 는 명단 줄), taken(이미 가입한 번호), no(맞지 않음), locked(횟수 넘음)
create or replace function public._check_roster_phone(p_member uuid, p_phone text) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare
  m public.members%rowtype;
  r public.roster%rowtype;
  nm text;
  ph text := public._norm_phone(p_phone);
  key text;
begin
  select * into m from public.members where id = p_member for update;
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
    return jsonb_build_object('result', 'ok', 'roster', r.id);
  end if;
  insert into public.admin_logs (actor_id, action, target) values (m.id, 'phone_fail', key);
  if r.id is not null then
    return jsonb_build_object('result', 'taken', 'email', (select public._mask_email(u.email) from auth.users u where u.id = r.claimed_by));
  end if;
  return jsonb_build_object('result', 'no');
end $$;
revoke execute on function public._check_roster_phone(uuid, text) from public, anon, authenticated;

-- 꺼져 있으면 0015 처럼 바로 승인하고, 켜져 있으면 승인하지 않고 sms 와 문자 보내기 설정을 돌려줘요.
-- 문자는 이름과 번호가 명단과 맞을 때만 보내요. 돈이 드는 일이라 하루에 한 계정 5번, 같은 분 5번, 사이트 전체 100번까지예요.
create or replace function public.verify_roster_phone(p_phone text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  c jsonb := public._check_roster_phone(auth.uid(), p_phone);
  rid text := c ->> 'roster';
  sms text;
begin
  if c ->> 'result' <> 'ok' then return c; end if;
  select value into sms from public.app_config where key = 'phone_sms';
  if sms is null then
    perform public._approve_with_roster(auth.uid(), rid::bigint, 'phone');
    return jsonb_build_object('result', 'approved');
  end if;
  perform pg_advisory_xact_lock(hashtext('phone_sms'));
  if (select count(*) from public.admin_logs where actor_id = auth.uid() and action = 'phone_sms' and created_at > now() - interval '1 day') >= 5
     or (select count(*) from public.admin_logs where target = rid and action = 'phone_sms' and created_at > now() - interval '1 day') >= 5
     or (select count(*) from public.admin_logs where action = 'phone_sms' and created_at > now() - interval '1 day') >= 100 then
    return jsonb_build_object('result', 'locked');
  end if;
  insert into public.admin_logs (actor_id, action, target) values (auth.uid(), 'phone_sms', rid);
  return jsonb_build_object('result', 'sms', 'to', '+82' || substr(public._norm_phone(p_phone), 2), 'config', sms::jsonb);
end $$;
revoke execute on function public.verify_roster_phone(text) from public, anon;
grant execute on function public.verify_roster_phone(text) to authenticated;

-- 문자로 확인된 번호로 승인해요. 서버 함수 verify-phone-code 만 부를 수 있어요(회원은 부를 수 없음).
create or replace function public.approve_verified_phone(p_member uuid, p_phone text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  c jsonb := public._check_roster_phone(p_member, p_phone);
begin
  if c ->> 'result' <> 'ok' then return c; end if;
  perform public._approve_with_roster(p_member, (c ->> 'roster')::bigint, 'phone_sms');
  return jsonb_build_object('result', 'approved');
end $$;
revoke execute on function public.approve_verified_phone(uuid, text) from public, anon, authenticated;
grant execute on function public.approve_verified_phone(uuid, text) to service_role;
