// 문자 인증번호를 맞게 넣었다는 구글(Firebase)의 확인서를 검사하고 가입을 승인하는 서버 함수 (Supabase Edge Function)
// 비밀값은 따로 필요 없어요. Firebase 프로젝트 ID 는 app_config 의 phone_sms 에서 읽어요.
// SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY 는 Supabase가 자동으로 넣어 줍니다.
import { createClient } from 'npm:@supabase/supabase-js@2'
import { createRemoteJWKSet, jwtVerify } from 'npm:jose@6'

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
}

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } })
}

const googleKeys = createRemoteJWKSet(new URL('https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com'))

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors })
  if (req.method !== 'POST') return json({ error: 'POST 만 받아요' }, 405)

  try {
    // 1) 호출한 사람이 로그인한 사용자인지 확인합니다.
    const userClient = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_ANON_KEY')!, {
      global: { headers: { Authorization: req.headers.get('Authorization') ?? '' } },
    })
    const { data: { user } } = await userClient.auth.getUser()
    if (!user) return json({ error: '로그인이 필요해요' }, 401)

    const { token } = await req.json()
    if (typeof token !== 'string') return json({ error: '인증번호를 다시 받아 주세요' }, 400)

    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!)
    const { data: conf, error: confError } = await admin.from('app_config').select('value').eq('key', 'phone_sms').maybeSingle()
    if (confError) throw confError
    if (!conf) return json({ error: '지금은 문자로 확인할 수 없어요. 다른 방법을 이용해 주세요' }, 400)
    const { projectId } = JSON.parse(conf.value)
    if (!projectId) throw new Error('phone_sms 에 projectId 가 없어요')

    // 2) 우리 Firebase 프로젝트가 서명한 것인지, 10분 안에 문자로 확인한 번호인지 검사합니다.
    let phone: string
    try {
      const { payload } = await jwtVerify(token, googleKeys, {
        algorithms: ['RS256'], audience: projectId, issuer: `https://securetoken.google.com/${projectId}`, requiredClaims: ['sub', 'exp', 'iat'],
      })
      const recent = Date.now() / 1000 - Number(payload.auth_time) < 600
      const provider = (payload.firebase as { sign_in_provider?: string } | undefined)?.sign_in_provider
      if (!recent || provider !== 'phone' || typeof payload.phone_number !== 'string') throw new Error('문자로 확인한 기록이 아니에요')
      phone = payload.phone_number
    } catch (e) {
      console.error(e)
      return json({ error: '확인 시간이 지났어요. 인증번호를 다시 받아 주세요' }, 400)
    }

    // 3) 확인된 번호와 이름이 명단과 맞으면 승인합니다.
    const { data, error } = await admin.rpc('approve_verified_phone', { p_member: user.id, p_phone: phone })
    if (error) return json({ error: error.message }, 400)
    return json(data)
  } catch (e) {
    console.error(e)
    return json({ error: '확인하지 못했어요. 잠시 뒤 인증번호를 다시 받아 주세요' }, 500)
  }
})
