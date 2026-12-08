const STRAVA_AUTH = 'https://www.strava.com/oauth/authorize'
const STRAVA_TOKEN = 'https://www.strava.com/oauth/token'
const STRAVA_REVOKE = 'https://www.strava.com/oauth/revoke'
const STRAVA_API = 'https://www.strava.com/api/v3'
const STATE_KEY_PREFIX = 'state:'
const TOKEN_KEY = 'token:default'

export default {
  async fetch(request, env) {
    const url = new URL(request.url)
    const origin = request.headers.get('Origin')
    if (request.method === 'OPTIONS') return cors(new Response(null, { status: 204 }), origin, env)

    try {
      if (url.pathname === '/api/strava/callback') return callback(url, env)
      if (!url.pathname.startsWith('/api/strava/')) return json({ error: 'Not found' }, 404, origin, env)

      const path = url.pathname.replace('/api/strava/', '')
      if (path === 'status' && request.method === 'GET') return cors(await status(env), origin, env)
      if (path === 'connect' && request.method === 'POST') return cors(await connect(env), origin, env)
      if (path === 'activities' && request.method === 'GET') return cors(await activities(url, env), origin, env)
      if (path === 'disconnect' && request.method === 'POST') return cors(await disconnect(env), origin, env)

      return json({ error: 'Not found' }, 404, origin, env)
    } catch (error) {
      const message = error instanceof Error ? error.message : 'Strava bridge failed.'
      const statusCode = error?.status || 500
      return json({ error: message }, statusCode, origin, env)
    }
  },
}

async function connect(env) {
  ensureEnv(env, ['APP_URL', 'STRAVA_CLIENT_ID', 'STRAVA_REDIRECT_URI'])
  const state = crypto.randomUUID()
  await env.STRAVA_TOKENS.put(`${STATE_KEY_PREFIX}${state}`, JSON.stringify({ createdAt: Date.now() }), { expirationTtl: 600 })
  const url = new URL(STRAVA_AUTH)
  url.search = new URLSearchParams({
    client_id: env.STRAVA_CLIENT_ID,
    redirect_uri: env.STRAVA_REDIRECT_URI,
    response_type: 'code',
    approval_prompt: 'auto',
    scope: 'activity:read_all',
    state,
  })
  return json({ url: url.toString() })
}

async function callback(url, env) {
  ensureEnv(env, ['APP_URL', 'STRAVA_CLIENT_ID', 'STRAVA_CLIENT_SECRET', 'STRAVA_REDIRECT_URI'])

  const state = url.searchParams.get('state')
  const code = url.searchParams.get('code')
  const error = url.searchParams.get('error')
  const saved = state ? await env.STRAVA_TOKENS.get(`${STATE_KEY_PREFIX}${state}`) : null
  if (state) await env.STRAVA_TOKENS.delete(`${STATE_KEY_PREFIX}${state}`)

  if (!saved) return redirect(env.APP_URL, 'strava_error=invalid_state')
  if (error || !code) return redirect(env.APP_URL, `strava_error=${encodeURIComponent(error || 'missing_code')}`)

  const response = await fetch(STRAVA_TOKEN, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      client_id: env.STRAVA_CLIENT_ID,
      client_secret: env.STRAVA_CLIENT_SECRET,
      code,
      grant_type: 'authorization_code',
    }),
  })
  if (!response.ok) return redirect(env.APP_URL, 'strava_error=token_exchange')

  const token = await response.json()
  await env.STRAVA_TOKENS.put(TOKEN_KEY, JSON.stringify({
    access_token: token.access_token,
    refresh_token: token.refresh_token,
    expires_at: token.expires_at,
    athlete: token.athlete,
    scope: url.searchParams.get('scope') || '',
  }))
  return redirect(env.APP_URL, 'strava=connected')
}

async function status(env) {
  ensureEnv(env, ['STRAVA_CLIENT_ID', 'APP_URL'])
  const token = await env.STRAVA_TOKENS.get(TOKEN_KEY, 'json')
  return json({
    connected: Boolean(token),
    athlete: token?.athlete || null,
    scope: token?.scope || null,
  })
}

async function activities(url, env) {
  ensureEnv(env, ['STRAVA_CLIENT_ID', 'STRAVA_CLIENT_SECRET'])
  const token = await validToken(env)
  if (!token) throw httpError(409, 'Connect Strava first.')

  const page = clamp(url.searchParams.get('page'), 1, 1000, 1)
  const perPage = clamp(url.searchParams.get('per_page'), 1, 100, 30)
  const endpoint = new URL(`${STRAVA_API}/athlete/activities`)
  endpoint.search = new URLSearchParams({
    page: String(page),
    per_page: String(perPage),
  })
  const response = await fetch(endpoint, {
    headers: { Authorization: `Bearer ${token.access_token}` },
  })
  if (!response.ok) {
    const message = response.status === 429
      ? 'Strava rate limit reached. Try again later.'
      : 'Could not load Strava activities.'
    throw httpError(response.status === 429 ? 429 : 502, message)
  }
  const data = await response.json()
  return json({
    page,
    perPage,
    hasMore: data.length === perPage,
    activities: data.map(normalizeActivity),
    syncedAt: new Date().toISOString(),
  })
}

async function disconnect(env) {
  ensureEnv(env, ['STRAVA_CLIENT_ID', 'STRAVA_CLIENT_SECRET'])
  const token = await env.STRAVA_TOKENS.get(TOKEN_KEY, 'json')
  if (token?.refresh_token) {
    const basic = btoa(`${env.STRAVA_CLIENT_ID}:${env.STRAVA_CLIENT_SECRET}`)
    await fetch(STRAVA_REVOKE, {
      method: 'POST',
      headers: {
        Authorization: `Basic ${basic}`,
        'Content-Type': 'application/x-www-form-urlencoded',
      },
      body: new URLSearchParams({
        token: token.refresh_token,
        token_type_hint: 'refresh_token',
      }),
    })
  }
  await env.STRAVA_TOKENS.delete(TOKEN_KEY)
  return json({ connected: false })
}

async function validToken(env) {
  let token = await env.STRAVA_TOKENS.get(TOKEN_KEY, 'json')
  if (!token) return null
  if (Number(token.expires_at) > Math.floor(Date.now() / 1000) + 300) return token

  const response = await fetch(STRAVA_TOKEN, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      client_id: env.STRAVA_CLIENT_ID,
      client_secret: env.STRAVA_CLIENT_SECRET,
      grant_type: 'refresh_token',
      refresh_token: token.refresh_token,
    }),
  })

  if (!response.ok) {
    await env.STRAVA_TOKENS.delete(TOKEN_KEY)
    throw httpError(401, 'Reconnect Strava to continue.')
  }

  token = { ...token, ...await response.json() }
  await env.STRAVA_TOKENS.put(TOKEN_KEY, JSON.stringify(token))
  return token
}

function normalizeActivity(item) {
  return {
    id: String(item.id),
    name: item.name,
    type: item.sport_type || item.type,
    date: item.start_date_local,
    distanceKm: Number((item.distance / 1000).toFixed(2)),
    durationSeconds: item.moving_time,
    elapsedSeconds: item.elapsed_time,
    elevationGainM: item.total_elevation_gain,
    averageHeartRate: item.average_heartrate,
    maxHeartRate: item.max_heartrate,
    averagePowerWatts: item.average_watts,
    trainer: Boolean(item.trainer),
    commute: Boolean(item.commute),
  }
}

function ensureEnv(env, keys) {
  for (const key of keys) {
    if (!env?.[key]) throw httpError(500, `Missing ${key}.`)
  }
}

function clamp(value, min, max, fallback) {
  const number = Number(value)
  return Number.isFinite(number) ? Math.min(max, Math.max(min, Math.round(number))) : fallback
}

function redirect(baseUrl, query) {
  return Response.redirect(`${baseUrl}/?${query}`, 302)
}

function httpError(status, message) {
  return Object.assign(new Error(message), { status })
}

function json(data, status = 200, origin, env) {
  return cors(new Response(JSON.stringify(data), {
    status,
    headers: { 'Content-Type': 'application/json' },
  }), origin, env)
}

function cors(response, origin, env) {
  if (!env) return response
  const allowed = (env.ALLOWED_ORIGINS || env.APP_URL || '').split(',').map(value => value.trim())
  if (origin && allowed.includes(origin)) {
    response.headers.set('Access-Control-Allow-Origin', origin)
    response.headers.set('Vary', 'Origin')
    response.headers.set('Access-Control-Allow-Headers', 'Content-Type')
    response.headers.set('Access-Control-Allow-Methods', 'GET, POST, OPTIONS')
  }
  return response
}
