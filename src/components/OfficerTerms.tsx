import type { ReactNode } from 'react'
import { useSearchParams } from 'react-router-dom'
import { officers } from '../lib/api'
import type { Officer, OfficerTerm } from '../lib/types'
import { DirectoryTabs } from './DirectoryTabs'
import { Empty, ErrorText, PageTitle, Spinner, useAsync } from './ui'

/** 회장단과 고문 화면의 틀. 위에서 기수를 고르면 그 회장단의 사람만 아래에 보여요. */
export function OfficerTerms({ title, empty, pick, children }:
  { title: string; empty: string; pick: (o: Officer) => boolean; children: (list: Officer[], t: OfficerTerm) => ReactNode }) {
  const { data, loading, error } = useAsync(async () => {
    const [terms, all] = await Promise.all([officers.terms(), officers.list()])
    return terms.map((t) => ({ t, list: all.filter((o) => o.visible && o.term_id === t.id && pick(o)) }))
      .filter((x) => x.t.is_current || x.list.length > 0)   // 사람을 넣기 전인 지난 기는 숨겨요
  }, [])
  // 고른 기수는 주소에 둬요. 프로필을 보고 돌아와도 그대로예요.
  const [params, setParams] = useSearchParams()
  const now = data?.find((x) => String(x.t.id) === params.get('term')) ?? data?.[0]
  return (
    <div className="flex flex-col gap-5">
      <DirectoryTabs />
      <PageTitle>{title}</PageTitle>
      <ErrorText error={error} />
      {loading ? <Spinner /> : !now ? !error && <Empty>{empty}</Empty> : (
        <>
          <div role="group" aria-label="어느 회장단" className="flex overflow-x-auto border-b border-line">
            {data!.map(({ t }) => {
              const on = t.id === now.t.id
              return (
                <button key={t.id} type="button" aria-pressed={on} onClick={() => setParams({ term: String(t.id) }, { replace: true })}
                  className={`shrink-0 min-h-12 px-2.5 md:px-4 border-0 border-b-[3px] bg-transparent cursor-pointer text-[15px] ${on ? 'border-clay text-clay-dark font-bold' : 'border-transparent text-ink-soft hover:text-ink'}`}>
                  {t.cohort}기 회장단
                </button>
              )
            })}
          </div>
          <p className="m-0 text-[15px] text-ink-soft"><b className="text-ink">{now.t.is_current ? '현재 회장단' : '지난 회장단'}</b>{now.t.label && <span className="ml-2">{now.t.label}</span>}</p>
          {now.list.length ? children(now.list, now.t) : <Empty>{empty}</Empty>}
        </>
      )}
    </div>
  )
}
