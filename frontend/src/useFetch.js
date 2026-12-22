import { useCallback, useEffect, useState } from 'react'
import { api } from './api.js'
import { on } from './realtime.js'

/**
 * Tải dữ liệu GET. `every` (ms): trang cần dữ liệu sống — tải lại khi có sự kiện realtime về đơn,
 * khi kết nối lại, khi quay lại tab, và định kỳ làm dự phòng nếu realtime không hoạt động.
 */
export function useFetch(path, every) {
  const [state, setState] = useState({ data: null, error: null })
  const [tick, setTick] = useState(0)
  const reload = useCallback(() => setTick((t) => t + 1), [])
  const setData = useCallback((data) => setState({ data, error: null, path }), [path])
  useEffect(() => {
    let alive = true
    api(path)
      .then((data) => alive && setState({ data, error: null, path }))
      // Giữ dữ liệu cũ nếu lần làm mới bị lỗi.
      .catch((e) => alive && setState((s) => ({ data: s.data, error: e.message, path })))
    return () => { alive = false }
  }, [path, tick])
  useEffect(() => {
    if (!every) return
    const t = setInterval(() => document.visibilityState === 'visible' && reload(), every)
    const visible = () => document.visibilityState === 'visible' && reload()
    document.addEventListener('visibilitychange', visible)
    const offs = [on('order', reload), on('resync', reload)]
    return () => { clearInterval(t); document.removeEventListener('visibilitychange', visible); offs.forEach((f) => f()) }
  }, [every, reload])
  return { ...state, reload, setData }
}
