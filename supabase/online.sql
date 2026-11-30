begin;

-- Independent tables preserve the original experimental schema and its data.
create schema predibol_online;
revoke all on schema predibol_online from public, anon, authenticated;
create table predibol_online.players (
  id uuid primary key references auth.users(id) on delete cascade,
  alias text not null check (char_length(alias) between 2 and 24)
);
create table predibol_online.questions (
  id text primary key,
  prompt text not null,
  options jsonb not null,
  answer integer not null check (answer >= 0 and answer < jsonb_array_length(options))
);
create table predibol_online.answers (
  player uuid references predibol_online.players(id) on delete cascade,
  question text references predibol_online.questions(id),
  correct boolean not null,
  primary key (player, question)
);
create table predibol_online.polls (
  id text primary key,
  title text not null,
  closes_at timestamptz
);
create table predibol_online.votes (
  player uuid references predibol_online.players(id) on delete cascade,
  poll text references predibol_online.polls(id),
  choice boolean not null,
  primary key (player, poll)
);
alter table predibol_online.players enable row level security;
alter table predibol_online.questions enable row level security;
alter table predibol_online.answers enable row level security;
alter table predibol_online.polls enable row level security;
alter table predibol_online.votes enable row level security;

create function public.predibol_online_action(action text, payload jsonb default '{}'::jsonb)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  account uuid := auth.uid();
  nickname text;
  question_key text;
  right_answer integer;
  selected integer;
  poll_key text;
  choice_value boolean;
  inserted integer;
begin
  if account is null then
    raise exception 'Inicia sesión para continuar';
  end if;
  if action = 'profile' then
    nickname := trim(payload->>'alias');
    if nickname is null or char_length(nickname) not between 2 and 24 then
      raise exception 'El alias debe tener entre 2 y 24 caracteres';
    end if;
    insert into predibol_online.players(id, alias) values (account, nickname)
      on conflict (id) do update set alias = excluded.alias;
  elsif action = 'answer' then
    question_key := payload->>'id';
    select q.answer into right_answer from predibol_online.questions q where q.id = question_key;
    if not found or jsonb_typeof(payload->'option') is distinct from 'number'
      or (payload->>'option') !~ '^[0-7]$' then
      raise exception 'Respuesta inválida';
    end if;
    selected := (payload->>'option')::integer;
    if selected >= (select jsonb_array_length(q.options) from predibol_online.questions q where q.id = question_key) then
      raise exception 'Respuesta inválida';
    end if;
    insert into predibol_online.answers(player, question, correct)
      values(account, question_key, selected = right_answer) on conflict do nothing;
    get diagnostics inserted = row_count;
    if inserted = 0 then raise exception 'Ya respondiste esta pregunta'; end if;
    return jsonb_build_object('correct', selected = right_answer);
  elsif action = 'vote' then
    poll_key := payload->>'id';
    if jsonb_typeof(payload->'choice') is distinct from 'boolean' then raise exception 'Voto inválido'; end if;
    choice_value := (payload->>'choice')::boolean;
    insert into predibol_online.votes(player, poll, choice)
      select account, p.id, choice_value from predibol_online.polls p
      where p.id = poll_key and (p.closes_at is null or p.closes_at > clock_timestamp())
      on conflict (player, poll) do nothing;
    get diagnostics inserted = row_count;
    if inserted = 0 then raise exception 'La votación terminó o ya registraste tu voto'; end if;
  elsif action is distinct from 'state' then
    raise exception 'Acción desconocida';
  end if;
  return jsonb_build_object(
    'alias', (select p.alias from predibol_online.players p where p.id = account),
    'questions', coalesce((select jsonb_agg(to_jsonb(q) order by q.id)
      from (select x.id,x.prompt,x.options from predibol_online.questions x
        where not exists (select 1 from predibol_online.answers a where a.player=account and a.question=x.id)
        order by x.id limit 3) q),'[]'::jsonb),
    'polls', coalesce((select jsonb_agg(to_jsonb(p) order by p.id)
      from (select x.id,x.title,(x.closes_at is null or x.closes_at > clock_timestamp()) as open,
        count(*) filter (where v.choice) as yes, count(*) filter (where not v.choice) as no,
        bool_or(v.player=account) is true as voted
        from predibol_online.polls x left join predibol_online.votes v on x.id=v.poll
        group by x.id) p),'[]'::jsonb),
    'ranking', coalesce((select jsonb_agg(to_jsonb(r) order by r.points desc,r.alias)
      from (select p.alias, count(*) filter (where a.correct) * 100 as points
        from predibol_online.players p left join predibol_online.answers a on a.player=p.id
        group by p.id order by points desc,p.alias limit 25) r),'[]'::jsonb),
    'points', (select count(*) * 100 from predibol_online.answers a where a.player=account and a.correct)
  );
end;
$$;
revoke all on function public.predibol_online_action(text,jsonb) from public, anon, authenticated;
grant execute on function public.predibol_online_action(text,jsonb) to authenticated;

insert into predibol_online.polls(id,title) values
  ('bolivar','¿Crees que ganará Bolívar en el próximo clásico?'),
  ('strongest','¿Crees que ganará The Strongest en el próximo clásico?');

insert into predibol_online.questions(id,prompt,options,answer) values
  ('q101','¿Qué ciudad boliviana es conocida como la capital del folklore?','["Sucre","Oruro","Tarija","Cobija"]',1),
  ('q102','¿En qué departamento se encuentra el Parque Nacional Amboró?','["Santa Cruz","Pando","Beni","Oruro"]',0),
  ('q103','¿Qué fruta es tradicionalmente asociada con el valle de los Cintis?','["Uva","Coco","Piña","Manzana"]',0),
  ('q104','¿Qué departamento boliviano tiene como capital a Trinidad?','["Beni","Pando","Santa Cruz","La Paz"]',0),
  ('q105','¿Qué baile boliviano suele acompañar la fiesta del Gran Poder?','["Morenada","Cueca chilena","Samba","Tango"]',0),
  ('q106','¿Cuál de estos ríos forma parte de la cuenca amazónica en Bolivia?','["Mamoré","Pilcomayo","Desaguadero","Lauca"]',0),
  ('q107','¿Qué departamento tiene como capital a Cobija?','["Pando","Beni","Tarija","Cochabamba"]',0),
  ('q108','¿Qué sitio arqueológico boliviano es famoso por la Puerta del Sol?','["Tiwanaku","Samaipata","Incallajta","Iskanwaya"]',0),
  ('q109','¿Cuántos puntos se obtiene por un tiro libre convertido en baloncesto?','["1","2","3","4"]',0),
  ('q110','¿En qué deporte se utiliza el término ''love'' para indicar cero?','["Tenis","Fútbol","Vóley","Boxeo"]',0),
  ('q111','¿Cuántos sets debe ganar normalmente un jugador para llevarse un partido masculino de Grand Slam en singles?','["2","3","4","5"]',1),
  ('q112','¿Qué país organizó los Juegos Olímpicos de verano de 2016?','["Brasil","China","Grecia","Japón"]',0),
  ('q113','¿Qué deporte se juega con un balón ovalado y tries?','["Rugby","Hockey","Béisbol","Handball"]',0),
  ('q114','¿Qué significa un empate en ajedrez cuando ningún jugador puede dar mate y no hay movimientos legales?','["Tablas por ahogado","Jaque doble","Enroque","Promoción"]',0),
  ('q115','¿Cuántos jugadores de un equipo de voleibol están en cancha?','["5","6","7","8"]',1),
  ('q116','¿En qué deporte se disputa la Copa Davis?','["Tenis","Golf","Rugby","Atletismo"]',0),
  ('q117','¿Quién pintó la Mona Lisa?','["Leonardo da Vinci","Vincent van Gogh","Pablo Picasso","Claude Monet"]',0),
  ('q118','¿Cuál es el idioma original de la obra ''La Odisea''?','["Griego antiguo","Latín","Arameo","Francés"]',0),
  ('q119','¿Qué instrumento musical tiene seis cuerdas en su forma más común?','["Guitarra","Arpa","Flauta","Timbal"]',0),
  ('q120','¿Qué corriente artística se asocia con Salvador Dalí?','["Surrealismo","Impresionismo","Barroco","Neoclasicismo"]',0),
  ('q121','¿Cuál es el género literario de una historia inventada con personajes y trama?','["Narrativo","Lírico","Dramático solamente","Ensayo científico"]',0),
  ('q122','¿En qué ciudad se encuentra el museo del Louvre?','["París","Roma","Madrid","Londres"]',0),
  ('q123','¿Qué celebración se asocia con calabazas talladas y disfraces?','["Halloween","Carnaval de Venecia","Año Nuevo chino","Hanami"]',0),
  ('q124','¿Qué escritor creó al detective Sherlock Holmes?','["Arthur Conan Doyle","Agatha Christie","Edgar Allan Poe","Charles Dickens"]',0),
  ('q125','¿Cuál es el símbolo químico del oro?','["Au","Ag","Fe","O"]',0),
  ('q126','¿Qué fuerza mantiene a los planetas en órbita alrededor del Sol?','["Gravedad","Magnetismo","Fricción","Electricidad estática"]',0),
  ('q127','¿Qué parte de la planta absorbe principalmente agua del suelo?','["Raíces","Flores","Frutos","Hojas"]',0),
  ('q128','¿Qué tipo de célula no tiene núcleo definido?','["Procariota","Eucariota","Neurona","Célula vegetal"]',0),
  ('q129','¿Qué vitamina produce la piel con ayuda de la luz solar?','["Vitamina D","Vitamina C","Vitamina B12","Vitamina K"]',0),
  ('q130','¿Cuál es la unidad básica de la corriente eléctrica en el Sistema Internacional?','["Amperio","Voltio","Ohmio","Watio"]',0),
  ('q131','¿Qué órgano permite principalmente respirar al intercambiar gases?','["Pulmones","Estómago","Páncreas","Bazo"]',0),
  ('q132','¿Qué proceso transforma el vapor de agua en líquido?','["Condensación","Evaporación","Sublimación","Fusión"]',0),
  ('q133','¿Cuál es el océano más grande del planeta?','["Pacífico","Atlántico","Índico","Ártico"]',0),
  ('q134','¿En qué continente se encuentra Egipto?','["África","Asia","Europa","América"]',0),
  ('q135','¿Cuál es la capital de Japón?','["Tokio","Kioto","Osaka","Sapporo"]',0),
  ('q136','¿Qué país tiene forma de bota en el mapa europeo?','["Italia","Portugal","Noruega","Polonia"]',0),
  ('q137','¿Qué moneda se usa en muchos países de la Unión Europea?','["Euro","Dólar","Yen","Libra en todos"]',0),
  ('q138','¿Cuál es el país más grande del mundo por superficie?','["Rusia","Canadá","China","Estados Unidos"]',0),
  ('q139','¿Qué cordillera atraviesa gran parte de Sudamérica por el oeste?','["Andes","Alpes","Himalaya","Urales"]',0),
  ('q140','¿Qué país tiene como capital a Canberra?','["Australia","Nueva Zelanda","Sudáfrica","Irlanda"]',0);
commit;

