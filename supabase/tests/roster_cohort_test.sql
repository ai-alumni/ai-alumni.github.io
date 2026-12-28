-- 명단 기수 고정 시험 (group_close_test.sql 뒤에 이어서 실행)
reset role;
select pg_temp.as_user(null);
\i ../migrations/0014_roster_cohort.sql
\i ../migrations/0014_roster_cohort.sql
-- 앞 시험이 알림 함수를 흉내로 바꿔 두어서, 제목과 내용을 남기는 흉내로 다시 바꿔요.
create table public.test_bodies (title text, body text);
create or replace function public.enqueue_notification(
  p_kind text, p_audience text, p_title text, p_body text, p_url text, p_target uuid default null, p_actor uuid default auth.uid()
) returns void language plpgsql security definer set search_path = public as $$
begin
  if p_kind = 'admin_signup' and p_audience = 'admins' then insert into public.test_bodies values (p_title, p_body); end if;
end $$;
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000c1', 'c1@ex.com'), ('00000000-0000-0000-0000-0000000000c2', 'c2@ex.com'),
  ('00000000-0000-0000-0000-0000000000c3', 'c3@ex.com'), ('00000000-0000-0000-0000-0000000000c4', 'c4@ex.com');
insert into public.roster (name, cohort) values ('기수틀림', 4), ('이름같음', 5), ('초대확인', 6);
insert into public.invite_codes (code_hash, expires_at)
select encode(extensions.digest(c, 'sha256'), 'hex'), now() + interval '1 day' from unnest(array['AAAA2222', 'BBBB3333']) c;
create temp table rc as select id, name from public.roster where name in ('기수틀림', '이름같음', '초대확인');
grant select on rc to authenticated;

set role authenticated;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1'); select public.bootstrap_member();
select pg_temp.check(public.signup_cohort_differs('기수 틀림', 3::smallint), '명단과 다른 기수면 다시 확인');
select pg_temp.check(not public.signup_cohort_differs('기수틀림', 4::smallint), '명단과 같으면 확인 안 함');
select pg_temp.check(not public.signup_cohort_differs('없는이름', 3::smallint), '명단에 없는 이름은 확인 안 함');
select pg_temp.check((select array_agg(public.signup_cohort_differs('기수틀림', 3::smallint)) from generate_series(1, 5)) = '{t,t,t,t,f}', '하루 5번까지만 알림');
select public.submit_signup('기수 틀림', 3::smallint, true);
select public.request_manual_approval('승인해 주세요');
select pg_temp.expect_error($$select public._roster_same_name('기수틀림')$$, '회원이 명단 이름 조회');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c2'); select public.bootstrap_member();
select public.submit_signup('이름같음', 2::smallint, true);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c3'); select public.bootstrap_member();
select public.submit_signup('초대확인', 1::smallint, true);
select pg_temp.check(public.redeem_invite('AAAA-2222'), '명단 없는 초대 코드 사용');
select pg_temp.check((select status = 'pending' and request_note is not null and request_note not like '%명단%' from public.members where id = auth.uid()),
  '명단에 같은 이름이면 바로 승인하지 않고, 명단 내용도 알리지 않음');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c4'); select public.bootstrap_member();
select public.submit_signup('명단없음', 1::smallint, true);
select public.redeem_invite('BBBB-3333');
select pg_temp.check((select status from public.members where id = auth.uid()) = 'approved', '명단에 없는 이름은 초대 코드로 바로 승인');

select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
reset role;
select pg_temp.check((select title || '/' || body from public.test_bodies where body like '기수 틀림%') = '새 가입 신청: 명단과 기수가 다름/기수 틀림 · 신청 3기, 명단 4기', '관리자 알림에 기수가 다름을 적음');
set role authenticated;
select pg_temp.expect_error($$select public.admin_set_status('00000000-0000-0000-0000-0000000000c1', 'approved')$$, '명단에 있는 분을 연결 없이 승인');
select public.admin_set_status('00000000-0000-0000-0000-0000000000c1', 'approved', (select id from rc where name = '기수틀림'));
select pg_temp.check((select cohort from public.members where id = '00000000-0000-0000-0000-0000000000c1') = 4, '연결하면 명단의 기수');
select pg_temp.check((select array_agg(cohort) from public.enrollments where member_id = '00000000-0000-0000-0000-0000000000c1') = '{4}', '잘못 고른 기수의 과정은 사라짐');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c2');
select public.submit_signup('이름같음', 5::smallint, true);
select public.request_manual_approval('기수가 맞는 신청');
reset role;
select pg_temp.check((select title from public.test_bodies where body like '이름같음%') = '새 가입 신청', '기수가 맞으면 알림은 그대로');
set role authenticated;
select public.submit_signup('이름같음', 2::smallint, true);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select public.admin_set_status('00000000-0000-0000-0000-0000000000c2', 'approved', null, true);
select pg_temp.check((select cohort from public.members where id = '00000000-0000-0000-0000-0000000000c2') = 2, '다른 분으로 확인하면 신청한 기수');

-- 승인된 본인은 기수를 바꿀 수 없음
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.expect_error($$update public.members set cohort = 3 where id = auth.uid()$$, '본인이 기수 변경');
select public.submit_signup('기수틀림', 3::smallint, true);
select pg_temp.check((select cohort from public.members where id = auth.uid()) = 4, '가입 함수를 다시 불러도 그대로');

-- 거절된 뒤 기수를 바꿔 다시 신청해도, 다시 승인하면 명단의 기수
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select public.admin_set_status('00000000-0000-0000-0000-0000000000c1', 'rejected');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select public.submit_signup('기수틀림', 3::smallint, true);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select public.admin_set_status('00000000-0000-0000-0000-0000000000c1', 'approved');
select pg_temp.check((select cohort from public.members where id = '00000000-0000-0000-0000-0000000000c1') = 4, '다시 승인해도 명단의 기수');
reset role;
\echo ROSTER COHORT TESTS PASSED
