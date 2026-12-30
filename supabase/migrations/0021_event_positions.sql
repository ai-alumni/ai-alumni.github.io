-- =====================================================================
-- 0021 전체 동문 일정은 관리자와 현재 회장단의 네 직책만
-- 총동문회장, 운영이사, 재무이사, 사무국장. 0020 의 "현재 회장단 전체"를 좁혀요.
-- 0020 뒤에 SQL Editor 에서 실행하세요. 여러 번 실행해도 괜찮아요. 이 뒤에 0020 을 다시 실행하지는 마세요.
-- =====================================================================
begin;

-- 직책은 관리자 → 회장단에 적은 글자로 봐요. 동호회 회장 같은 다른 구분은 해당되지 않아요.
create or replace function public.can_post_all_events() returns boolean
language sql stable security definer set search_path = public as $$
  select public.is_admin() or (public.is_approved() and exists (
    select 1 from public.officers o
      join public.officer_terms t on t.id = o.term_id and t.is_current
      left join public.roster r on r.id = o.roster_id
     where coalesce(o.member_id, r.claimed_by) = auth.uid()
       and o.section in ('회장단', '운영부')
       and trim(o.position) in ('회장', '총동문회장', '운영이사', '재무이사', '사무국장')
  ));
$$;
revoke execute on function public.can_post_all_events() from public, anon;
grant execute on function public.can_post_all_events() to authenticated;

drop policy if exists events_insert on public.events;
create policy events_insert on public.events for insert to authenticated
  with check (
    public.is_approved() and created_by = auth.uid()
    and (
      (group_id is null and public.is_admin())
      or (group_id is not null and public.is_group_leader(group_id))
      or (group_id is null and cohort is not null and public.in_my_cohort(cohort))
      or (group_id is null and cohort is null and public.can_post_all_events())
    )
  );
-- 수정은 여전히 올린 사람과 관리자만(using)
drop policy if exists events_update on public.events;
create policy events_update on public.events for update to authenticated
  using (created_by = auth.uid() or public.is_admin() or (group_id is not null and public.is_group_leader(group_id)))
  with check (
    public.is_admin()
    or (group_id is null and created_by = auth.uid() and cohort is not null and public.in_my_cohort(cohort))
    or (group_id is null and created_by = auth.uid() and cohort is null and public.can_post_all_events())
    or (group_id is not null and public.is_group_leader(group_id))
  );
drop function if exists public.is_current_officer();

commit;
