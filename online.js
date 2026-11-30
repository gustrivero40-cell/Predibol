import {project} from './online-config.js';
import {createClient} from './online-client.js';

const select=id=>document.getElementById(id);
const status=select('status');
const account=select('account');
const profile=select('profile');
const game=select('game');
const alias=select('alias');
const client=createClient(project,localStorage);
const enabled=project.publishableKey.startsWith('sb_publishable_');
let busy=false;

function element(tag,text,parent) {
  const item=document.createElement(tag);
  item.textContent=text;
  parent.append(item);
  return item;
}
function render(state) {
  const aliasInput=alias.elements.namedItem('alias');
  if(document.activeElement!==aliasInput) aliasInput.value=state.alias ?? '';
  game.hidden=!state.alias;
  if(game.hidden) return;
  select('points').textContent='Tus puntos en línea: '+state.points;
  const cards=select('cards');
  cards.replaceChildren();
  if(!state.questions.length) element('p','Terminaste el banco de preguntas de esta prueba.',cards);
  for(const question of state.questions) {
    const card=element('article','',cards);
    element('h3',question.prompt,card);
    question.options.forEach((option,index)=>{
      const button=element('button',option,card);
      button.addEventListener('click',()=>run(async()=>{
        const result=await client.action('answer',{id:question.id,option:index});
        await refresh();
        status.textContent=result.correct ? '¡Correcto! +100 puntos.' : 'Respuesta incorrecta.';
      }));
    });
  }
  for(const poll of state.polls) {
    const card=element('article','',cards);
    element('h3',poll.title,card);
    element('p','Sí: '+poll.yes+' · No: '+poll.no,card);
    if(!poll.open || poll.voted) element('p',poll.voted?'Tu voto quedó registrado.':'Votación cerrada.',card);
    else for(const choice of [true,false]) {
      element('button',choice?'Sí':'No',card).addEventListener('click',()=>run(async()=>{
        render(await client.action('vote',{id:poll.id,choice}));
        status.textContent='Voto guardado.';
      }));
    }
  }
  const ranking=select('ranking');
  ranking.replaceChildren();
  for(const row of state.ranking) element('li',row.alias+' · '+row.points+' pts',ranking);
}
async function refresh() {
  const session=await client.session();
  account.hidden=Boolean(session);
  profile.hidden=!session;
  if(session) render(await client.action('state'));
  else game.hidden=true;
}
async function run(work) {
  if(!enabled || busy) return;
  busy=true;
  document.querySelectorAll('button').forEach(b=>b.disabled=true);
  status.textContent='';
  try { await work(); }
  catch(error) { status.textContent=error.message; }
  finally {
    busy=false;
    document.querySelectorAll('button').forEach(b=>b.disabled=false);
  }
}
select('login').addEventListener('submit', e=>{
  e.preventDefault();
  const {email,password}=Object.fromEntries(new FormData(e.target));
  const signup=e.submitter?.value==='signup';
  run(async()=>{
    const redirect=new URL('./online.html',location.href).href;
    const session=signup ? await client.signup(email,password,redirect) : await client.login(email,password);
    e.target.reset();
    if(!session) status.textContent='Revisa tu correo para confirmar la cuenta. Luego vuelve aquí e inicia sesión.';
    await refresh();
  });
});
alias.addEventListener('submit',e=>{
  e.preventDefault();
  const nickname=new FormData(alias).get('alias');
  run(async()=>render(await client.action('profile',{alias:nickname})));
});
select('exit').addEventListener('click',()=>run(async()=>{await client.logout();await refresh()}));
if(enabled) run(refresh);
else status.textContent='La prueba en línea todavía no está habilitada. Puedes seguir jugando la beta local.';

