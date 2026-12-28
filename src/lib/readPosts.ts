// 내가 열어 본 글 번호. 이 기기에만 적고 서버로 보내지 않아요. 그래서 휴대폰에서 읽은 글은 PC 에서는 안 읽은 글로 남아요.
const key = (uid: string) => `read-posts:${uid}`

export function readPosts(uid: string): Set<number> {
  try {
    const ids: unknown = JSON.parse(localStorage.getItem(key(uid)) ?? '[]')
    return new Set(Array.isArray(ids) ? ids : [])
  } catch { return new Set() }
}

export function markRead(uid: string, postId: number) {
  const ids = readPosts(uid)
  if (ids.has(postId)) return
  try { localStorage.setItem(key(uid), JSON.stringify([...ids, postId])) } catch { /* 저장소가 막힌 브라우저에서는 안 읽은 글로 남아요 */ }
}
