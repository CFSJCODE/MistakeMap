-- Área de equipes de robótica: dados da equipe, perfis escolhidos pelos
-- competidores, calendário, avaliações por critério e treinos do robô.

create or replace function public.can_manage_robotics_team(p_team uuid)
returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.school_teams t
    where t.id = p_team and t.archived_at is null
      and (
        public.is_school_member(
          t.school_id, array['owner','coordinator']::text[]
        )
        or (
          t.created_by = (select auth.uid())
          and public.is_school_member(t.school_id, array['teacher']::text[])
        )
      )
  );
$$;
revoke all on function public.can_manage_robotics_team(uuid) from public, anon;
grant execute on function public.can_manage_robotics_team(uuid)
  to authenticated, service_role;

create or replace function public.join_school_team(p_code text, p_team_role text)
returns table(team_id uuid, team_name text, school_id uuid)
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := (select auth.uid());
  v_team public.school_teams%rowtype;
  v_member_count integer;
begin
  if v_uid is null then
    raise exception 'not_authenticated' using errcode = 'MM401';
  end if;
  if p_team_role is null or p_team_role not in
    ('programacao','mecanica','eletronica','estrategia') then
    raise exception 'invalid_team_role' using errcode = '22023';
  end if;
  select * into v_team from public.school_teams t
    where t.code_hash = public.code_digest(p_code) and t.archived_at is null
    for update;
  if not found then
    raise exception 'team_code_invalid' using errcode = 'MM404';
  end if;
  select count(*) into v_member_count from public.school_team_members m
    where m.team_id = v_team.id;
  if not exists (
    select 1 from public.school_team_members m
    where m.team_id = v_team.id and m.user_id = v_uid
  ) and (
    (v_team.competition = 'fll' and v_member_count >= 10)
    or (v_team.competition <> 'fll' and v_member_count >= 60)
  ) then
    raise exception 'team_full' using errcode = 'MM429';
  end if;
  insert into public.school_team_members(team_id, user_id, team_role)
    values (v_team.id, v_uid, p_team_role)
  on conflict on constraint school_team_members_pkey
    do update set team_role = excluded.team_role;
  return query select v_team.id, v_team.name, v_team.school_id;
end;
$$;
revoke all on function public.join_school_team(text, text) from public, anon;
grant execute on function public.join_school_team(text, text)
  to authenticated, service_role;

create table public.robotics_team_profiles (
  team_id uuid primary key references public.school_teams(id) on delete cascade,
  description text not null default '' check (char_length(description) <= 1600),
  robot_name text not null default '' check (char_length(robot_name) <= 120),
  season text not null default '' check (char_length(season) <= 60),
  goals text not null default '' check (char_length(goals) <= 2000),
  equipment text not null default '' check (char_length(equipment) <= 2000),
  updated_at timestamptz not null default now()
);

create table public.robotics_competitor_profiles (
  team_id uuid not null references public.school_teams(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  display_name text not null default '' check (char_length(display_name) <= 80),
  interests text not null default '' check (char_length(interests) <= 800),
  skills text not null default '' check (char_length(skills) <= 800),
  learning_goal text not null default '' check (char_length(learning_goal) <= 800),
  updated_at timestamptz not null default now(),
  primary key (team_id, user_id)
);

create table public.robotics_events (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null references public.school_teams(id) on delete cascade,
  kind text not null check (kind in
    ('meeting','mentoring','event','competition','other')),
  title text not null check (char_length(btrim(title)) between 1 and 160),
  summary text not null default '' check (char_length(summary) <= 240),
  details text not null default '' check (char_length(details) <= 4000),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  location text not null default '' check (char_length(location) <= 160),
  competition text check (competition is null or competition in
    ('obr','fll','ftc','frc','projeto','outra')),
  cancelled boolean not null default false,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (ends_at > starts_at),
  check (kind <> 'competition' or competition is not null)
);
create index robotics_events_team_date
  on public.robotics_events(team_id, starts_at desc);

create table public.robotics_event_scores (
  event_id uuid not null references public.robotics_events(id) on delete cascade,
  criterion text not null check (char_length(btrim(criterion)) between 1 and 80),
  criterion_key text generated always as (lower(btrim(criterion))) stored,
  score numeric(8,2) not null check (score >= 0),
  max_score numeric(8,2) not null check (max_score > 0 and score <= max_score),
  notes text not null default '' check (char_length(notes) <= 500),
  updated_by uuid references auth.users(id) on delete set null,
  updated_at timestamptz not null default now(),
  primary key (event_id, criterion_key)
);
create index robotics_event_scores_event on public.robotics_event_scores(event_id);

create or replace function public.validate_robotics_fll_rubric_level()
returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_competition text;
  v_area text;
begin
  select competition into v_competition
    from public.robotics_events where id = new.event_id for update;
  v_area := lower(btrim(split_part(new.criterion, '·', 1)));
  if v_competition = 'fll'
     and v_area in (
       'desafio do robô', 'core values', 'projeto de inovação', 'design do robô'
     )
     and (
       new.score < 1 or new.score > 4 or new.score <> trunc(new.score)
       or new.max_score <> 4
     ) then
    raise exception 'invalid_robotics_fll_level' using errcode = '23514';
  end if;
  return new;
end;
$$;
revoke all on function public.validate_robotics_fll_rubric_level()
  from public, anon, authenticated;
create trigger robotics_event_scores_fll_level
  before insert or update on public.robotics_event_scores
  for each row execute function public.validate_robotics_fll_rubric_level();

create or replace function public.validate_robotics_fll_event_scores()
returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.kind = 'competition' and new.competition = 'fll'
     and (old.kind is distinct from new.kind
          or old.competition is distinct from new.competition)
     and exists (
       select 1 from public.robotics_event_scores s
       where s.event_id = old.id
         and lower(btrim(split_part(s.criterion, chr(183), 1))) in (
           'desafio do robô', 'core values',
           'projeto de inovação', 'design do robô'
         )
         and (s.score < 1 or s.score > 4
              or s.score <> trunc(s.score) or s.max_score <> 4)
     ) then
    raise exception 'invalid_robotics_fll_existing_level'
      using errcode = '23514';
  end if;
  return new;
end;
$$;
revoke all on function public.validate_robotics_fll_event_scores()
  from public, anon, authenticated;
create trigger robotics_events_fll_scores
  before update of kind, competition on public.robotics_events
  for each row execute function public.validate_robotics_fll_event_scores();

create table public.robotics_robot_runs (
  id uuid primary key default gen_random_uuid(),
  team_id uuid not null references public.school_teams(id) on delete cascade,
  performed_by uuid not null references auth.users(id) on delete cascade,
  duration_seconds smallint not null default 150 check (duration_seconds = 150),
  score numeric(8,2) not null check (score >= 0),
  notes text not null default '' check (char_length(notes) <= 500),
  created_at timestamptz not null default now()
);
create index robotics_robot_runs_team_date
  on public.robotics_robot_runs(team_id, created_at desc);

alter table public.robotics_team_profiles enable row level security;
alter table public.robotics_competitor_profiles enable row level security;
alter table public.robotics_events enable row level security;
alter table public.robotics_event_scores enable row level security;
alter table public.robotics_robot_runs enable row level security;

revoke all on public.robotics_team_profiles, public.robotics_competitor_profiles,
  public.robotics_events, public.robotics_event_scores, public.robotics_robot_runs
  from public, anon, authenticated;
grant all on public.robotics_team_profiles, public.robotics_competitor_profiles,
  public.robotics_events, public.robotics_event_scores, public.robotics_robot_runs
  to service_role;
grant select, insert, update on public.robotics_team_profiles,
  public.robotics_competitor_profiles, public.robotics_events,
  public.robotics_event_scores to authenticated;
grant select, insert on public.robotics_robot_runs to authenticated;

create policy robotics_team_profiles_read on public.robotics_team_profiles
  for select to authenticated
  using (public.is_team_member(team_id)
         or public.can_manage_robotics_team(team_id));
create policy robotics_team_profiles_write on public.robotics_team_profiles
  for all to authenticated
  using (public.can_manage_robotics_team(team_id))
  with check (public.can_manage_robotics_team(team_id));

create policy robotics_competitor_profiles_read
  on public.robotics_competitor_profiles for select to authenticated
  using (public.is_team_member(team_id)
         or public.can_manage_robotics_team(team_id));
create policy robotics_competitor_profiles_insert
  on public.robotics_competitor_profiles for insert to authenticated
  with check (user_id = (select auth.uid())
              and public.is_team_member(team_id));
create policy robotics_competitor_profiles_update
  on public.robotics_competitor_profiles for update to authenticated
  using (user_id = (select auth.uid())
         and public.is_team_member(team_id))
  with check (user_id = (select auth.uid())
              and public.is_team_member(team_id));

create policy robotics_events_read on public.robotics_events
  for select to authenticated
  using (public.is_team_member(team_id)
         or public.can_manage_robotics_team(team_id));
create policy robotics_events_write on public.robotics_events
  for all to authenticated
  using (public.can_manage_robotics_team(team_id))
  with check (public.can_manage_robotics_team(team_id));

create policy robotics_event_scores_read on public.robotics_event_scores
  for select to authenticated
  using (exists (
    select 1 from public.robotics_events e
    where e.id = event_id and
      (public.is_team_member(e.team_id)
       or public.can_manage_robotics_team(e.team_id))
  ));
create policy robotics_event_scores_write on public.robotics_event_scores
  for all to authenticated
  using (exists (
    select 1 from public.robotics_events e
    where e.id = event_id and e.kind = 'competition'
      and public.can_manage_robotics_team(e.team_id)
  ))
  with check (exists (
    select 1 from public.robotics_events e
    where e.id = event_id and e.kind = 'competition'
      and public.can_manage_robotics_team(e.team_id)
  ));

create policy robotics_robot_runs_read on public.robotics_robot_runs
  for select to authenticated
  using (public.is_team_member(team_id)
         or public.can_manage_robotics_team(team_id));
create policy robotics_robot_runs_insert on public.robotics_robot_runs
  for insert to authenticated
  with check (performed_by = (select auth.uid())
              and public.is_team_member(team_id)
              and duration_seconds = 150);
