export const SAVE_KEY = 'slime-chronicles:save:v1'

export function hasSave() {
  return readSave() !== null
}

export function readSave() {
  try {
    const raw = localStorage.getItem(SAVE_KEY)
    if (!raw) return null
    const data = JSON.parse(raw)
    if (!data || data.version !== 1) return null
    return data
  } catch {
    return null
  }
}

export function writeSave(data) {
  try {
    localStorage.setItem(SAVE_KEY, JSON.stringify({ ...data, version: 1, savedAt: Date.now() }))
  } catch {
    // ignore quota/security errors
  }
}

export function clearSave() {
  try {
    localStorage.removeItem(SAVE_KEY)
  } catch {
    // ignore
  }
}
