import { useState } from 'react'
import { useNavigationType } from 'react-router-dom'
import { posts } from './api'
import type { Post } from './types'
import { useAsync } from '../components/ui'

const PAGE = 50
/** 목록마다 더 보기로 늘려 둔 개수. 글을 읽고 뒤로 오면 그만큼 다시 보여요. */
const opened = new Map<string, number>()

/** 글 목록을 50개씩 늘려 가며 읽어요. enabled 가 false 면 읽지 않고 빈 목록이에요. */
export function usePosts(filter: Omit<Parameters<typeof posts.list>[0], 'limit'>, enabled = true) {
  const key = JSON.stringify([filter, enabled])
  const back = useNavigationType() === 'POP'
  const first = (k: string) => ({ key: k, limit: (back && opened.get(k)) || PAGE, grown: false })
  const [state, setState] = useState(() => first(key))
  const page = state.key === key ? state : first(key)
  if (page !== state) setState(page)   // 게시판이나 검색어가 바뀌면 처음 개수부터
  const { limit, grown } = page
  // 검색은 list 가 한 번에 200개까지 찾아서 더 보기가 없어요.
  const { data, loading, error } = useAsync<Post[]>(() => (enabled ? posts.list({ ...filter, limit: filter.q ? undefined : limit }) : Promise.resolve([])), [key, limit])
  return {
    data, error,
    loading: loading && !grown,
    loadingMore: loading && grown,
    /** 더 있을 때만 있어요 */
    more: !filter.q && data && data.length >= (loading ? limit - PAGE : limit)
      ? () => { opened.set(key, limit + PAGE); setState({ key, limit: limit + PAGE, grown: true }) } : undefined,
  }
}
