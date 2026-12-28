import { Link } from 'react-router-dom'
import { Tag } from '../components/ui'
import { RELEASES, VERSION } from '../lib/releases'

const fmtDay = (date: string) => date.split('-').map(Number).join('. ') + '.'

/** 사이트를 고친 내역. 내용은 src/lib/releases.ts 에 있어요. */
export function Updates() {
  return (
    <div className="max-w-2xl mx-auto px-4 md:px-8 py-6 md:py-10 flex flex-col gap-5 break-keep">
      <Link to="/" className="text-sm">← 돌아가기</Link>
      <div>
        <h1 className="m-0 font-display font-bold text-2xl md:text-3xl">고친 내역</h1>
        <p className="m-0 mt-2 text-[15px] text-ink-soft">지금 버전은 {VERSION}이에요. 사이트를 고칠 때만 버전이 올라가요.</p>
      </div>
      <ol className="m-0 p-0 list-none flex flex-col gap-3">
        {RELEASES.map((r) => (
          <li key={r.version} className="rounded-[16px] bg-paper p-5 md:p-6">
            <div className="flex items-center gap-2">
              <h2 className="m-0 font-display font-bold text-lg">버전 {r.version}</h2>
              {r.version === VERSION && <Tag tone="clay">지금 버전</Tag>}
              <time dateTime={r.date} className="ml-auto text-sm text-muted">{fmtDay(r.date)}</time>
            </div>
            <ul className="m-0 mt-3 pl-5 list-disc text-[15px] leading-relaxed text-ink-soft">
              {r.changes.map((c) => <li key={c}>{c}</li>)}
            </ul>
          </li>
        ))}
      </ol>
    </div>
  )
}
