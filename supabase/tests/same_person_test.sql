-- 이중 가입 막기 시험 (roster_cohort_test.sql 뒤에 이어서 실행)
reset role;
select pg_temp.as_user(null);
\i ../migrations/0015_same_person.sql
\i ../migrations/0015_same_person.sql
truncate public.test_bodies;
insert into auth.users (id, email)
select ('00000000-0000-0000-0000-0000000000d' || i)::uuid, 'd' || i || '@ex.com' from generate_series(1, 9) i;
insert into public.roster (name, cohort, email) values ('두번가입', 4, null), ('메일있음', 5, 'yhong@naver.com');
insert into public.roster (name, cohort, email) select '조회' || i, 6, 'look' || i || '@ex.com' from generate_series(1, 6) i;
insert into public.invite_codes (code_hash, expires_at)
select encode(extensions.digest(c, 'sha256'), 'hex'), now() + interval '1 day' from unnest(array['CCCC2222', 'DDDD3333']) c;
create temp table rs as select id, name from public.roster where name in ('두번가입', '메일있음');
grant select on rs to authenticated;
create function pg_temp.d(i int) returns uuid language sql as $$ select ('00000000-0000-0000-0000-0000000000d' || i)::uuid $$;
create function pg_temp.st(u uuid) returns text language sql as $$ select status::text from public.members where id = u $$;

set role authenticated;
-- 첫 계정은 명단과 연결해 승인
select pg_temp.as_user(pg_temp.d(1)); select public.bootstrap_member();
select public.submit_signup('두번가입', 4::smallint, true);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select public.admin_set_status(pg_temp.d(1), 'approved', (select id from rs where name = '두번가입'));

-- 같은 분의 두 번째 계정
select pg_temp.as_user(pg_temp.d(2)); select public.bootstrap_member();
select public.submit_signup('두번 가입', 4::smallint, true);
select pg_temp.check(public.signup_email_hint() is null, '이미 가입한 명단은 가린 주소 없음');
select public.request_manual_approval('승인해 주세요');
select pg_temp.expect_error($$select * from public.admin_signup_duplicates()$$, '회원이 중복 목록 조회');
select pg_temp.expect_error($$select public.admin_move_account(pg_temp.d(1), pg_temp.d(2))$$, '회원이 계정 옮기기');
select pg_temp.expect_error($$select * from public._same_name_members('두번가입', auth.uid())$$, '회원이 같은 이름 조회');
reset role;
select pg_temp.check((select title from public.test_bodies where body like '두번 가입%') = '새 가입 신청: 같은 이름의 회원이 있음', '관리자 알림에 같은 이름을 적음');
set role authenticated;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select pg_temp.expect_error($$select public.admin_set_status(pg_temp.d(2), 'approved')$$, '같은 이름 회원이 있는데 확인 없이 승인');
select pg_temp.check((select array_agg(member_id) from public.admin_signup_duplicates() where pending_id = pg_temp.d(2)) = array[pg_temp.d(1)], '승인 화면에 기존 계정');
-- 거절됐지만 명단을 차지한 계정도 찾음
select public.admin_set_status(pg_temp.d(1), 'rejected');
select pg_temp.expect_error($$select public.admin_set_status(pg_temp.d(2), 'approved')$$, '명단을 차지한 거절 계정이 있는데 승인');
select public.admin_set_status(pg_temp.d(1), 'approved');

-- 새 계정으로 옮기기
select pg_temp.expect_error($$select public.admin_move_account('00000000-0000-0000-0000-00000000000b', pg_temp.d(2))$$, '이름이 다른 계정에서 옮기기');
select public.admin_set_role(pg_temp.d(1), 'admin');
select pg_temp.expect_error($$select public.admin_move_account(pg_temp.d(1), pg_temp.d(2))$$, '관리자 계정에서 옮기기');
select public.admin_set_role(pg_temp.d(1), 'member');
select public.admin_move_account(pg_temp.d(1), pg_temp.d(2));
select pg_temp.check(pg_temp.st(pg_temp.d(1)) = 'withdrawn' and pg_temp.st(pg_temp.d(2)) = 'approved', '기존은 탈퇴, 새 계정은 승인');
select pg_temp.check((select claimed_by from public.roster where name = '두번가입') = pg_temp.d(2)
  and (select roster_id from public.members where id = pg_temp.d(1)) is null, '명단은 새 계정에 연결');
select pg_temp.check((select array_agg(member_id) from public.enrollments where roster_id = (select id from rs where name = '두번가입')) = array[pg_temp.d(2)], '과정도 새 계정으로');
select pg_temp.expect_error($$select public.admin_set_status(pg_temp.d(1), 'approved')$$, '탈퇴한 기존 계정을 다시 승인');
select pg_temp.as_user(pg_temp.d(1));
select pg_temp.expect_error($$select public.redeem_invite('CCCC-2222')$$, '탈퇴한 계정이 초대 코드 사용');
select pg_temp.check((select count(*) from public.directory) = 0, '탈퇴한 계정은 명부 못 봄');

-- 명단 없는 초대 코드도 같은 이름 회원이 있으면 확인을 기다림
select pg_temp.as_user(pg_temp.d(3)); select public.bootstrap_member();
select public.submit_signup('두번가입', 1::smallint, true);
select public.redeem_invite('CCCC-2222');
select pg_temp.check(pg_temp.st(auth.uid()) = 'pending', '초대 코드로 바로 승인하지 않음');
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select public.admin_set_status(pg_temp.d(3), 'approved', null, true);
select pg_temp.check(pg_temp.st(pg_temp.d(3)) = 'approved', '다른 분이라고 확인하면 승인');

-- 명단 없는 회원끼리 옮기기: 과정을 가져옴
select pg_temp.as_user(pg_temp.d(4)); select public.bootstrap_member();
select public.submit_signup('명단밖', 2::smallint, true, 'phd'); select public.redeem_invite('DDDD-3333');
select pg_temp.as_user(pg_temp.d(5)); select public.bootstrap_member();
select public.submit_signup('명단밖', 3::smallint, true); select public.request_manual_approval('새 계정');
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select public.admin_move_account(pg_temp.d(4), pg_temp.d(5));
select pg_temp.check((select array_agg(cohort || degree::text) from public.enrollments where member_id = pg_temp.d(5)) = '{2phd}'
  and (select cohort from public.members where id = pg_temp.d(5)) = 2, '기존 과정을 새 계정으로');

-- 가린 명단 이메일
select pg_temp.as_user(pg_temp.d(6)); select public.bootstrap_member();
select pg_temp.check(public.signup_email_hint() is null, '동의 전에는 안 알림');
select public.submit_signup('메일 있음', 5::smallint, true);
select pg_temp.check(public.signup_email_hint() = 'y***@naver.com' and public.signup_email_hint() = 'y***@naver.com', '가린 주소');
select public.submit_signup('조회' || i, 6::smallint, true), public.signup_email_hint() from generate_series(1, 4) i;
select pg_temp.check(public.signup_email_hint() = 'l***@ex.com', '하루 5명까지');
select public.submit_signup('조회5', 6::smallint, true);
select pg_temp.check(public.signup_email_hint() is null, '여섯 번째는 없는 것과 같게 답함');
select public.submit_signup('메일있음', 5::smallint, true);
select pg_temp.check(public.signup_email_hint() is not null, '이미 본 이름은 다시 볼 수 있음');
reset role;
select pg_temp.expect_error($$select * from public.issue_roster_code(pg_temp.d(6), '조회6', 6::smallint)$$, '횟수를 넘긴 코드 보내기');
select pg_temp.check((select count(*) from public.issue_roster_code(pg_temp.d(6), '메일있음', 5::smallint)) = 1, '본 이름으로는 코드 발급');
select pg_temp.as_user(null);
\echo SAME PERSON TESTS PASSED
