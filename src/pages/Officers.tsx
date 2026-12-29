import type { ReactNode } from 'react'
import { Link } from 'react-router-dom'
import { officers } from '../lib/api'
import { fmtPrograms } from '../lib/format'
import { DirectoryTabs } from '../components/DirectoryTabs'
import { Avatar, Empty, ErrorText, PageTitle, Spinner, useAsync } from '../components/ui'

/** 총동문회 회장단. 관리자 → 회장단에서 고쳐요. */
export function Officers() {
  const { data, loading, error } = useAsync(async () => {
    const [term, list] = await Promise.all([officers.term(), officers.list()])
    return { term, list: list.filter((o) => o.visible) }
  }, [])
  return (
    <div className="flex flex-col gap-5">
      <DirectoryTabs />
      <PageTitle sub={data && [data.term.label, `${data.term.cohort}기가 맡고 있어요`].filter(Boolean).join(' · ')}>총동문회 회장단</PageTitle>
      <ErrorText error={error} />
      {loading ? <Spinner /> : !data ? null : data.list.length === 0 ? <Empty>회장단 명단을 준비하고 있어요.</Empty> : (
        <ul className="m-0 p-0 list-none grid gap-3 md:grid-cols-2">
          {data.list.map((o) => {
            // 석사 2기·박사 4기처럼 여러 기수면 총동문회를 맡은 기수만 보여요.
            const own = o.programs.filter((p) => p.cohort === data.term.cohort)
            const card: ReactNode = (
              <article className={`bg-paper rounded-[16px] p-4 md:p-5 flex items-center gap-4 h-full ${o.member_id ? 'hover:bg-sand transition' : ''}`}>
                <Avatar name={o.name} path={o.photo_path} size={o.position === '회장' ? 84 : 60} />
                <div className="flex-1 min-w-0">
                  <div className="text-sm font-bold text-ink-soft">{o.position}</div>
                  <div className={`font-bold ${o.position === '회장' ? 'text-[21px]' : 'text-[17px]'}`}>{o.name}</div>
                  <div className="text-sm text-muted">{fmtPrograms(own.length ? own : o.programs, o.cohort)}</div>
                </div>
              </article>
            )
            return (
              <li key={o.id} className={o.position === '회장' ? 'md:col-span-2' : ''}>
                {o.member_id ? <Link to={`/members/${o.member_id}`} className="no-underline text-ink hover:text-ink block h-full">{card}</Link> : card}
              </li>
            )
          })}
        </ul>
      )}
    </div>
  )
}
