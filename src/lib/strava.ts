export interface StravaActivity {
  id: string
  name: string
  type: string
  date: string
  distanceKm: number
  durationSeconds: number
  elapsedSeconds?: number
  elevationGainM?: number
  averageHeartRate?: number
  maxHeartRate?: number
  averagePowerWatts?: number
  trainer?: boolean
  commute?: boolean
}

export interface StravaStatus {
  connected: boolean
  athlete?: {
    id: number
    firstname: string
    lastname: string
    profile_medium?: string
  } | null
  scope?: string | null
}

export interface StravaActivitiesPage {
  activities: StravaActivity[]
  hasMore: boolean
  syncedAt: string
}

const configuredBase = import.meta.env.VITE_STRAVA_API_URL?.replace(/\/$/, '')
export const stravaConfigured = Boolean(configuredBase)

async function request<T>(path: string, options: RequestInit = {}): Promise<T> {
  if (!configuredBase) throw new Error('Strava API is not configured yet.')
  const response = await fetch(`${configuredBase}${path}`, {
    ...options,
    headers: {
      'Content-Type': 'application/json',
      ...options.headers,
    },
  })
  const data = await response.json().catch(() => ({})) as { error?: string }
  if (!response.ok) throw new Error(data.error || 'Strava request failed.')
  return data as T
}

export const stravaStatus = () => request<StravaStatus>('/api/strava/status')

export async function connectStrava(): Promise<void> {
  const { url } = await request<{ url: string }>('/api/strava/connect', { method: 'POST' })
  window.location.assign(url)
}

export const loadStravaActivities = (page = 1, perPage = 30) =>
  request<StravaActivitiesPage>(`/api/strava/activities?page=${page}&per_page=${perPage}`)

export const disconnectStrava = () => request<StravaStatus>('/api/strava/disconnect', { method: 'POST' })
