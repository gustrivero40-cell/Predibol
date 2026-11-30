export function createClient({ url, publishableKey }, storage, request = fetch) {
  const sessionKey = 'predibol_online_session';
  let current;
  try { current = JSON.parse(storage.getItem(sessionKey) || 'null'); } catch { current = null; }
  let refreshing;
  function save(session) {
    current = session?.access_token && session?.refresh_token
      ? {...session, expires_at: session.expires_at || Date.now()/1000 + session.expires_in}
      : null;
    if (current) storage.setItem(sessionKey,JSON.stringify(current));
    else storage.removeItem(sessionKey);
    return current;
  }
  async function post(path, payload, token) {
    const headers = {apikey:publishableKey,'Content-Type':'application/json'};
    if(token) headers.Authorization = 'Bearer '+token;
    const response = await request(url+path,{method:'POST',headers,body:JSON.stringify(payload),signal:AbortSignal.timeout(9000)});
    const result = response.status === 204 ? null : await response.json().catch(()=>null);
    if(!response.ok) {
      const error=new Error(result?.msg || result?.message || 'El servicio respondió '+response.status);
      error.status=response.status;
      throw error;
    }
    return result;
  }
  async function session() {
    if(!current) return null;
    if(current.expires_at > Date.now()/1000+30) return current;
    refreshing ??= post('/auth/v1/token?grant_type=refresh_token',{refresh_token:current.refresh_token})
      .then(save).catch(error=>{
        if([400,401,403].includes(error.status)) return save(null);
        throw error;
      }).finally(()=>{refreshing=undefined});
    return refreshing;
  }
  return {
    session,
    async login(email,password) {
      return save(await post('/auth/v1/token?grant_type=password',{email,password}));
    },
    async signup(email,password,redirect) {
      return save(await post('/auth/v1/signup?redirect_to='+encodeURIComponent(redirect),{email,password}));
    },
    async logout() {
      const active=await session();
      if(active) await post('/auth/v1/logout?scope=local',{},active.access_token);
      save(null);
    },
    async action(action,payload={}) {
      const active=await session();
      if(!active) throw new Error('Inicia sesión de nuevo.');
      return post('/rest/v1/rpc/predibol_online_action',{action,payload},active.access_token);
    },
  };
}

