
create schema bw_private;
revoke all on schema bw_private from public, anon, authenticated;
grant usage on schema bw_private to authenticated;

create table bw_private.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 70),
  role text not null default 'student' check (role in ('student','professor','admin'))
);
create table bw_private.rooms (
  id uuid primary key default gen_random_uuid(),
  owner uuid references bw_private.profiles(id) on delete set null,
  title text not null check (char_length(title) between 3 and 80),
  round integer not null default 1,
  max_rounds integer not null check (max_rounds between 1 and 20),
  demand integer not null check (demand between 20 and 4000),
  start_cash integer not null check (start_cash between 20000 and 1000000),
  finished boolean not null default false,
  created_at timestamptz not null default now(),
  check (round between 1 and max_rounds)
);
create index bw_rooms_owner on bw_private.rooms(owner);
create table bw_private.teams (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references bw_private.rooms on delete cascade,
  name text not null check (char_length(name) between 2 and 50),
  code text not null unique default upper(replace(gen_random_uuid()::text, '-', '')),
  cash bigint not null,
  debt bigint not null default 0 check (debt between 0 and 200000),
  stock integer not null default 0 check (stock >= 0),
  unique (room_id, id)
);
create unique index bw_team_name on bw_private.teams(room_id, lower(name));
create table bw_private.members (
  user_id uuid not null references bw_private.profiles(id) on delete cascade,
  room_id uuid not null references bw_private.rooms on delete cascade,
  team_id uuid not null,
  primary key (user_id, room_id),
  foreign key (room_id, team_id) references bw_private.teams(room_id, id) on delete cascade
);
create index bw_members_team on bw_private.members(team_id);
create table bw_private.decisions (
  room_id uuid not null,
  team_id uuid not null,
  round integer not null check (round between 1 and 20),
  price integer not null check (price between 850 and 3700),
  production integer not null check (production between 0 and 240),
  marketing integer not null check (marketing between 0 and 50000),
  quality integer not null check (quality between 0 and 40000),
  loan integer not null check (loan between 0 and 100000),
  version integer not null check (version >= 1),
  primary key (room_id, round, team_id),
  foreign key (room_id, team_id) references bw_private.teams(room_id, id) on delete cascade
);
create table bw_private.results (
  room_id uuid not null,
  team_id uuid not null,
  round integer not null check (round between 1 and 20),
  report jsonb not null,
  primary key (room_id, round, team_id),
  foreign key (room_id, team_id) references bw_private.teams(room_id, id) on delete cascade
);
create table bw_private.messages (
  id bigint generated always as identity primary key,
  room_id uuid not null references bw_private.rooms on delete cascade,
  team_id uuid,
  author_id uuid references bw_private.profiles on delete set null,
  author text not null,
  body text not null check (char_length(body) between 1 and 1000),
  created_at timestamptz not null default now(),
  foreign key (room_id, team_id) references bw_private.teams(room_id, id) on delete cascade
);
create index bw_messages_room on bw_private.messages(room_id, id desc);
create index bw_messages_author on bw_private.messages(author_id, created_at desc);
create table bw_private.role_audit (
  id bigint generated always as identity primary key,
  actor uuid references bw_private.profiles on delete set null,
  account uuid references bw_private.profiles on delete set null,
  previous_role text not null,
  new_role text not null,
  changed_at timestamptz not null default now()
);

create table public.bw_events (
  id bigint generated always as identity primary key,
  room_id uuid references bw_private.rooms on delete cascade,
  team_id uuid,
  user_id uuid references bw_private.profiles on delete cascade,
  created_at timestamptz not null default now(),
  check ((room_id is null) <> (user_id is null)),
  foreign key (room_id, team_id) references bw_private.teams(room_id, id) on delete cascade
);
create index bw_event_age on public.bw_events(created_at);
alter table public.bw_events enable row level security;
revoke all on public.bw_events from public, anon, authenticated;
grant select on public.bw_events to authenticated;
alter publication supabase_realtime add table public.bw_events;

alter table bw_private.profiles enable row level security;
alter table bw_private.rooms enable row level security;
alter table bw_private.teams enable row level security;
alter table bw_private.members enable row level security;
alter table bw_private.decisions enable row level security;
alter table bw_private.results enable row level security;
alter table bw_private.messages enable row level security;
alter table bw_private.role_audit enable row level security;

create function bw_private.sync_profile() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into bw_private.profiles(id, name)
  values (new.id, coalesce(nullif(left(btrim(new.raw_user_meta_data->>'display_name'),70),''), 'Participant'))
  on conflict (id) do nothing;
  return new;
end;
$$;

create trigger bw_profile_on_signup after insert on auth.users
for each row execute function bw_private.sync_profile();

insert into bw_private.profiles(id, name)
select id, coalesce(nullif(left(btrim(raw_user_meta_data->>'display_name'),70),''), 'Participant')
from auth.users on conflict do nothing;

create function bw_private.role() returns text
language sql stable security definer set search_path = '' as $$
  select role from bw_private.profiles where id = auth.uid()
$$;
create function bw_private.is_staff(r uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce(bw_private.role() = 'admin' or
    (bw_private.role() = 'professor' and exists
      (select 1 from bw_private.rooms where id = r and owner = auth.uid())), false)
$$;
create function bw_private.team_for(r uuid) returns uuid
language sql stable security definer set search_path = '' as $$
  select team_id from bw_private.members
  where room_id = r and user_id = auth.uid() and bw_private.role() = 'student'
$$;
create function bw_private.event_visible(r uuid, t uuid, u uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce(u = auth.uid() or
    (r is not null and (bw_private.is_staff(r) or
      (bw_private.team_for(r) is not null and (t is null or t = bw_private.team_for(r))))), false)
$$;
create policy bw_event_read on public.bw_events for select to authenticated
using (bw_private.event_visible(room_id, team_id, user_id));

create function bw_private.emit(r uuid, t uuid default null, u uuid default null)
returns void language plpgsql set search_path = '' as $$
begin
  -- Les événements signalent une invalidation. Les données restent dans la base.
  if random() < 0.025 then
    delete from public.bw_events where id in (
      select id from public.bw_events where created_at < now() - interval '2 days'
      order by created_at limit 100 for update skip locked
    );
  end if;
  insert into public.bw_events(room_id, team_id, user_id) values (r,t,u);
end;
$$;

create function bw_private.required_integer(p jsonb, k text, low integer, high integer)
returns integer language plpgsql immutable set search_path = '' as $$
declare v text := p->>k;
begin
  if v is null or jsonb_typeof(p->k) <> 'number' or v !~ '^-?[0-9]{1,9}$' or v::bigint not between low and high then
    raise exception 'Valeur invalide pour le champ %.', k;
  end if;
  return v::integer;
end;
$$;

create function public.bw_create_room(p jsonb) returns uuid
language plpgsql security definer set search_path = '' as $$
declare r uuid; title text := btrim(p->>'title');
begin
  if coalesce(bw_private.role(), '') not in ('professor','admin') then
    raise exception 'Action réservée au professeur.';
  end if;
  if title is null or char_length(title) not between 3 and 80 then
    raise exception 'Le titre doit comporter entre 3 et 80 caractères.';
  end if;
  insert into bw_private.rooms(owner,title,max_rounds,demand,start_cash)
  values (auth.uid(),title,bw_private.required_integer(p,'max_rounds',1,20),
    bw_private.required_integer(p,'demand',20,4000),
    bw_private.required_integer(p,'start_cash',20000,1000000))
  returning id into r;
  perform bw_private.emit(r);
  return r;
end;
$$;

create function public.bw_add_team(p jsonb) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  r uuid := (p->>'room')::uuid;
  item bw_private.rooms%rowtype;
  label text := btrim(p->>'name');
  t uuid;
begin
  if not bw_private.is_staff(r) then raise exception 'Simulation inaccessible.'; end if;
  select * into item from bw_private.rooms where id = r for update;
  if item.id is null or item.round <> 1 or item.finished then
    raise exception 'Les entreprises sont constituées avant la première clôture.';
  end if;
  if label is null or char_length(label) not between 2 and 50 then
    raise exception 'Le nom doit comporter entre 2 et 50 caractères.';
  end if;
  if (select count(*) from bw_private.teams where room_id = r) >= 16
     or exists (select 1 from bw_private.teams where room_id = r and lower(name) = lower(label)) then
    raise exception 'Nom déjà utilisé ou limite d’entreprises atteinte.';
  end if;
  insert into bw_private.teams(room_id,name,cash) values (r,label,item.start_cash)
  returning id into t;
  perform bw_private.emit(r);
  return t;
end;
$$;

create function public.bw_join(p jsonb) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  t bw_private.teams%rowtype;
  r bw_private.rooms%rowtype;
  existing uuid;
begin
  if bw_private.role() is distinct from 'student' then
    raise exception 'Cette action est réservée aux étudiants.';
  end if;
  select * into t from bw_private.teams where code = upper(btrim(p->>'code'));
  if t.id is null then raise exception 'Code d’équipe invalide.'; end if;
  select * into r from bw_private.rooms where id = t.room_id for update;
  select team_id into existing from bw_private.members where room_id = r.id and user_id = auth.uid();
  if existing = t.id then return r.id; end if;
  if r.round <> 1 or r.finished or existing is not null then
    raise exception 'L’inscription à cette équipe est fermée.';
  end if;
  if (select count(*) from bw_private.members where team_id = t.id) >= 8 then
    raise exception 'Cette équipe compte déjà huit personnes.';
  end if;
  insert into bw_private.members(user_id,room_id,team_id) values (auth.uid(),r.id,t.id);
  perform bw_private.emit(r.id);
  return r.id;
end;
$$;

create function public.bw_decision(p jsonb) returns integer
language plpgsql security definer set search_path = '' as $$
declare
  r uuid := (p->>'room')::uuid;
  item bw_private.rooms%rowtype;
  t bw_private.teams%rowtype;
  team uuid;
  prior integer;
  paid integer;
  made integer;
  advertised integer;
  improved integer;
  borrowed integer;
begin
  team := bw_private.team_for(r);
  if team is null then raise exception 'Équipe requise.'; end if;
  select * into item from bw_private.rooms where id = r for update;
  if item.finished or item.round is distinct from bw_private.required_integer(p,'round',1,20)
  then raise exception 'Ce tour est déjà clôturé. Actualisez la simulation.'; end if;
  select * into t from bw_private.teams where id = team;
  select version into prior from bw_private.decisions
  where room_id = r and round = item.round and team_id = team;
  prior := coalesce(prior, 0);
  if prior <> bw_private.required_integer(p,'version',0,999999999) then
    raise exception 'La décision a changé. Rechargez la fiche.';
  end if;
  paid := bw_private.required_integer(p,'price',850,3700);
  made := bw_private.required_integer(p,'production',0,240);
  advertised := bw_private.required_integer(p,'marketing',0,50000);
  improved := bw_private.required_integer(p,'quality',0,40000);
  borrowed := bw_private.required_integer(p,'loan',0,100000);
  if t.debt + borrowed > 200000 then raise exception 'Plafond de dette dépassé.'; end if;
  if (made * 680 + advertised + improved) > 0
    and made * 680 + advertised + improved + 12000 > t.cash + borrowed then
    raise exception 'Trésorerie insuffisante pour ce programme.';
  end if;
  insert into bw_private.decisions(room_id,team_id,round,price,production,marketing,quality,loan,version)
  values (r,team,item.round,paid,made,advertised,improved,borrowed,prior+1)
  on conflict (room_id,round,team_id) do update set
    price = excluded.price, production = excluded.production, marketing = excluded.marketing,
    quality = excluded.quality, loan = excluded.loan, version = excluded.version;
  perform bw_private.emit(r);
  return prior + 1;
end;
$$;

create function public.bw_resolve(p jsonb) returns integer
language plpgsql security definer set search_path = '' as $$
<<resolution>>
declare
  r uuid := (p->>'room')::uuid;
  item bw_private.rooms%rowtype;
  planned jsonb;
  row jsonb;
  weights integer[] := array[]::integer[];
  sales integer[] := array[]::integer[];
  capacity integer[] := array[]::integer[];
  priority integer[];
  remaining integer;
  total integer;
  eligible integer;
  share integer;
  units integer;
  i integer;
  initial_debt bigint;
  loan integer;
  paid integer;
  made integer;
  marketing integer;
  quality integer;
  interest bigint;
  principal bigint;
  revenue bigint;
  expense bigint;
  cash bigint;
  debt bigint;
  stock integer;
begin
  if not bw_private.is_staff(r) then raise exception 'Simulation inaccessible.'; end if;
  select * into item from bw_private.rooms where id = r for update;
  if item.id is null or item.finished
    or item.round <> bw_private.required_integer(p,'round',1,20) then
    raise exception 'Ce tour est déjà clôturé. Actualisez la simulation.';
  end if;
  select jsonb_agg(to_jsonb(schedule) order by id) into planned
  from (
    select t.id,t.name,t.cash,t.debt,t.stock,
      coalesce(d.price,1800) as price,
      coalesce(d.production,case when t.cash >= 62800 then 60 else 0 end) as production,
      coalesce(d.marketing,case when t.cash >= 62800 then 6000 else 0 end) as marketing,
      coalesce(d.quality,case when t.cash >= 62800 then 4000 else 0 end) as quality,
      coalesce(d.loan,0) as loan
    from bw_private.teams t
    left join bw_private.decisions d on d.room_id = r and d.team_id = t.id and d.round = item.round
    where t.room_id = r
  ) schedule;
  if planned is null then raise exception 'Créez au moins une entreprise.'; end if;
  for row in select * from jsonb_array_elements(planned) loop
    weights := array_append(weights, 100 + (3700 - (row->>'price')::integer)/25
      + (row->>'marketing')::integer/500 + (row->>'quality')::integer/600);
    capacity := array_append(capacity, (row->>'stock')::integer + (row->>'production')::integer);
  end loop;
  select sum(w)::integer into total from unnest(weights) w;
  select array_agg(n order by weights[n] desc, n) into priority
  from generate_subscripts(weights, 1) n;
  remaining := item.demand;
  for i in 1..cardinality(weights) loop
    units := least(capacity[i], item.demand * weights[i] / total);
    sales := array_append(sales, units);
    remaining := remaining - units;
  end loop;
  while remaining > 0 loop
    select count(*)::integer into eligible from unnest(priority) n where sales[n] < capacity[n];
    exit when eligible = 0;
    share := greatest(1, remaining / eligible);
    foreach i in array priority loop
      exit when remaining = 0;
      units := least(share, remaining, capacity[i] - sales[i]);
      sales[i] := sales[i] + units;
      remaining := remaining - units;
    end loop;
  end loop;
  for i in 1..cardinality(weights) loop
    row := planned->(i-1);
    loan := (row->>'loan')::integer;
    paid := (row->>'price')::integer;
    made := (row->>'production')::integer;
    marketing := (row->>'marketing')::integer;
    quality := (row->>'quality')::integer;
    initial_debt := (row->>'debt')::bigint + loan;
    interest := (initial_debt * 3 + 99) / 100;
    principal := (initial_debt + 4) / 5;
    revenue := sales[i] * paid;
    expense := 12000 + sales[i] * 680 + marketing + quality + interest;
    cash := (row->>'cash')::bigint + loan + revenue - (expense - sales[i]*680 + made*680) - principal;
    debt := initial_debt - principal;
    stock := capacity[i] - sales[i];
    update bw_private.teams t set cash = resolution.cash, debt = resolution.debt, stock = resolution.stock
    where t.id = (row->>'id')::uuid;
    insert into bw_private.results(room_id,team_id,round,report)
    values (r,(row->>'id')::uuid,item.round,jsonb_build_object(
      'team_id',row->>'id','name',row->>'name','round',item.round,'sold',sales[i],
      'price',paid,'production',made,'marketing',marketing,'quality',quality,'loan',loan,
      'cash',cash,'debt',debt,'stock',stock,'revenue',revenue,'expense',expense,
      'interest',interest,'principal',principal,'profit',revenue-expense,'equity',cash+stock*680-debt));
  end loop;
  update bw_private.rooms set round = least(item.round+1,item.max_rounds),
    finished = item.round = item.max_rounds where id = r;
  perform bw_private.emit(r);
  return item.round;
end;
$$;

create function public.bw_message(p jsonb) returns bigint
language plpgsql security definer set search_path = '' as $$
declare
  r uuid := (p->>'room')::uuid;
  t uuid := (p->>'team')::uuid;
  own uuid := bw_private.team_for(r);
  body text := btrim(p->>'body');
  message_id bigint;
  username text;
begin
  if not bw_private.is_staff(r) and (own is null or (t is not null and own <> t)) then
    raise exception 'Vous n’avez pas accès à ce canal.';
  end if;
  if t is not null and not exists (select 1 from bw_private.teams where id = t and room_id = r) then
    raise exception 'Canal introuvable.';
  end if;
  if body is null or char_length(body) not between 1 and 1000 then
    raise exception 'Le message doit comporter entre 1 et 1 000 caractères.';
  end if;
  select name into username from bw_private.profiles where id = auth.uid() for update;
  if (select count(*) from bw_private.messages
    where author_id = auth.uid() and created_at > now() - interval '1 minute') >= 12 then
    raise exception 'Trop de messages en une minute.';
  end if;
  insert into bw_private.messages(room_id,team_id,author_id,author,body)
  values (r,t,auth.uid(),username,body) returning id into message_id;
  perform bw_private.emit(r,t);
  return message_id;
end;
$$;

create function public.bw_set_role(p jsonb) returns text
language plpgsql security definer set search_path = '' as $$
declare
  account uuid := (p->>'account')::uuid;
  requested text := p->>'role';
  current_role text;
begin
  if bw_private.role() is distinct from 'admin' then
    raise exception 'Action réservée au super administrateur.';
  end if;
  if requested is null or requested not in ('student','professor') then
    raise exception 'Sélectionnez le rôle étudiant ou professeur.';
  end if;
  select role into current_role from bw_private.profiles where id = account for update;
  if current_role is null or current_role = 'admin' then raise exception 'Ce compte ne peut pas être modifié.'; end if;
  if current_role <> requested then
    update bw_private.profiles set role = requested where id = account;
    insert into bw_private.role_audit(actor,account,previous_role,new_role)
      values (auth.uid(),account,current_role,requested);
    perform bw_private.emit(null,null,account);
  end if;
  return requested;
end;
$$;

create function public.bw_accounts(p jsonb) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare term text := lower(left(btrim(coalesce(p->>'query','')),80));
begin
  if bw_private.role() is distinct from 'admin' then
    raise exception 'Action réservée au super administrateur.';
  end if;
  return coalesce((
    select jsonb_agg(to_jsonb(matched_account) order by matched_account.name, matched_account.email, matched_account.id)
    from (
      select f.id,f.name,u.email,f.role
      from bw_private.profiles f join auth.users u on u.id = f.id
      where term = '' or strpos(lower(f.name),term)>0 or strpos(lower(u.email),term)>0
      order by f.name,u.email,f.id limit 100
    ) matched_account
  ), '[]'::jsonb);
end;
$$;

create function public.bw_dashboard(p jsonb) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  requested uuid := (p->>'room')::uuid;
  selected bw_private.rooms%rowtype;
  profile bw_private.profiles%rowtype;
  room_list jsonb;
  room_data jsonb;
  own uuid;
  staff boolean;
begin
  select * into profile from bw_private.profiles where id = auth.uid();
  if profile.id is null then raise exception 'Profil introuvable. Reconnectez-vous.'; end if;
  select coalesce(jsonb_agg(to_jsonb(r) order by r.finished,r.created_at desc,r.id),'[]'::jsonb)
    into room_list from (
      select id,title,round,max_rounds,demand,finished,created_at from bw_private.rooms
      where bw_private.is_staff(id) or bw_private.team_for(id) is not null
    ) r;
  select * into selected from bw_private.rooms
  where id = requested and (bw_private.is_staff(id) or bw_private.team_for(id) is not null);
  if selected.id is null and jsonb_array_length(room_list) > 0 then
    select * into selected from bw_private.rooms where id = (room_list->0->>'id')::uuid;
  end if;
  if selected.id is not null then
    own := bw_private.team_for(selected.id);
    staff := bw_private.is_staff(selected.id);
    room_data := (to_jsonb(selected) - 'owner') || jsonb_build_object(
      'team_id',own,
      'teams',coalesce((
        select jsonb_agg(
          (to_jsonb(t) - 'room_id' - 'code') || jsonb_build_object(
            'equity',t.cash+t.stock*680-t.debt,
            'member_count',(select count(*) from bw_private.members m where m.team_id=t.id)
          ) || case when staff or t.id = own then jsonb_build_object('code',t.code) else '{}'::jsonb end
          order by t.cash+t.stock*680-t.debt desc,t.id
        ) from bw_private.teams t where t.room_id = selected.id
      ),'[]'::jsonb),
      'history',coalesce((select jsonb_agg(report order by round desc,team_id)
        from bw_private.results where room_id=selected.id),'[]'::jsonb),
      'decision',(select to_jsonb(d) - 'room_id' - 'team_id' - 'round'
        from bw_private.decisions d where d.room_id=selected.id and d.round=selected.round
          and d.team_id=own and not selected.finished),
      'submitted',(select count(*) from bw_private.decisions d
        where d.room_id=selected.id and d.round=selected.round and not selected.finished),
      'messages',coalesce((
        select jsonb_agg(to_jsonb(m) order by m.id)
        from (select id,team_id,author,body,created_at from bw_private.messages
          where room_id=selected.id and (team_id is null or staff or team_id=own)
          order by id desc limit 200) m
      ),'[]'::jsonb)
    );
  end if;
  return jsonb_build_object('profile',to_jsonb(profile),'rooms',room_list,'room',room_data);
end;
$$;

revoke execute on all functions in schema bw_private from public, anon, authenticated;
grant execute on function bw_private.event_visible(uuid,uuid,uuid) to authenticated;
revoke execute on function public.bw_create_room(jsonb), public.bw_add_team(jsonb),
  public.bw_join(jsonb), public.bw_decision(jsonb), public.bw_resolve(jsonb),
  public.bw_message(jsonb), public.bw_set_role(jsonb), public.bw_accounts(jsonb),
  public.bw_dashboard(jsonb) from public, anon, authenticated;
grant execute on function public.bw_create_room(jsonb), public.bw_add_team(jsonb),
  public.bw_join(jsonb), public.bw_decision(jsonb), public.bw_resolve(jsonb),
  public.bw_message(jsonb), public.bw_set_role(jsonb), public.bw_accounts(jsonb),
  public.bw_dashboard(jsonb) to authenticated;


