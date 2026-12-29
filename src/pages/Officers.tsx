import { Link } from 'react-router-dom'
import { officers } from '../lib/api'
import { fmtPrograms } from '../lib/format'
import { OFFICER_SECTIONS, type Officer, type OfficerTerm } from '../lib/types'
import { DirectoryTabs } from '../components/DirectoryTabs'
import { Avatar, Card, Empty, ErrorText, PageTitle, Spinner, useAsync } from '../components/ui'

/** 석사 2기·박사 4기처럼 여러 기수면 그 회장단을 맡은 기수만 보여요. */
function programsIn(o: Officer, t: OfficerTerm) {
  const own = o.programs.filter((p) => p.cohort === t.cohort)
  return fmtPrograms(own.length ? own : o.programs, o.cohort)
}

const bySection = (list: Officer[]) => OFFICER_SECTIONS
  .map((section) => ({ section, people: list.filter((o) => o.section === section) })).filter((x) => x.people.length > 0)

function OfficerCard({ o, t }: { o: Officer; t: OfficerTerm }) {
  const chair = o.position === '회장'
  const card = (
    <article className={`bg-paper rounded-[16px] p-4 md:p-5 flex items-center gap-4 h-full ${o.member_id ? 'hover:bg-sand transition' : ''}`}>
      <Avatar name={o.name} path={o.photo_path} size={chair ? 84 : 60} />
      <div className="flex-1 min-w-0">
        <div className="text-sm font-bold text-ink-soft">{o.position}</div>
        <div className={`font-bold ${chair ? 'text-[21px]' : 'text-[17px]'}`}>{o.name}</div>
        <div className="text-sm text-muted">{programsIn(o, t)}</div>
      </div>
    </article>
  )
  return (
    <li className={chair ? 'md:col-span-2' : ''}>
      {o.member_id ? <Link to={`/members/${o.member_id}`} className="no-underline text-ink hover:text-ink block h-full">{card}</Link> : card}
    </li>
  )
}

/** 지난 회장단의 직책과 이름. 회장단이 여러 기수로 이루어져서 각 분의 기수도 보여요. */
function PastList({ people }: { people: Officer[] }) {
  return (
    <ul className="m-0 mt-1 p-0 list-none grid gap-x-6 md:grid-cols-2">
      {people.map((o) => (
        <li key={o.id} className="min-h-11 py-1 flex items-center gap-3">
          <span className="w-28 shrink-0 text-sm text-muted">{o.position}</span>
          <span className="flex flex-wrap items-center gap-x-2">
            {o.member_id ? <Link to={`/members/${o.member_id}`} className="font-bold min-h-11 inline-flex items-center">{o.name}</Link> : <span className="font-bold">{o.name}</span>}
            <span className="text-sm text-muted">{fmtPrograms(o.programs, o.cohort)}</span>
          </span>
        </li>
      ))}
    </ul>
  )
}

/** 총동문회 회장단과 지난 회장단. 관리자 → 회장단에서 고쳐요. */
export function Officers() {
  const { data, loading, error } = useAsync(async () => {
    const [terms, all] = await Promise.all([officers.terms(), officers.list()])
    const list = all.filter((o) => o.visible)
    const of = (t: OfficerTerm) => ({ t, list: list.filter((o) => o.term_id === t.id) })
    return {
      now: terms.filter((t) => t.is_current).map(of)[0],
      past: terms.filter((t) => !t.is_current).map(of).filter((x) => x.list.length > 0),   // 사람을 넣기 전인 기는 숨겨요
    }
  }, [])
  const now = data?.now
  return (
    <div className="flex flex-col gap-5">
      <DirectoryTabs />
      <PageTitle sub={now && [now.t.label, `${now.t.cohort}기가 맡고 있어요`].filter(Boolean).join(' · ')}>총동문회 회장단</PageTitle>
      <ErrorText error={error} />
      {loading ? <Spinner /> : !data ? null : !now?.list.length ? <Empty>회장단 명단을 준비하고 있어요.</Empty> : (
        bySection(now.list).map(({ section, people }) => (
          <section key={section} aria-label={section} className="flex flex-col gap-3">
            {section !== '회장단' && <h2 className="m-0 mt-2 text-[19px]">{section}</h2>}
            <ul className="m-0 p-0 list-none grid gap-3 md:grid-cols-2">
              {people.map((o) => <OfficerCard key={o.id} o={o} t={now.t} />)}
            </ul>
          </section>
        ))
      )}
      {!!data?.past.length && (
        <section aria-labelledby="past" className="flex flex-col gap-3 mt-4">
          <h2 id="past" className="m-0 text-[19px]">지난 회장단</h2>
          {data.past.map(({ t, list }) => (
            <Card key={t.id}>
              <h3 className="m-0 text-[17px]">{t.cohort}기 {t.label && <span className="font-sans font-normal text-sm text-muted">{t.label}</span>}</h3>
              <PastList people={list.filter((o) => o.section === '회장단')} />
              {list.some((o) => o.section !== '회장단') && (
                <details className="mt-1">
                  <summary className="cursor-pointer min-h-11 flex items-center text-sm font-bold text-clay-dark">고문, 분과, 기수 대표까지 모두 보기 ({list.length}명)</summary>
                  {bySection(list).filter((x) => x.section !== '회장단').map(({ section, people }) => (
                    <section key={section} aria-label={section} className="mt-2 pt-3 border-t border-line">
                      <h4 className="m-0 text-sm text-ink-soft">{section}</h4>
                      <PastList people={people} />
                    </section>
                  ))}
                </details>
              )}
            </Card>
          ))}
        </section>
      )}
    </div>
  )
}
