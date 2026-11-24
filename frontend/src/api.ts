export type Status = 'pending' | 'in_progress' | 'archived'

export const statusLabel: Record<Status, string> = {
  pending: '待处理', in_progress: '处理中', archived: '已归档',
}

export interface Point {
  id: number
  name: string
  unit: string
  component: string
  component_id: number
  demo_wear_mm: number | null
}

export interface Repair {
  result: string
  retest_at: string | null
  retest_value: number | null
  conclusion: string
  spare_code: string | null
  quantity: number | null
  shutdown: boolean
  shutdown_scope: string
  shutdown_start: string | null
  shutdown_end: string | null
  archive_note?: string
  archived_at?: string | null
}

export interface Inspection {
  id: number
  point_id: number
  measured_at: string
  value: number
  abnormal: boolean
  description: string
  defect_id: number | null
  status: Status | null
}

export interface Equipment {
  code: string
  name: string
  points: Point[]
  history: (Inspection & {repair: Repair | null})[]
}

export const severityLabel = {minor: '轻微', moderate: '一般', major: '严重'} as const
export const priorityLabel = {P1: '优先处理', P2: '计划处理', P3: '跟踪观察'} as const

export interface DefectPlan {
  severity: keyof typeof severityLabel | null
  priority: keyof typeof priorityLabel | null
  planned_start: string | null
  planned_end: string | null
  shutdown: boolean
  shutdown_scope: string
  shutdown_start: string | null
  shutdown_end: string | null
}

export interface Defect {
  id: number
  status: Status
  equipment_code: string
  component: string
  point: string
  unit: string
  inspection: Inspection & {photo: string | null}
  repair: Repair | null
  plan: DefectPlan | null
  events: {at: string; action: 'reported' | 'plan_saved' | 'repair_saved' | 'archived'}[]
  spares: {code: string; name: string; specification: string; stock: number; lead_days: number}[]
  checklist: {code: string; title: string; steps: string[]} | null
}

export async function api<T>(path: string, method = 'GET', data?: unknown): Promise<T> {
  let response: Response
  try {
    response = await fetch('/api/v1' + path, {
      method,
      headers: data === undefined ? undefined : {'Content-Type': 'application/json'},
      body: data === undefined ? undefined : JSON.stringify(data),
    })
  } catch {
    throw new Error('无法连接服务，请稍后重试。')
  }
  const payload = await response.json().catch(() => null)
  if (!response.ok) {
    if (typeof payload?.detail === 'string') throw new Error(payload.detail)
    if (Array.isArray(payload?.detail)) {
      const issue = payload.detail[0]?.msg
      if (typeof issue === 'string' && /[\u4e00-\u9fff]/.test(issue)) {
        throw new Error(issue.replace('Value error, ', ''))
      }
      throw new Error('请检查时间、数值和必填项。')
    }
    throw new Error('操作未完成，请稍后重试。')
  }
  return payload as T
}

export function equipmentName(code: string) {
  return code === 'HWM-01' ? '01 号机组' : code
}

export function timestamp(value: string | null | undefined) {
  return value ? value.replace('T', ' ').slice(0, 16) : '—'
}

export function localTime() {
  const format = new Intl.DateTimeFormat('sv-SE', {
    timeZone: 'Asia/Shanghai', year: 'numeric', month: '2-digit', day: '2-digit',
    hour: '2-digit', minute: '2-digit', hourCycle: 'h23',
  })
  return format.format(new Date()).replace(' ', 'T')
}
