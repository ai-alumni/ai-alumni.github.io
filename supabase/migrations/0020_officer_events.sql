-- =====================================================================
-- 0020 현재 회장단도 전체 동문 일정 올리기
-- 0018 뒤에 SQL Editor 에서 실행하세요. 화면 배포와 순서는 상관없고, 여러 번 실행해도 괜찮아요.
-- 이 뒤에 0005 나 0009 를 다시 실행하면 일정 규칙이 예전으로 돌아가니, 그때는 이 파일도 다시 실행하세요.
-- =====================================================================

-- 지금 회장단(모든 구분)에 있는 승인된 회원인지. 이름만 적은 임원은 회원과 이어지지 않아 해당되지 않아요.
create or replace function public.is_current_officer() returns boolean
language sql stable security definer set search_path = public as $$
  select public.is_approved() and exists (
    select 1 from public.officers o
      join public.officer_terms t on t.id = o.term_id and t.is_current
      left join public.roster r on r.id = o.roster_id
     where coalesce(o.member_id, r.claimed_by) = auth.uid()
  );
$$;
revoke execute on function public.is_current_officer() from public, anon;
grant execute on function public.is_current_officer() to authenticated;

drop policy if exists events_insert on public.events;
create policy events_insert on public.events for insert to authenticated
  with check (
    public.is_approved() and created_by = auth.uid()
    and (
      (group_id is null and public.is_admin())
      or (group_id is not null and public.is_group_leader(group_id))
      or (group_id is null and cohort is not null and public.in_my_cohort(cohort))
      or (group_id is null and cohort is null and public.is_current_officer())
    )
  );
-- 수정은 여전히 올린 사람과 관리자만(using), 전체 대상으로 두는 것은 관리자와 지금 회장단만
drop policy if exists events_update on public.events;
create policy events_update on public.events for update to authenticated
  using (created_by = auth.uid() or public.is_admin() or (group_id is not null and public.is_group_leader(group_id)))
  with check (
    public.is_admin()
    or (group_id is null and created_by = auth.uid() and cohort is not null and public.in_my_cohort(cohort))
    or (group_id is null and created_by = auth.uid() and cohort is null and public.is_current_officer())
    or (group_id is not null and public.is_group_leader(group_id))
  );
