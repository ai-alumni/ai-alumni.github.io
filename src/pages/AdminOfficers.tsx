import { useState } from 'react'
import { members, officers } from '../lib/api'
import { fmtPrograms } from '../lib/format'
import { COHORTS, OFFICER_SECTIONS, type Officer, type OfficerSection, type OfficerTerm } from '../lib/types'
import { Avatar, Button, Card, Empty, ErrorText, Field, Input, Modal, Select, Spinner, Tag, useAsync } from '../components/ui'

const POSITIONS = ['회장', '수석부회장', '부회장', '사무총장', '사무국장', '운영이사', '재무이사', '총무', '재무', '감사', '고문', '이사']

type Dialog = { kind: 'officer'; term: OfficerTerm; officer: Officer | null } | { kind: 'start' } | { kind: 'past' }

/** 관리자: 지금 회장단과 지난 회장단. 새 회장단을 시작하면 지금 회장단은 지난 회장단으로 남아요. */
export function AdminOfficers() {
  const { data, loading, error, reload } = useAsync(async () => {
    const [terms, list] = await Promise.all([officers.terms(), officers.list()])
    return { terms, list }
  }, [])
  const [dialog, setDialog] = useState<Dialog | null>(null)
  if (!data) return loading ? <Spinner /> : <ErrorText error={error} />
  const now = data.terms.find((t) => t.is_current)
  const past = data.terms.filter((t) => !t.is_current)
  const of = (t: OfficerTerm) => data.list.filter((o) => o.term_id === t.id)
  const close = () => setDialog(null)
  const saved = () => { close(); reload() }
  const section = (t: OfficerTerm) => (
    <TermSection key={t.id} term={t} list={of(t)} canUndo={past.length > 0} onChanged={reload}
      onEdit={(officer) => setDialog({ kind: 'officer', term: t, officer })} />
  )
  return (
    <div className="flex flex-col gap-4">
      <ErrorText error={error} />
      <Card className="flex flex-wrap items-center gap-3">
        <p className="m-0 flex-1 text-sm text-muted min-w-[240px]">승인된 동문이 <b>동문 찾기 → 회장단</b>의 조직도와 <b>고문</b> 탭에서 봐요. 이름과 사진은 명단과 프로필에서 저절로 와요. 직책은 본인에게 알리고 올려 주세요. 다음 기수로 넘어갈 때 <b>새 회장단 시작</b>을 누르면 지금 회장단은 지난 회장단으로 남아요.</p>
        <Button variant="outline" onClick={() => setDialog({ kind: 'start' })}>새 회장단 시작</Button>
      </Card>
      {now && section(now)}
      <div className="flex flex-wrap items-center justify-between gap-3 mt-4">
        <h2 className="m-0 text-[19px]">지난 회장단</h2>
        <Button variant="outline" size="sm" onClick={() => setDialog({ kind: 'past' })}>지난 회장단 추가</Button>
      </div>
      {past.length === 0 ? <Empty>아직 지난 회장단이 없어요.</Empty> : past.map(section)}

      {dialog?.kind === 'officer' && (
        <OfficerForm initial={dialog.officer} term={dialog.term}
          nextOrder={Math.max(0, ...of(dialog.term).map((o) => o.sort_order)) + 10} onClose={close} onSaved={saved} />
      )}
      {dialog?.kind === 'start' && (
        <Modal open onClose={close} title="새 회장단 시작">
          <p className="mt-0 text-sm text-ink-soft">{now ? `지금 ${now.cohort}기 회장단은 지난 회장단으로 남고, 새 회장단은 빈 명단으로 시작해요.` : '새 회장단은 빈 명단으로 시작해요.'} 사이트 관리자 권한은 바뀌지 않으니 회원 탭에서 따로 넘겨 주세요.</p>
          <TermForm cohort={(now?.cohort ?? 0) + 1} submit="시작" onSave={(t) => officers.startTerm(t)} onSaved={saved} />
        </Modal>
      )}
      {dialog?.kind === 'past' && (
        <Modal open onClose={close} title="지난 회장단 추가">
          <TermForm cohort={Math.max(1, (now?.cohort ?? 2) - 1)} submit="추가" onSave={(t) => officers.addPastTerm(t)} onSaved={saved} />
        </Modal>
      )}
    </div>
  )
}

function TermSection({ term, list, canUndo, onChanged, onEdit }:
  { term: OfficerTerm; list: Officer[]; canUndo: boolean; onChanged: () => void; onEdit: (o: Officer | null) => void }) {
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<unknown>(null)
  // 지금 회장단은 사람을 넣기 전에만 취소할 수 있어요. 서버에서도 막아요.
  const removable = term.is_current ? canUndo && list.length === 0 : true
  async function remove() {
    const ask = term.is_current ? `${term.cohort}기 회장단 시작을 취소하고 바로 앞 회장단으로 되돌릴까요?`
      : `지난 ${term.cohort}기 회장단${list.length ? `과 임원 ${list.length}명의 기록을` : '을'} 지울까요? 되돌릴 수 없어요.`
    if (!window.confirm(ask)) return
    setBusy(true); setError(null)
    try { await officers.removeTerm(term.id); onChanged() } catch (e) { setError(e) } finally { setBusy(false) }
  }
  return (
    <Card className="flex flex-col gap-4">
      <h3 className="m-0 text-[17px]">{term.is_current ? '지금 회장단' : `${term.cohort}기 회장단`}</h3>
      <TermForm key={`${term.cohort}${term.label}`} cohort={term.cohort} label={term.label} submit="저장"
        onSave={(t) => officers.updateTerm(term.id, t)} onSaved={onChanged} />
      {list.length === 0 ? <p className="m-0 text-sm text-muted">{term.is_current ? '아직 등록된 회장단이 없어요.' : '아직 사람이 없어서 동문에게는 보이지 않아요.'}</p> : (
        <ul className="m-0 p-0 list-none">
          {OFFICER_SECTIONS.flatMap((x) => list.filter((o) => o.section === x)).map((o) => (
            <li key={o.id} className="flex items-center gap-3 py-3 border-t border-line">
              <Avatar name={o.name} path={o.photo_path} size={44} />
              <div className="flex-1 min-w-0">
                <div className="font-bold">{o.position} {o.name}</div>
                <div className="text-sm text-muted">{o.cohort ? `${fmtPrograms(o.programs, o.cohort)}${o.member_id ? '' : ', 가입 전'}` : '명단에 없는 분'}{o.section !== '회장단' && ` · ${o.section}`}</div>
                {!o.visible && <Tag>동문에게 안 보임</Tag>}
              </div>
              <Button variant="outline" size="sm" onClick={() => onEdit(o)}>수정</Button>
            </li>
          ))}
        </ul>
      )}
      <ErrorText error={error} />
      <div className="flex flex-wrap gap-2">
        <Button variant={term.is_current ? 'primary' : 'outline'} size="sm" onClick={() => onEdit(null)}>사람 추가</Button>
        <span className="flex-1" />
        {removable && <Button variant="ghost" size="sm" disabled={busy} onClick={remove}>{term.is_current ? '시작 취소' : '이 기록 지우기'}</Button>}
      </div>
    </Card>
  )
}

function TermForm({ cohort: c0, label: l0 = null, submit, onSave, onSaved }:
  { cohort: number; label?: string | null; submit: string; onSave: (t: { cohort: number; label: string | null }) => Promise<void>; onSaved: () => void }) {
  const [cohort, setCohort] = useState(c0)
  const [label, setLabel] = useState(l0 ?? '')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<unknown>(null)
  const same = submit === '저장' && cohort === c0 && label.trim() === (l0 ?? '')
  async function save() {
    setBusy(true); setError(null)
    try { await onSave({ cohort, label: label.trim() || null }); onSaved() } catch (e) { setError(e) } finally { setBusy(false) }
  }
  return (
    <div className="flex flex-col gap-3">
      <form className="flex flex-col md:flex-row md:items-end gap-3" onSubmit={(e) => { e.preventDefault(); save() }}>
        <Field label="맡은 기수">
          <Select value={cohort} onChange={(e) => setCohort(Number(e.target.value))}>
            {[...new Set([...COHORTS, c0])].map((c) => <option key={c} value={c}>{c}기</option>)}
          </Select>
        </Field>
        <div className="flex-1"><Field label="임기 (선택)"><Input maxLength={60} value={label} placeholder="예: 2027년 1월 ~ 12월" onChange={(e) => setLabel(e.target.value)} /></Field></div>
        <Button disabled={busy || same}>{submit}</Button>
      </form>
      <ErrorText error={error} />
    </div>
  )
}

function OfficerForm({ initial, term, nextOrder, onClose, onSaved }:
  { initial: Officer | null; term: OfficerTerm; nextOrder: number; onClose: () => void; onSaved: () => void }) {
  // 가입한 회원과 가입 전 명단을 한 목록으로. 회원은 명단 줄이 있으면 명단으로 저장해요(계정을 옮겨도 이어지게).
  const people = useAsync(async () => {
    if (initial) return []
    const [joined, waiting] = await Promise.all([members.directory(), members.rosterPreview()])
    return [
      ...joined.map((m) => ({ key: `m${m.id}`, name: m.name, cohort: m.cohort, programs: m.programs, joined: true })),
      ...waiting.map((p) => ({ key: `r${p.roster_id}`, name: p.name, cohort: p.cohort, programs: p.programs, joined: false })),
    ].sort((a, b) => a.name.localeCompare(b.name, 'ko'))
  }, [])
  const [inCohort, setInCohort] = useState(term.cohort)   // 0 이면 모든 기수
  const [who, setWho] = useState('')   // m회원, r명단, other 는 이름을 직접 적기
  const [name, setName] = useState('')
  const [position, setPosition] = useState(initial?.position ?? '')
  const [section, setSection] = useState<OfficerSection>(initial?.section ?? '회장단')
  const [order, setOrder] = useState(initial?.sort_order ?? nextOrder)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<unknown>(null)
  const [confirmDelete, setConfirmDelete] = useState(false)
  const options = (people.data ?? []).filter((p) => !inCohort || p.cohort === inCohort || p.programs?.some((x) => x.cohort === inCohort))

  async function run(fn: () => Promise<void>) {
    setBusy(true); setError(null)
    try { await fn(); onSaved() } catch (e) { setError(e); setBusy(false) }
  }
  const save = () => run(async () => {
    const row = { section, position: position.trim(), sort_order: order }
    if (initial) return officers.update(initial.id, row)
    const base = { ...row, term_id: term.id }
    if (who === 'other') return officers.create({ ...base, roster_id: null, member_id: null, name: name.trim() })
    const id = who.slice(1)
    const roster_id = who[0] === 'r' ? Number(id) : await officers.rosterIdOf(id)
    await officers.create({ ...base, roster_id, member_id: roster_id ? null : id, name: null })
  })

  return (
    <Modal open onClose={onClose} title={initial ? `${initial.name}님 직책 수정` : `${term.cohort}기 회장단에 추가`}>
      <form className="flex flex-col gap-4" onSubmit={(e) => { e.preventDefault(); save() }}>
        {!initial && (people.loading ? <Spinner /> : (
          <div className="grid grid-cols-[110px_1fr] gap-3">
            <Field label="기수">
              <Select value={inCohort} onChange={(e) => { setInCohort(Number(e.target.value)); setWho('') }}>
                <option value={0}>전체</option>
                {COHORTS.map((c) => <option key={c} value={c}>{c}기</option>)}
              </Select>
            </Field>
            <Field label="이름">
              <Select required value={who} onChange={(e) => setWho(e.target.value)}>
                <option value="">고르세요</option>
                <option value="other">명단에 없는 분</option>
                {options.map((p) => <option key={p.key} value={p.key}>{p.name} ({fmtPrograms(p.programs, p.cohort)}{p.joined ? '' : ', 가입 전'})</option>)}
              </Select>
            </Field>
          </div>
        ))}
        <ErrorText error={people.error} />
        {who === 'other' && (
          <Field label="적을 이름" hint="명단에 있는 분은 위에서 골라 주세요. 그래야 프로필과 이어지고, 탈퇴하면 저절로 빠져요.">
            <Input required maxLength={40} value={name} onChange={(e) => setName(e.target.value)} />
          </Field>
        )}
        <Field label="구분" hint="고문은 고문 탭에, 나머지는 회장단 조직도의 제자리에 보여요. 기수 대표의 직책은 4기 총무처럼 기수부터 적어 주세요.">
          <Select value={section} onChange={(e) => setSection(e.target.value as OfficerSection)}>
            {OFFICER_SECTIONS.map((x) => <option key={x} value={x}>{x}</option>)}
          </Select>
        </Field>
        <Field label="직책" hint="목록에서 고르거나 직접 적어요.">
          <Input required maxLength={30} list="officer-positions" value={position} onChange={(e) => setPosition(e.target.value)} />
        </Field>
        <datalist id="officer-positions">{POSITIONS.map((p) => <option key={p} value={p} />)}</datalist>
        <Field label="보이는 순서" hint="숫자가 작을수록 앞에 보여요.">
          <Input type="number" className="max-w-28" value={order} onChange={(e) => setOrder(Number(e.target.value) || 0)} />
        </Field>
        <ErrorText error={error} />
        <div className="flex flex-wrap items-center gap-2">
          <Button disabled={busy || !position.trim() || (!initial && (!who || (who === 'other' && !name.trim())))}>{initial ? '저장' : '추가'}</Button>
          <Button type="button" variant="ghost" onClick={onClose}>취소</Button>
          <span className="flex-1" />
          {initial && (confirmDelete
            ? <Button type="button" variant="danger" size="sm" disabled={busy} onClick={() => run(() => officers.remove(initial.id))}>정말 빼기</Button>
            : <Button type="button" variant="outline" size="sm" onClick={() => setConfirmDelete(true)}>회장단에서 빼기</Button>)}
        </div>
      </form>
    </Modal>
  )
}
