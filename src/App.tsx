import { useEffect, useMemo, useState } from 'react'
import {
  connectStrava,
  disconnectStrava,
  loadStravaActivities,
  stravaConfigured,
  stravaStatus,
  type StravaActivity,
  type StravaStatus,
} from './lib/strava'

type LoadState = 'idle' | 'loading' | 'error' | 'ready'

function toKm(distanceKm: number): string {
  return `${distanceKm.toFixed(2)} km`
}

function toMinutes(seconds: number): string {
  return `${Math.round(seconds / 60)} min`
}

export default function App() {
  const [status, setStatus] = useState<StravaStatus | null>(null)
  const [activities, setActivities] = useState<StravaActivity[]>([])
  const [loadState, setLoadState] = useState<LoadState>('idle')
  const [message, setMessage] = useState('')
  const [busy, setBusy] = useState(false)

  const statusText = useMemo(() => {
    if (!stravaConfigured) return 'Strava API URL is not configured.'
    if (!status) return 'Checking Strava connection…'
    if (!status.connected) return 'Not connected'
    const athlete = status.athlete
    if (!athlete) return 'Connected'
    return `Connected as ${athlete.firstname} ${athlete.lastname}`
  }, [status])

  async function refreshStatus() {
    try {
      setBusy(true)
      const next = await stravaStatus()
      setStatus(next)
      if (!next.connected) {
        setActivities([])
      }
      if (!message.startsWith('Strava callback')) {
        setMessage('')
      }
    } catch (error) {
      setLoadState('error')
      setMessage(error instanceof Error ? error.message : 'Failed to fetch Strava status.')
    } finally {
      setBusy(false)
    }
  }

  async function refreshActivities() {
    try {
      setBusy(true)
      setLoadState('loading')
      const response = await loadStravaActivities(1, 30)
      setActivities(response.activities)
      setLoadState('ready')
      setMessage('')
    } catch (error) {
      setLoadState('error')
      setMessage(error instanceof Error ? error.message : 'Failed to load Strava activities.')
    } finally {
      setBusy(false)
    }
  }

  async function handleConnect() {
    try {
      setBusy(true)
      await connectStrava()
    } catch (error) {
      setBusy(false)
      setMessage(error instanceof Error ? error.message : 'Failed to start Strava OAuth.')
    }
  }

  async function handleDisconnect() {
    try {
      setBusy(true)
      await disconnectStrava()
      setActivities([])
      setLoadState('idle')
      await refreshStatus()
    } catch (error) {
      setBusy(false)
      setLoadState('error')
      setMessage(error instanceof Error ? error.message : 'Failed to disconnect Strava.')
    }
  }

  useEffect(() => {
    const params = new URLSearchParams(window.location.search)
    const callbackError = params.get('strava_error')
    const callbackSuccess = params.get('strava')
    if (callbackError) setMessage(`Strava callback failed: ${callbackError}`)
    if (callbackSuccess === 'connected') setMessage('Strava connected successfully.')
    if (callbackError || callbackSuccess) {
      params.delete('strava_error')
      params.delete('strava')
      const query = params.toString()
      window.history.replaceState({}, '', query ? `?${query}` : window.location.pathname)
    }
    refreshStatus()
  }, [])

  return (
    <main className="page">
      <section className="panel">
        <h1>Pulse Strava Rebuild</h1>
        <p className="subtitle">Fresh app focused only on connecting Strava and syncing recent activity.</p>
        <p className="status">{statusText}</p>

        <div className="actions">
          <button onClick={handleConnect} disabled={busy || !stravaConfigured}>
            Connect Strava
          </button>
          <button onClick={handleDisconnect} disabled={busy || !status?.connected}>
            Disconnect
          </button>
          <button onClick={refreshActivities} disabled={busy || !status?.connected}>
            Refresh Activities
          </button>
        </div>

        {message ? <p className="message">{message}</p> : null}
      </section>

      <section className="panel">
        <h2>Recent activities</h2>
        {loadState === 'loading' ? <p>Loading…</p> : null}
        {activities.length === 0 && loadState !== 'loading' ? <p>No activities loaded yet.</p> : null}

        <ul className="activity-list">
          {activities.map(activity => (
            <li key={activity.id}>
              <div className="row">
                <strong>{activity.name}</strong>
                <span>{activity.type}</span>
              </div>
              <div className="row muted">
                <span>{new Date(activity.date).toLocaleString()}</span>
                <span>{toKm(activity.distanceKm)}</span>
                <span>{toMinutes(activity.durationSeconds)}</span>
              </div>
            </li>
          ))}
        </ul>
      </section>
    </main>
  )
}
