import { useEffect, useState } from 'react'
import { auth, signup } from '../lib/api'
import { useSession } from '../lib/session'
import { COHORTS, type ConsentChoice, type Degree, type PhoneCheck, type SignupHint } from '../lib/types'
import { sendSms } from '../lib/phoneSms'
import { NO_CONSENT, TERMS_VERSION, requiredOk } from '../lib/legal'
import { ConsentForm } from '../components/ConsentForm'
import { Button, Card, ErrorText, Field, Input, Segmented, Select, Textarea } from '../components/ui'

type Method = 'choose' | 'sms' | 'code' | 'invite' | 'manual'

function Steps({ step }: { step: number }) {
  return (
    <div>
      <div className="flex justify-end text-sm text-muted">{step} / 3 단계</div>
      <div className="grid grid-cols-3 gap-1.5 mt-1">
        {[1, 2, 3].map((i) => <span key={i} className={`h-1.5 rounded-full ${i <= step ? 'bg-clay' : 'bg-line'}`} />)}
      </div>
    </div>
  )
}

export function Onboarding() {
  const { member, refresh, session } = useSession()
  const [name, setName] = useState(member?.name ?? '')
  const [cohort, setCohort] = useState<number>(member?.cohort ?? 0)   // 0: 아직 안 고름
  const [degree, setDegree] = useState<Degree>('master')
  const [consent, setConsent] = useState<ConsentChoice>(NO_CONSENT)
  const [method, setMethod] = useState<Method>('choose')
  const [masked, setMasked] = useState<string | null>(null)
  const [editing, setEditing] = useState(false)   // 이름·기수를 잘못 적어 다시 고치는 중
  const [hint, setHint] = useState<SignupHint | null>(null)   // null: 아직 확인 전
  const [phone, setPhone] = useState('')
  const [smsOn, setSmsOn] = useState(false)
  const [confirmSms, setConfirmSms] = useState<Awaited<ReturnType<typeof sendSms>> | null>(null)   // 보낸 문자의 인증번호를 확인하는 함수
  const [taken, setTaken] = useState<string | null>(null)   // 이미 가입한 계정의 가린 이메일
  const [code, setCode] = useState('')
  const [note, setNote] = useState(member?.request_note ?? '')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<unknown>(null)
  const [info, setInfo] = useState<string | null>(null)

  const consented = member?.consent_version === TERMS_VERSION && !!member.consent_at
  const step1Done = consented && !!member?.name && !!member?.cohort && !editing

  // 승인을 기다리는 동안 20초마다, 그리고 화면으로 돌아올 때 결과를 확인해요.
  const waiting = member?.status === 'pending' && !!member.request_note
  useEffect(() => {
    if (!waiting) return
    const look = () => {
      if (document.visibilityState !== 'visible') return
      signup.bootstrap().then((m) => { if (m.status !== 'pending') return refresh() }).catch(() => { /* 연결이 끊기면 다음 차례에 */ })
    }
    const timer = setInterval(look, 20_000)
    document.addEventListener('visibilitychange', look)
    return () => { clearInterval(timer); document.removeEventListener('visibilitychange', look) }
  }, [waiting, refresh])

  // 명단의 전화번호와 이메일을 가려서 보여 줘요.
  const choosing = step1Done && method === 'choose' && member?.status === 'pending' && !member.request_note
  useEffect(() => {
    if (!choosing) return
    let on = true
    setHint(null)
    Promise.all([signup.hint(), signup.smsOn()]).then(([h, s]) => { if (on) { setSmsOn(s); setHint(h) } }).catch((e) => { if (on) { setHint({ phone: null, email: null }); setError(e) } })
    return () => { on = false }
  }, [choosing, member?.name, member?.cohort])

  async function run(fn: () => Promise<void>) {
    setBusy(true); setError(null); setInfo(null)
    try { await fn() } catch (e) { setError(e) } finally { setBusy(false) }
  }

  const phoneResult = async (r: PhoneCheck) => {
    if (r.result === 'approved') return refresh()
    if (r.result === 'taken') { setMethod('choose'); return setTaken(r.email ?? '다른 이메일') }
    throw new Error(r.result === 'locked'
      ? '오늘은 더 확인할 수 없어요. 내일 다시 하거나 다른 방법을 이용해 주세요'
      : '이름과 전화번호가 명단과 맞지 않아요. 이름과 번호를 다시 확인해 주세요. 하루에 5번까지 넣을 수 있어요')
  }
  /** 번호가 명단과 맞으면 바로 가입되거나, 문자 인증이 켜져 있으면 인증번호를 보내요. */
  const checkPhone = async () => {
    const r = await signup.verifyPhone(phone)
    if (r.result !== 'sms') return phoneResult(r)
    const confirm = await sendSms(r.config, r.to)
    setConfirmSms(() => confirm); setCode(''); setMethod('sms')
  }

  const shell = (step: number, body: React.ReactNode, errorBelow = true) => (
    <div className="min-h-dvh bg-cream flex justify-center p-6">
      <div className="w-full max-w-[440px] flex flex-col gap-5">
        <Steps step={step} />
        {body}
        {errorBelow && <ErrorText error={error} />}
        {info && <p className="text-sm text-forest bg-forest-soft rounded-[12px] px-3 py-2">{info}</p>}
        <div className="flex-1" />
        <div className="flex justify-between text-sm text-muted">
          <span>{session?.user.email}</span>
          <button className="cursor-pointer text-clay-dark" onClick={() => auth.signOut()}>로그아웃</button>
        </div>
      </div>
    </div>
  )

  if (!member) return shell(1, <ErrorText error="회원 정보를 불러오지 못했어요. 새로고침해 주세요." />)

  if (member.status === 'withdrawn') {
    return shell(3, <Card tone="sand"><h1 className="font-display font-bold text-2xl m-0">지금은 쓰지 않는 계정이에요</h1><p className="mt-2 text-muted">새 계정으로 옮겼다면 그 이메일로 로그인해 주세요. 궁금한 점은 관리자에게 문의해 주세요.</p></Card>)
  }

  if (member.status === 'suspended') {
    return shell(3, <Card tone="sand"><h1 className="font-display font-bold text-2xl m-0">이용이 정지된 계정이에요</h1><p className="mt-2 text-muted">관리자에게 문의해 주세요.</p></Card>)
  }

  if (!step1Done) {
    const submit = () => run(async () => {
      if (!consented) await signup.consent(TERMS_VERSION, consent)
      await signup.submit(name, cohort, true, degree)
      await refresh()
      setEditing(false); setTaken(null)
    })
    return shell(1, (
      <form className="flex flex-col gap-4" onSubmit={(e) => { e.preventDefault(); submit() }}>
        <h1 className="m-0 font-display font-bold text-[28px] leading-snug">{editing ? <>이름과 기수를<br />고쳐 주세요</> : <>처음 오셨군요.<br />이름과 기수를 알려 주세요</>}</h1>
        <Field label="이름 (명단에 올라간 이름)"><Input required value={name} onChange={(e) => setName(e.target.value)} autoComplete="name" /></Field>
        <Field label="기수">
          <Select required value={cohort || ''} onChange={(e) => setCohort(Number(e.target.value))}>
            <option value="" disabled>기수를 골라 주세요</option>
            {COHORTS.map((c) => <option key={c} value={c}>{c}기</option>)}
          </Select>
        </Field>
        <div className="flex flex-col gap-1.5">
          <span className="text-sm text-ink-soft">과정</span>
          <Segmented label="과정" value={degree} onChange={setDegree} options={[{ value: 'master', label: '석사' }, { value: 'phd', label: '박사' }]} />
          <span className="text-[13px] text-muted">석사 뒤 박사를 하셨다면 박사 기수와 박사를 골라 주세요. 석사 기수는 운영진이 함께 이어 드려요.</span>
        </div>
        {!consented && <ConsentForm value={consent} onChange={setConsent} />}
        <Button size="lg" disabled={busy || (!consented && !requiredOk(consent)) || !name.trim() || !cohort}>{consented ? '다음' : '동의하고 다음'}</Button>
      </form>
    ))
  }

  if (member.request_note && member.status === 'pending' && method === 'choose') {
    return shell(3, (
      <>
        <h1 className="m-0 font-display font-bold text-[28px] leading-snug">관리자 확인을<br />기다리고 있어요</h1>
        <p className="text-[15px] text-muted leading-relaxed">{member.name}님({member.cohort}기)의 승인 요청이 접수됐어요. 승인되면 이 화면이 자동으로 바뀌어요. 그사이 초대 코드를 받았다면 바로 입력할 수 있어요.</p>
        <Card tone="sand"><p className="m-0 text-sm text-ink-soft">남긴 메모: {member.request_note}</p></Card>
        <Button variant="outline" onClick={() => setMethod('invite')}>초대 코드 입력</Button>
        <Button variant="ghost" onClick={() => run(refresh)}>승인됐는지 다시 확인</Button>
      </>
    ))
  }

  if (member.status === 'rejected' && method === 'choose') {
    return shell(3, (
      <>
        <h1 className="m-0 font-display font-bold text-[28px] leading-snug">가입이 승인되지 않았어요</h1>
        <p className="text-muted">전에 가입한 적이 있다면 로그아웃한 뒤 그때 쓴 이메일로 로그인해 보세요. 처음이라면 관리자에게 초대 코드를 요청해 주세요.</p>
        <Button variant="outline" onClick={() => setMethod('invite')}>초대 코드 입력</Button>
      </>
    ))
  }

  if (method === 'choose' && taken) {
    return shell(2, (
      <>
        <h1 className="m-0 font-display font-bold text-[28px] leading-snug">이미 가입한<br />계정이 있어요</h1>
        <p className="m-0 text-[15px] leading-relaxed">이 전화번호로 가입한 이메일은 <b className="break-all">{taken}</b>이에요. 그 이메일로 로그인해 주세요.</p>
        <Button size="lg" onClick={() => auth.signOut()}>그 이메일로 로그인하기</Button>
        <Card tone="sand">
          <div className="font-bold">그 이메일을 쓸 수 없거나 내 계정이 아닌가요?</div>
          <p className="mt-1.5 mb-3 text-sm text-ink-soft leading-relaxed">관리자가 확인하고 지금 계정으로 옮겨 드려요.</p>
          <Button variant="outline" onClick={() => { setNote('이미 가입한 계정이 있다고 나와요. 지금 계정으로 옮겨 주세요.'); setMethod('manual') }}>관리자에게 요청</Button>
        </Card>
        <button className="text-sm text-muted cursor-pointer text-left" onClick={() => setTaken(null)}>← 다른 방법</button>
      </>
    ))
  }

  if (method === 'choose') {
    return shell(2, (
      <>
        <h1 className="m-0 font-display font-bold text-[28px] leading-snug">전화번호로<br />동문인지 확인할게요</h1>
        <p className="m-0 text-[15px] text-muted leading-relaxed">{member.name}님({member.cohort}기) <button className="text-clay-dark cursor-pointer underline" onClick={() => { setName(member.name); setCohort(member.cohort ?? 0); setError(null); setEditing(true) }}>이름·기수 고치기</button></p>
        {!hint ? <p className="m-0 text-sm text-muted">명단을 확인하고 있어요…</p> : (
          <form className="flex flex-col gap-3" onSubmit={(e) => {
            e.preventDefault()
            run(checkPhone)
          }}>
            {hint.phone && <p className="m-0 text-[15px]">명단에 등록된 번호는 <b className="whitespace-nowrap">{hint.phone}</b>이에요. 전체 번호를 넣어 주세요.</p>}
            <Field label="휴대전화 번호" hint="번호가 바뀌었다면 재학 때 쓰던 번호를 넣어 보세요.">
              <Input type="tel" inputMode="tel" autoComplete="tel-national" required value={phone} placeholder="010-0000-0000" maxLength={20} onChange={(e) => setPhone(e.target.value)} />
            </Field>
            {smsOn && <p className="m-0 text-[13px] text-muted leading-relaxed">인증 문자는 구글(미국)을 거쳐 보내요. 누르면 이 번호가 문자를 보내는 데 쓰이고, 확인이 끝나면 지워 달라고 구글에 요청해요. 원하지 않으면 아래 다른 방법을 이용해 주세요.</p>}
            <ErrorText error={error} />
            <Button size="lg" disabled={busy || phone.replace(/\D/g, '').length < 10}>{smsOn ? '인증번호 받기' : '확인하고 가입하기'}</Button>
          </form>
        )}
        {hint?.email && (
          <Card>
            <div className="font-bold">이메일로도 확인할 수 있어요</div>
            <p className="mt-1.5 mb-3 text-sm text-ink-soft leading-relaxed">명단에 등록된 이메일은 <b className="break-all">{hint.email}</b>이에요.</p>
            <Button variant="outline" disabled={busy}
              onClick={() => run(async () => { setMasked(await signup.sendRosterCode(member.name, member.cohort!)); setMethod('code') })}>이 이메일로 코드 받기</Button>
          </Card>
        )}
        <Card tone="sand">
          <div className="font-bold">확인이 안 되나요?</div>
          <p className="mt-1.5 mb-3 text-sm text-ink-soft leading-relaxed">전에 가입한 적이 있다면 로그아웃한 뒤 그때 쓴 이메일로 로그인해 보세요. 처음이라면 초대 코드를 넣거나 관리자에게 요청해 주세요.</p>
          <div className="flex flex-wrap gap-2">
            <Button variant="outline" onClick={() => setMethod('invite')}>초대 코드 입력</Button>
            <Button variant="outline" onClick={() => setMethod('manual')}>관리자에게 요청</Button>
          </div>
        </Card>
      </>
    ), false)
  }

  if (method === 'sms' && confirmSms) {
    return shell(2, (
      <form className="flex flex-col gap-4" onSubmit={(e) => { e.preventDefault(); run(async () => phoneResult(await confirmSms(code, signup.verifyPhoneToken))) }}>
        <h1 className="m-0 font-display font-bold text-[28px] leading-snug">문자로 받은 번호를<br />입력해 주세요</h1>
        <p className="m-0 text-[15px] text-muted"><b className="whitespace-nowrap">{phone}</b> 번호로 6자리 인증번호를 보냈어요.</p>
        <Field label="인증번호">
          <Input inputMode="numeric" autoComplete="one-time-code" maxLength={6} required value={code}
            onChange={(e) => setCode(e.target.value.replace(/\D/g, ''))} className="text-center text-2xl tracking-[0.5em]" />
        </Field>
        <ErrorText error={error} />
        <Button size="lg" disabled={busy || code.length !== 6}>확인하고 가입하기</Button>
        <div className="flex justify-between text-sm">
          <button type="button" className="cursor-pointer text-muted" onClick={() => { setMethod('choose'); setCode(''); setError(null) }}>← 번호 고치기, 다른 방법</button>
          <button type="button" className="cursor-pointer text-clay-dark" disabled={busy} onClick={() => run(async () => { await checkPhone(); setInfo('인증번호를 다시 보냈어요') })}>문자 다시 받기</button>
        </div>
      </form>
    ), false)
  }

  if (method === 'code') {
    return shell(2, (
      <form className="flex flex-col gap-4" onSubmit={(e) => {
        e.preventDefault()
        run(async () => {
          const ok = await signup.verifyRosterCode(code)
          if (!ok) throw new Error('코드가 맞지 않아요. 다시 확인해 주세요')
          await refresh()
        })
      }}>
        <h1 className="m-0 font-display font-bold text-[28px] leading-snug">인증 코드를<br />입력해 주세요</h1>
        <p className="text-[15px] text-muted">명단에 등록된 <b>{masked}</b>으로 6자리 코드를 보냈어요. 10분 동안 유효해요.</p>
        <Field label="인증 코드">
          <Input inputMode="numeric" autoComplete="one-time-code" maxLength={6} required value={code}
            onChange={(e) => setCode(e.target.value.replace(/\D/g, ''))} className="text-center text-2xl tracking-[0.5em]" />
        </Field>
        <div className="flex justify-between text-sm">
          <button type="button" className="cursor-pointer text-muted" onClick={() => setMethod('choose')}>← 다른 방법</button>
          <button type="button" className="cursor-pointer text-clay-dark" disabled={busy}
            onClick={() => run(async () => { setMasked(await signup.sendRosterCode(member.name, member.cohort!)); setInfo('코드를 다시 보냈어요') })}>코드 다시 받기</button>
        </div>
        <p className="text-xs text-muted text-center">연락처는 기본 비공개예요. 가입 뒤 프로필에서 공개 범위를 고를 수 있어요.</p>
        <Button size="lg" disabled={busy || code.length !== 6}>확인하고 계속하기</Button>
      </form>
    ))
  }

  if (method === 'invite') {
    return shell(2, (
      <form className="flex flex-col gap-4" onSubmit={(e) => {
        e.preventDefault()
        run(async () => {
          const ok = await signup.redeemInvite(code)
          if (!ok) throw new Error('사용할 수 없는 코드예요. 이미 썼거나 7일이 지났을 수 있어요')
          await refresh()
        })
      }}>
        <h1 className="m-0 font-display font-bold text-[28px] leading-snug">초대 코드를<br />입력해 주세요</h1>
        <p className="text-[15px] text-muted">관리자에게 받은 8자리 코드예요. 예: ABCD-2345</p>
        <Field label="초대 코드">
          <Input required value={code} autoCapitalize="characters" maxLength={9}
            onChange={(e) => setCode(e.target.value.toUpperCase())} className="text-center text-2xl tracking-[0.2em]" />
        </Field>
        <button type="button" className="text-sm cursor-pointer text-muted text-left" onClick={() => { setMethod('choose'); setCode('') }}>← 다른 방법</button>
        <Button size="lg" disabled={busy || code.replace('-', '').length < 8}>확인하고 계속하기</Button>
      </form>
    ))
  }

  return shell(2, (
    <form className="flex flex-col gap-4" onSubmit={(e) => { e.preventDefault(); run(async () => { await signup.requestManual(`전화 ${phone.trim()} · ${note.trim()}`); await refresh(); setMethod('choose') }) }}>
      <h1 className="m-0 font-display font-bold text-[28px] leading-snug">관리자에게<br />승인을 요청할게요</h1>
      <p className="text-[15px] text-muted">관리자가 동문인지 확인할 수 있도록 짧게 적어 주세요.</p>
      <Field label="연락받을 휴대전화 번호">
        <Input type="tel" inputMode="tel" autoComplete="tel-national" required value={phone} placeholder="010-0000-0000" maxLength={20} onChange={(e) => setPhone(e.target.value)} />
      </Field>
      <Field label="메모" hint="예: 3기 김OO입니다. 졸업 후 이메일이 바뀌었어요.">
        <Textarea required value={note} maxLength={400} onChange={(e) => setNote(e.target.value)} />
      </Field>
      <button type="button" className="text-sm cursor-pointer text-muted text-left" onClick={() => setMethod('choose')}>← 다른 방법</button>
      <Button size="lg" disabled={busy || !note.trim() || phone.replace(/\D/g, '').length < 10}>승인 요청 보내기</Button>
    </form>
  ))
}
