// 복사해 둔 사진을 꺼내요. Cmd+V·Ctrl+V(붙여넣기 이벤트)와 '사진 붙여넣기' 버튼(클립보드 읽기) 두 길이 있어요.

const isPhoto = (type: string) => type.startsWith('image/') && type !== 'image/svg+xml'

/** 붙여넣기 이벤트에 든 사진. 글을 붙여넣는 중이면 빈 배열이라 원래대로 글이 들어가요. */
export function pastedPhotos(e: ClipboardEvent, photoBox?: HTMLElement | null): File[] {
  const photos = Array.from(e.clipboardData?.files ?? []).filter((f) => isPhoto(f.type))
  const target = e.target
  if (!photos.length || (photoBox && target instanceof Node && photoBox.contains(target))) return photos
  const typing = target instanceof HTMLInputElement || target instanceof HTMLTextAreaElement || (target instanceof HTMLElement && target.isContentEditable)
  const text = e.clipboardData!.getData('text/plain').trim()
  if (!typing || !text) return photos
  // 워드·엑셀에서 글을 복사하면 그림도 함께 와요. 입력칸에서는 글이 먼저예요.
  // 다만 사진 파일을 복사하면 파일 이름이, 웹 사진을 복사하면 주소가 글로 따라오니 그때는 사진으로 봐요.
  const names = photos.map((f) => f.name.normalize())
  const onlyLabel = /^https?:\/\/\S+$/.test(text) || text.split(/[\r\n]+/).every((line) => names.includes(line.trim().normalize()))
  return onlyLabel ? photos : []
}

export const canReadClipboard = () => typeof navigator.clipboard?.read === 'function'

/**
 * 버튼을 누른 바로 그때 불러야 해요. 크롬은 허용할지 묻는 창을 띄워요.
 * 아이폰에서는 쓰지 않아요. Safari 의 clipboard.read() 는 PNG 만 넘겨줘서 사진 앱의 사진(HEIC·JPEG)이 빈 것으로 와요.
 */
export async function readClipboardPhotos(): Promise<File[]> {
  let items: ClipboardItem[]
  try {
    items = await navigator.clipboard.read()
  } catch {
    throw new Error('복사한 사진을 가져오지 못했어요. 붙여넣기를 허용하고 다시 눌러 주세요')
  }
  const photos: File[] = []
  for (const item of items) {
    const type = item.types.find(isPhoto)
    if (type) photos.push(new File([await item.getType(type)], 'pasted', { type }))
  }
  if (!photos.length) throw new Error('복사한 사진이 없어요. 사진을 먼저 복사해 주세요')
  return photos
}
