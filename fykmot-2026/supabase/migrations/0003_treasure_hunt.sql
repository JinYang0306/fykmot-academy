-- FYKMOT Treasure Hunt v1
-- Apply after 0001_init.sql and 0002_long_term_platform.sql.
create extension if not exists pgcrypto;

create table if not exists public.treasure_games (
  id uuid primary key default gen_random_uuid(),
  room_code text not null unique check (room_code ~ '^[0-9]{6}$'),
  host_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'waiting' check (status in ('waiting','live','ended')),
  current_round integer not null default 1 check (current_round between 1 and 10),
  active_team_index integer not null default 0 check (active_team_index between 0 and 3),
  map_size integer not null default 9 check (map_size = 9),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.treasure_teams (
  id uuid primary key default gen_random_uuid(),
  game_id uuid not null references public.treasure_games(id) on delete cascade,
  team_order integer not null check (team_order between 0 and 3),
  team_key text not null,
  name text not null,
  emoji text not null,
  color text not null,
  gold integer not null default 100 check (gold >= 0),
  ap integer not null default 5 check (ap between 0 and 5),
  score integer not null default 0,
  pos_x integer not null check (pos_x between 1 and 9),
  pos_y integer not null check (pos_y between 1 and 9),
  unique(game_id, team_order),
  unique(game_id, team_key)
);
create table if not exists public.treasure_tiles (
  id uuid primary key default gen_random_uuid(),
  game_id uuid not null references public.treasure_games(id) on delete cascade,
  x integer not null check (x between 1 and 9),
  y integer not null check (y between 1 and 9),
  terrain text not null default 'plain' check (terrain in ('plain','forest','mountain','desert','river','ruins','castle')),
  explored boolean not null default false,
  treasure_type text check (treasure_type in ('bronze','silver','gold','legendary')),
  treasure_value integer not null default 0,
  treasure_found boolean not null default false,
  trap_active boolean not null default false,
  trap_owner_team_id uuid references public.treasure_teams(id) on delete set null,
  unique(game_id,x,y)
);
create table if not exists public.treasure_logs (
  id bigint generated always as identity primary key,
  game_id uuid not null references public.treasure_games(id) on delete cascade,
  team_id uuid references public.treasure_teams(id) on delete set null,
  action text not null,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists treasure_teams_game_idx on public.treasure_teams(game_id,team_order);
create index if not exists treasure_tiles_game_idx on public.treasure_tiles(game_id,x,y);
create index if not exists treasure_logs_game_idx on public.treasure_logs(game_id,created_at desc);

-- Challenge answers stay server-side; student/public clients never receive this table.
create table if not exists public.treasure_challenges (
  treasure_type text primary key check (treasure_type in ('bronze','silver','gold','legendary')),
  title text not null,
  body text not null,
  answer text not null,
  value integer not null
);
insert into public.treasure_challenges(treasure_type,title,body,answer,value) values
 ('bronze','Bronze Challenge','Evaluate 3² + 4².','25',20),
 ('silver','Silver Challenge','How many positive divisors does 36 have?','9',40),
 ('gold','Gold Challenge','How many ways can you choose 2 students from 6 students?','15',70),
 ('legendary','Legendary Challenge','Find the remainder when 2¹⁰ is divided by 7.','2',120)
on conflict(treasure_type) do update set title=excluded.title,body=excluded.body,answer=excluded.answer,value=excluded.value;
alter table public.treasure_challenges enable row level security;
revoke all on public.treasure_challenges from anon,authenticated;

create or replace function public.is_treasure_host(p_game_id uuid)
returns boolean language sql stable security definer set search_path=public as $$
  select exists(select 1 from public.treasure_games where id=p_game_id and host_id=auth.uid());
$$;

alter table public.treasure_games enable row level security;
alter table public.treasure_teams enable row level security;
alter table public.treasure_tiles enable row level security;
alter table public.treasure_logs enable row level security;

drop policy if exists "treasure host reads game" on public.treasure_games;
create policy "treasure host reads game" on public.treasure_games for select to authenticated using(host_id=auth.uid());
drop policy if exists "treasure host reads teams" on public.treasure_teams;
create policy "treasure host reads teams" on public.treasure_teams for select to authenticated using(public.is_treasure_host(game_id));
drop policy if exists "treasure host reads tiles" on public.treasure_tiles;
create policy "treasure host reads tiles" on public.treasure_tiles for select to authenticated using(public.is_treasure_host(game_id));
drop policy if exists "treasure host reads logs" on public.treasure_logs;
create policy "treasure host reads logs" on public.treasure_logs for select to authenticated using(public.is_treasure_host(game_id));
grant select on public.treasure_games,public.treasure_teams,public.treasure_tiles,public.treasure_logs to authenticated;
grant execute on function public.is_treasure_host(uuid) to authenticated;

create or replace function public.create_treasure_game()
returns jsonb language plpgsql security definer set search_path=public as $$
declare
  v_game public.treasure_games;
  v_code text;
  v_team public.treasure_teams;
  v_names text[] := array['Fire Kingdom','Ocean Kingdom','Forest Kingdom','Golden Kingdom'];
  v_keys text[] := array['red','blue','green','yellow'];
  v_emojis text[] := array['🔥','🌊','🌲','👑'];
  v_colors text[] := array['#c94c50','#4288c7','#32966b','#c49a35'];
  v_x integer[] := array[1,9,1,9];
  v_y integer[] := array[1,1,9,9];
  i integer;
begin
  if auth.uid() is null then raise exception 'Sign in required'; end if;
  loop
    v_code := lpad((floor(random()*1000000))::int::text,6,'0');
    exit when not exists(select 1 from public.treasure_games where room_code=v_code);
  end loop;
  insert into public.treasure_games(room_code,host_id) values(v_code,auth.uid()) returning * into v_game;
  for i in 1..4 loop
    insert into public.treasure_teams(game_id,team_order,team_key,name,emoji,color,pos_x,pos_y)
    values(v_game.id,i-1,v_keys[i],v_names[i],v_emojis[i],v_colors[i],v_x[i],v_y[i]);
  end loop;
  for i in 1..9 loop
    insert into public.treasure_tiles(game_id,x,y,terrain)
    select v_game.id,i,j,
      case when random()<0.12 then 'forest'
           when random()<0.22 then 'mountain'
           when random()<0.30 then 'desert'
           when random()<0.36 then 'river'
           when random()<0.43 then 'ruins'
           when random()<0.48 then 'castle'
           else 'plain' end
    from generate_series(1,9) as j;
  end loop;
  with picks as (
    select id,row_number() over(order by random()) as rn
    from public.treasure_tiles
    where game_id=v_game.id and not ((x=1 and y=1) or (x=9 and y=1) or (x=1 and y=9) or (x=9 and y=9))
    limit 20
  )
  update public.treasure_tiles t
  set treasure_type=case when p.rn<=8 then 'bronze' when p.rn<=14 then 'silver' when p.rn<=18 then 'gold' else 'legendary' end,
      treasure_value=case when p.rn<=8 then 20 when p.rn<=14 then 40 when p.rn<=18 then 70 else 120 end
  from picks p where t.id=p.id;
  insert into public.treasure_logs(game_id,action,details) values(v_game.id,'game_created',jsonb_build_object('map_size',9,'treasures',20));
  return jsonb_build_object('id',v_game.id,'room_code',v_game.room_code,'status',v_game.status);
end;
$$;

create or replace function public.host_treasure_action(p_game_id uuid,p_team_id uuid,p_action text,p_payload jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path=public as $$
declare
  g public.treasure_games;
  t public.treasure_teams;
  target public.treasure_teams;
  tile public.treasure_tiles;
  nx integer;
  ny integer;
  cost integer;
  amount integer;
  won boolean;
  v_clue text;\n  v_correct boolean;\n  v_challenge public.treasure_challenges;
begin
  select * into g from public.treasure_games where id=p_game_id for update;
  if not found or g.host_id<>auth.uid() then raise exception 'Host permission required'; end if;
  if p_action='start' then
    if g.status<>'waiting' then raise exception 'Game already started'; end if;
    update public.treasure_games set status='live',updated_at=now() where id=p_game_id;
    select * into t from public.treasure_teams where game_id=p_game_id and team_order=0;
    insert into public.treasure_logs(game_id,team_id,action) values(p_game_id,t.id,'game_started');
    return jsonb_build_object('ok',true);
  end if;
  if g.status<>'live' then raise exception 'Game is not live'; end if;
  select * into t from public.treasure_teams where id=p_team_id and game_id=p_game_id for update;
  if not found then raise exception 'Unknown team'; end if;
  if p_action<>'end_turn' and t.team_order<>g.active_team_index then raise exception 'It is not this team''s turn'; end if;

  if p_action='move' then
    nx := (p_payload->>'x')::integer; ny := (p_payload->>'y')::integer;
    if abs(nx-t.pos_x)+abs(ny-t.pos_y)<>1 then raise exception 'Move exactly one adjacent tile'; end if;
    select * into tile from public.treasure_tiles where game_id=p_game_id and x=nx and y=ny;
    cost := case when tile.terrain in ('mountain','river') then 2 else 1 end;
    if t.ap<cost then raise exception 'Not enough AP'; end if;
    update public.treasure_teams set pos_x=nx,pos_y=ny,ap=ap-cost where id=t.id;
    if tile.trap_active and tile.trap_owner_team_id<>t.id then
      update public.treasure_teams set ap=greatest(0,ap-2) where id=t.id;
      update public.treasure_tiles set trap_active=false,trap_owner_team_id=null where id=tile.id;
    end if;
    insert into public.treasure_logs(game_id,team_id,action,details) values(p_game_id,t.id,'move',jsonb_build_object('x',nx,'y',ny,'cost',cost));
    return jsonb_build_object('ok',true,'cost',cost);
  elsif p_action='explore' then
    if t.ap<2 then raise exception 'Explore costs 2 AP'; end if;
    select * into tile from public.treasure_tiles where game_id=p_game_id and x=t.pos_x and y=t.pos_y for update;
    update public.treasure_tiles set explored=true where id=tile.id;
    update public.treasure_teams set ap=ap-2 where id=t.id;
    insert into public.treasure_logs(game_id,team_id,action,details) values(p_game_id,t.id,'explore',jsonb_build_object('x',t.pos_x,'y',t.pos_y,'found',tile.treasure_type is not null and not tile.treasure_found));
    select * into v_challenge from public.treasure_challenges where treasure_type=tile.treasure_type;\n    return jsonb_build_object('ok',true,'found',tile.treasure_type is not null and not tile.treasure_found,'type',tile.treasure_type,'title',v_challenge.title,'body',v_challenge.body,'value',tile.treasure_value);
  elsif p_action='resolve_treasure' then
    if t.ap<1 then raise exception 'Dig costs 1 AP'; end if;
    select * into tile from public.treasure_tiles where game_id=p_game_id and x=t.pos_x and y=t.pos_y for update;
    if not tile.explored or tile.treasure_type is null or tile.treasure_found then raise exception 'No available treasure here'; end if;
    select * into v_challenge from public.treasure_challenges where treasure_type=tile.treasure_type;
    if coalesce((p_payload->>'manual')::boolean,false) then
      v_correct := coalesce((p_payload->>'manual_correct')::boolean,false);
    else
      v_correct := lower(trim(coalesce(p_payload->>'answer',''))) = lower(trim(v_challenge.answer));
    end if;
    if v_correct then
      update public.treasure_tiles set treasure_found=true where id=tile.id;
      update public.treasure_teams set ap=ap-1,gold=gold+tile.treasure_value where id=t.id;
    else
      update public.treasure_teams set ap=ap-1 where id=t.id;
    end if;
    insert into public.treasure_logs(game_id,team_id,action,details) values(p_game_id,t.id,'treasure_attempt',jsonb_build_object('correct',v_correct,'value',tile.treasure_value));
    return jsonb_build_object('ok',true,'correct',v_correct,'value',case when v_correct then tile.treasure_value else 0 end);
  elsif p_action='buy_clue' then
    if t.ap<1 or t.gold<10 then raise exception 'Clue costs 1 AP and 10 Gold'; end if;
    update public.treasure_teams set ap=ap-1,gold=gold-10 where id=t.id;
    select case when exists(select 1 from public.treasure_tiles z where z.game_id=p_game_id and z.treasure_type is not null and not z.treasure_found and abs(z.x-t.pos_x)<=1 and abs(z.y-t.pos_y)<=1)
      then 'A treasure is hidden within one tile of your current position.' else 'No treasure is hidden in the eight surrounding tiles.' end into v_clue;
    insert into public.treasure_logs(game_id,team_id,action,details) values(p_game_id,t.id,'buy_clue',jsonb_build_object('clue',v_clue));
    return jsonb_build_object('ok',true,'clue',v_clue);
  elsif p_action='set_trap' then
    nx := coalesce((p_payload->>'x')::integer,t.pos_x); ny := coalesce((p_payload->>'y')::integer,t.pos_y);
    if abs(nx-t.pos_x)+abs(ny-t.pos_y)>1 then raise exception 'Trap must be on your tile or an adjacent tile'; end if;
    if t.ap<2 or t.gold<30 then raise exception 'Trap costs 2 AP and 30 Gold'; end if;
    update public.treasure_tiles set trap_active=true,trap_owner_team_id=t.id where game_id=p_game_id and x=nx and y=ny;
    update public.treasure_teams set ap=ap-2,gold=gold-30 where id=t.id;
    insert into public.treasure_logs(game_id,team_id,action,details) values(p_game_id,t.id,'set_trap',jsonb_build_object('x',nx,'y',ny));
    return jsonb_build_object('ok',true);
  elsif p_action='attack' then
    if t.ap<2 or t.gold<10 then raise exception 'Attack costs 2 AP and 10 Gold'; end if;
    select * into target from public.treasure_teams where id=(p_payload->>'target_team_id')::uuid and game_id=p_game_id for update;
    if not found or target.id=t.id then raise exception 'Invalid target team'; end if;
    if abs(target.pos_x-t.pos_x)+abs(target.pos_y-t.pos_y)>1 then raise exception 'Target must be on an adjacent tile'; end if;
    won := floor(random()*6+1)>floor(random()*6+1);
    update public.treasure_teams set ap=ap-2,gold=gold-10 where id=t.id;
    if won then
      amount:=least(20,target.gold);
      update public.treasure_teams set gold=gold-amount where id=target.id;
      update public.treasure_teams set gold=gold+amount where id=t.id;
    end if;
    insert into public.treasure_logs(game_id,team_id,action,details) values(p_game_id,t.id,'attack',jsonb_build_object('target',target.name,'won',won,'amount',case when won then amount else 0 end));
    return jsonb_build_object('ok',true,'won',won,'amount',case when won then amount else 0 end);
  elsif p_action='end_turn' then
    if g.active_team_index=3 then
      if g.current_round>=10 then
        update public.treasure_games set status='ended',updated_at=now() where id=p_game_id;
      else
        update public.treasure_games set current_round=current_round+1,active_team_index=0,updated_at=now() where id=p_game_id;
        update public.treasure_teams set ap=5 where game_id=p_game_id;
      end if;
    else
      update public.treasure_games set active_team_index=active_team_index+1,updated_at=now() where id=p_game_id;
    end if;
    insert into public.treasure_logs(game_id,team_id,action,details) values(p_game_id,t.id,'end_turn',jsonb_build_object('round',g.current_round));
    return jsonb_build_object('ok',true);
  else
    raise exception 'Unknown action';
  end if;
end;
$$;

create or replace function public.get_treasure_public_state(p_room_code text)
returns jsonb language plpgsql stable security definer set search_path=public as $$
declare g public.treasure_games; v_teams jsonb;
begin
  select * into g from public.treasure_games where room_code=p_room_code;
  if not found then raise exception 'Game not found'; end if;
  select coalesce(jsonb_agg(jsonb_build_object('name',name,'emoji',emoji,'color',color,'gold',gold,'score',score) order by team_order),'[]'::jsonb)
  into v_teams from public.treasure_teams where game_id=g.id;
  return jsonb_build_object('room_code',g.room_code,'status',g.status,'round',g.current_round,'teams',v_teams);
end;
$$;

grant execute on function public.create_treasure_game() to authenticated;
grant execute on function public.host_treasure_action(uuid,uuid,text,jsonb) to authenticated;
grant execute on function public.get_treasure_public_state(text) to anon,authenticated;

-- Explicitly remove PostgreSQL's default PUBLIC execution on privileged RPCs.
revoke all on function public.is_treasure_host(uuid) from public, anon;
revoke all on function public.create_treasure_game() from public, anon;
revoke all on function public.host_treasure_action(uuid,uuid,text,jsonb) from public, anon;
revoke all on function public.get_treasure_public_state(text) from public;
grant execute on function public.is_treasure_host(uuid) to authenticated;
grant execute on function public.create_treasure_game() to authenticated;
grant execute on function public.host_treasure_action(uuid,uuid,text,jsonb) to authenticated;
grant execute on function public.get_treasure_public_state(text) to anon,authenticated;
