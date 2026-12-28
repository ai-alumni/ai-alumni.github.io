import { useState } from 'react'
import { posts } from './api'
import type { Post } from './types'
import { useAsync } from '../components/ui'

const PAGE = 50

/** 글 목록을 50개씩 늘려 가며 읽어요. enabled 가 false 면 읽지 않고 빈 목록이에요. */
export function usePosts(filter: Omit<Parameters<typeof posts.list>[0], 'limit'>, enabled = true) {
  const key = JSON.stringify([filter, enabled])
  const [page, setPage] = useState({ key, limit: PAGE })
  const limit = page.key === key ? page.limit : PAGE   // 게시판이나 검색어가 바뀌면 처음 50개부터
  // 검색은 list 가 한 번에 200개까지 찾아서 더 보기가 없어요.
  const { data, loading, error } = useAsync<Post[]>(() => (enabled ? posts.list({ ...filter, limit: filter.q ? undefined : limit }) : Promise.resolve([])), [key, limit])
  return {
    data, error,
    loading: loading && limit === PAGE,
    loadingMore: loading && limit > PAGE,
    /** 더 있을 때만 있어요 */
    more: !filter.q && data && data.length >= (loading ? limit - PAGE : limit) ? () => setPage({ key, limit: limit + PAGE }) : undefined,
  }
}
