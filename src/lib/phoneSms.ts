import type { Auth } from 'firebase/auth'
import type { SmsConfig } from './types'

// 가입할 때 전화번호로 인증번호를 보내고 확인하는 부분. 구글 Firebase 를 써요.
// 문자 인증을 할 때만 불러와서, 평소 화면은 무거워지지 않아요.
let auth: Auth | null = null

const RULES: Record<string, string> = {
  'auth/invalid-verification-code': '인증번호가 맞지 않아요. 다시 확인해 주세요',
  'auth/missing-verification-code': '인증번호를 넣어 주세요',
  'auth/code-expired': '인증번호 시간이 지났어요. 다시 받아 주세요',
  'auth/too-many-requests': '문자를 너무 많이 요청했어요. 몇 시간 뒤에 다시 하거나 다른 방법을 이용해 주세요',
  'auth/network-request-failed': '인터넷 연결을 확인하고 다시 시도해 주세요',
}
const fail = (e: unknown, what: string) => {
  const code = (e as { code?: string }).code ?? ''
  return new Error(RULES[code] ?? `${what} 잠시 뒤 다시 하거나 다른 방법을 이용해 주세요${code ? ` (${code})` : ''}`)
}

/** 문자를 보내고, 인증번호를 확인하는 함수를 돌려줍니다. 그 함수는 구글의 확인서를 submit 에 넘기고, 끝나면 구글에 남은 번호를 지워요. */
export async function sendSms(config: SmsConfig, to: string) {
  const fb = await import('firebase/auth')
  if (!auth) {
    const { initializeApp } = await import('firebase/app')
    // 확인서를 기기에 저장하지 않아요.
    auth = fb.initializeAuth(initializeApp(config), { persistence: fb.inMemoryPersistence })
    auth.languageCode = 'ko'
  }
  // 로봇이 아닌지 확인하는 reCAPTCHA. 보낼 때마다 새로 만들어야 다시 보내기가 돼요.
  const box = document.body.appendChild(document.createElement('div'))
  const robot = new fb.RecaptchaVerifier(auth, box, { size: 'invisible' })
  let sent
  try {
    sent = await fb.signInWithPhoneNumber(auth, to, robot)
  } catch (e) {
    throw fail(e, '문자를 보내지 못했어요.')
  } finally {
    robot.clear()
    box.remove()
  }
  return async <T>(code: string, submit: (token: string) => Promise<T>): Promise<T> => {
    let user
    try { user = (await sent.confirm(code)).user } catch (e) { throw fail(e, '확인하지 못했어요.') }
    try { return await submit(await user.getIdToken()) } finally { await user.delete().catch(() => { /* 못 지워도 가입은 끝나요 */ }) }
  }
}
