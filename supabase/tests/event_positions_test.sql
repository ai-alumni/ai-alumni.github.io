-- 전체 일정을 올릴 수 있는 직책 시험 (officer_events_test.sql 뒤에 이어서 실행). a 관리자, 171 회원
reset role;
select pg_temp.as_user(null);
\i ../migrations/0021_event_positions.sql
\i ../migrations/0021_event_positions.sql
delete from public.officers where member_id = '00000000-0000-0000-0000-000000000171';
insert into public.officers (term_id, member_id, position, section) select id, '00000000-0000-0000-0000-000000000171', '부회장', '회장단' from public.officer_terms where is_current;
insert into public.events (title, starts_at, created_by) values ('남의 전체 일정', now() + interval '1 day', '00000000-0000-0000-0000-00000000000a');
create function pg_temp.can_as(p_position text, p_section text) returns boolean language plpgsql as $$
begin
  update public.officers set position = p_position, section = p_section where member_id = '00000000-0000-0000-0000-000000000171';
  perform pg_temp.as_user('00000000-0000-0000-0000-000000000171');
  return public.can_post_all_events();
end $$;
select pg_temp.check(pg_temp.can_as('회장', '회장단') and pg_temp.can_as('총동문회장', '회장단') and pg_temp.can_as('사무국장', '회장단')
  and pg_temp.can_as('운영이사', '운영부') and pg_temp.can_as(' 재무이사 ', '운영부'), '네 직책은 전체 일정 가능');
select pg_temp.check(not (pg_temp.can_as('수석부회장', '회장단') or pg_temp.can_as('부회장', '회장단') or pg_temp.can_as('회계이사', '운영부') or pg_temp.can_as('총무이사', '운영부')
  or pg_temp.can_as('고문', '고문') or pg_temp.can_as('회장', '동호회') or pg_temp.can_as('4기 단장', '기수 대표')), '다른 직책과 동호회 회장은 안 됨');

select pg_temp.can_as('부회장', '회장단');
set role authenticated;
select pg_temp.expect_error($$insert into public.events (title, starts_at, created_by) values ('부회장 전체', now(), auth.uid())$$, '부회장의 전체 일정');
reset role;
select pg_temp.can_as('사무국장', '회장단');
set role authenticated;
insert into public.events (title, starts_at, created_by) values ('사무국장 전체', now() + interval '1 day', auth.uid());
update public.events set location = '강당' where title in ('사무국장 전체', '남의 전체 일정');
select pg_temp.check((select array_agg(title) from public.events where location = '강당' and title in ('사무국장 전체', '남의 전체 일정')) = '{사무국장 전체}', '내 전체 일정만 고침');
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select pg_temp.check(public.can_post_all_events(), '관리자는 그대로 가능');
select public.start_officer_term(7::smallint);
select pg_temp.as_user('00000000-0000-0000-0000-000000000171');
select pg_temp.expect_error($$insert into public.events (title, starts_at, created_by) values ('임기 뒤', now(), auth.uid())$$, '임기가 끝난 뒤 전체 일정');
reset role;
set role anon;
select pg_temp.expect_error($$select public.can_post_all_events()$$, '로그인 없이 권한 확인');
reset role;
select pg_temp.as_user(null);
\echo EVENT POSITIONS TESTS PASSED
