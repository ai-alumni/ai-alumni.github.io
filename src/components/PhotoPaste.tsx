import { useEffect, useRef, useState } from 'react'
import { flushSync } from 'react-dom'
import { canReadClipboard, pastedPhotos, readClipboardPhotos } from '../lib/clipboard'
import { detectPlatform } from '../lib/platform'

/**
 * 복사한 사진 붙여넣기. 이 버튼이 있는 화면에서는 Cmd+V·Ctrl+V 도 받아요.
 * 아이폰·아이패드는 버튼을 누르면 붙여넣을 칸을 열고 진짜 붙여넣기를 실행해요. 그래야 사진 앱의 사진이 와요.
 * 클립보드를 읽지 못하는 브라우저에서는 버튼만 숨겨요. 한 화면에 하나만 둬요.
 */
export function PhotoPaste({ onPaste, disabled = false, className, label = '사진 붙여넣기' }: {
  onPaste: (photos: File[]) => void; disabled?: boolean; className: string; label?: string
}) {
  const [error, setError] = useState('')
  const [{ os }] = useState(() => detectPlatform())
  const ios = os === 'ios' || os === 'ipados'
  const [boxOpen, setBoxOpen] = useState(false)
  const box = useRef<HTMLDivElement>(null)
  const latest = useRef({ onPaste, disabled })
  useEffect(() => { latest.current = { onPaste, disabled } })

  const take = (photos: File[]) => {
    if (latest.current.disabled) return
    setError('')
    setBoxOpen(false)
    latest.current.onPaste(photos)
  }

  useEffect(() => {
    // 본문 편집기가 글자로 바꿔 넣기 전에 먼저 받아요 (capture).
    const h = (e: ClipboardEvent) => {
      const photos = pastedPhotos(e, box.current)
      if (!photos.length) return
      e.preventDefault()
      e.stopPropagation()
      take(photos)
    }
    document.addEventListener('paste', h, true)
    return () => document.removeEventListener('paste', h, true)
  }, [])

  function pasteIntoBox() {
    setError('')
    flushSync(() => setBoxOpen(true))
    box.current!.focus()
    // '붙여넣기' 말풍선이 떠요. 누르면 위의 paste 이벤트로 사진이 오고 칸이 닫혀요. 안 되면 칸이 남아 직접 붙여넣을 수 있어요.
    document.execCommand('paste')
  }

  /** paste 이벤트에 파일이 없었을 때. 칸에 그림이 들어왔으면 그 그림을 쓰고, 글자면 지우고 알려 줘요. */
  async function onBoxInput() {
    const el = box.current!
    const srcs = Array.from(el.querySelectorAll('img'), (i) => i.src).filter((s) => /^(blob|data):/.test(s))
    el.replaceChildren()
    try {
      const blobs = await Promise.all(srcs.map(async (s) => (await fetch(s)).blob()))
      if (blobs.length) return take(blobs.map((b) => new File([b], 'pasted', { type: b.type })))
    } catch { /* 아래에서 알려 줘요 */ }
    setError('복사한 것이 사진이 아니에요. 사진을 먼저 복사해 주세요')
  }

  const key = os === 'mac' ? '⌘V' : os === 'other' ? 'Ctrl+V' : null
  return (
    <>
      {canReadClipboard() && (
        <button type="button" disabled={disabled} className={className}
          onClick={() => { if (ios) return pasteIntoBox(); setError(''); readClipboardPhotos().then(take, (e: Error) => setError(e.message)) }}>{label}</button>
      )}
      {boxOpen && (
        <div className="basis-full flex flex-col gap-1.5">
          <span className="text-sm text-ink-soft">아래 칸을 길게 누르고 <b>붙여넣기</b>를 골라 주세요.</span>
          <div ref={box} contentEditable suppressContentEditableWarning role="textbox" aria-label="사진 붙여넣는 칸" inputMode="none" onInput={onBoxInput}
            className="min-h-14 rounded-[12px] border border-clay bg-paper px-4 py-3 text-[16px] overflow-hidden" />
        </div>
      )}
      {key && <span className="basis-full text-xs text-muted">복사한 사진은 {key}로도 넣을 수 있어요.</span>}
      {error && <span role="alert" className="basis-full text-sm text-red-700">{error}</span>}
    </>
  )
}
