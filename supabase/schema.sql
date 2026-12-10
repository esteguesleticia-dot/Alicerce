-- ALICERCE | Banco de dados Supabase
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '',
  avatar_url text,
  created_at timestamptz not null default now()
);
create table if not exists public.projects (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  invite_code text not null unique default upper(substr(encode(gen_random_bytes(8),'hex'),1,10)),
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  start_date date,
  expected_end_date date,
  completed_at timestamptz
);
alter table public.projects add column if not exists start_date date;
alter table public.projects add column if not exists expected_end_date date;
alter table public.projects add column if not exists completed_at timestamptz;
create table if not exists public.project_members (
  project_id uuid not null references public.projects(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'member' check (role in ('admin','member')),
  display_name text not null default '',
  joined_at timestamptz not null default now(),
  primary key(project_id,user_id)
);
create table if not exists public.categories (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.projects(id) on delete cascade,
  name text not null,
  color text not null default '#4774ee',
  icon text not null default 'shapes',
  is_default boolean not null default false,
  created_at timestamptz not null default now(),
  unique(project_id,name)
);
create table if not exists public.expenses (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.projects(id) on delete cascade,
  description text not null,
  amount numeric(14,2) not null check(amount > 0),
  paid_at date not null default current_date,
  payer_id uuid not null references auth.users(id),
  payer_name text not null default '',
  category_id uuid references public.categories(id) on delete set null,
  category_name text not null default 'Outros',
  notes text not null default '',
  payment_method text not null default 'Pix',
  receipt_path text,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.settlements (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.projects(id) on delete cascade,
  user_id uuid not null references auth.users(id),
  person_name text not null default '',
  kind text not null check(kind in ('adiantamento','reembolso')),
  amount numeric(14,2) not null check(amount > 0),
  paid_at date not null default current_date,
  description text not null,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);

create or replace function public.is_project_member(pid uuid)
returns boolean language sql stable security definer set search_path=public
as $$ select exists(select 1 from public.project_members where project_id=pid and user_id=auth.uid()) $$;
create or replace function public.is_project_admin(pid uuid)
returns boolean language sql stable security definer set search_path=public
as $$ select exists(select 1 from public.project_members where project_id=pid and user_id=auth.uid() and role='admin') $$;

alter table public.profiles enable row level security;
alter table public.projects enable row level security;
alter table public.project_members enable row level security;
alter table public.categories enable row level security;
alter table public.expenses enable row level security;
alter table public.settlements enable row level security;

drop policy if exists "profile read self" on public.profiles;
create policy "profile read self" on public.profiles for select to authenticated using(id=auth.uid());
drop policy if exists "profile insert self" on public.profiles;
create policy "profile insert self" on public.profiles for insert to authenticated with check(id=auth.uid());
drop policy if exists "profile update self" on public.profiles;
create policy "profile update self" on public.profiles for update to authenticated using(id=auth.uid()) with check(id=auth.uid());

drop policy if exists "project member read" on public.projects;
create policy "project member read" on public.projects for select to authenticated using(public.is_project_member(id));
drop policy if exists "project creator insert" on public.projects;
create policy "project creator insert" on public.projects for insert to authenticated with check(created_by=auth.uid());
drop policy if exists "project admin update" on public.projects;
create policy "project admin update" on public.projects for update to authenticated using(public.is_project_admin(id)) with check(public.is_project_admin(id));

drop policy if exists "members see coworkers" on public.project_members;
create policy "members see coworkers" on public.project_members for select to authenticated using(public.is_project_member(project_id));
create or replace function public.is_project_creator(pid uuid)
returns boolean language sql stable security definer set search_path=public
as $ select exists(select 1 from public.projects where id=pid and created_by=auth.uid()) $;

drop policy if exists "member self join" on public.project_members;
create policy "member self join" on public.project_members for insert to authenticated with check(
  user_id=auth.uid() and public.is_project_creator(project_id)
);

-- Entrar por código de convite sem expor obras de terceiros.
create or replace function public.join_project_by_code(invite_code_input text)
returns uuid language plpgsql security definer set search_path=public
as $$
declare target public.projects%rowtype;
begin
  if auth.uid() is null then raise exception 'Faça login para entrar na obra.'; end if;
  select * into target from public.projects where invite_code=upper(trim(invite_code_input));
  if target.id is null then raise exception 'Código de convite inválido.'; end if;
  insert into public.project_members(project_id,user_id,role,display_name)
  values(target.id,auth.uid(),'member',coalesce((select full_name from public.profiles where id=auth.uid()),'Participante'))
  on conflict(project_id,user_id) do nothing;
  return target.id;
end;
$$;
grant execute on function public.join_project_by_code(text) to authenticated;
drop policy if exists "admins manage members" on public.project_members;
create policy "admins manage members" on public.project_members for update to authenticated using(public.is_project_admin(project_id)) with check(public.is_project_admin(project_id));
drop policy if exists "admins delete members" on public.project_members;
create policy "admins delete members" on public.project_members for delete to authenticated using(public.is_project_admin(project_id));

drop policy if exists "categories member read" on public.categories;
create policy "categories member read" on public.categories for select to authenticated using(public.is_project_member(project_id));
drop policy if exists "categories admin insert" on public.categories;
create policy "categories admin insert" on public.categories for insert to authenticated with check(public.is_project_admin(project_id));
drop policy if exists "categories admin update" on public.categories;
create policy "categories admin update" on public.categories for update to authenticated using(public.is_project_admin(project_id)) with check(public.is_project_admin(project_id));
drop policy if exists "categories admin delete" on public.categories;
create policy "categories admin delete" on public.categories for delete to authenticated using(public.is_project_admin(project_id));

drop policy if exists "expenses member read" on public.expenses;
create policy "expenses member read" on public.expenses for select to authenticated using(public.is_project_member(project_id));
drop policy if exists "expenses member insert" on public.expenses;
create policy "expenses member insert" on public.expenses for insert to authenticated with check(public.is_project_member(project_id) and created_by=auth.uid());
drop policy if exists "expenses admin or creator update" on public.expenses;
create policy "expenses admin or creator update" on public.expenses for update to authenticated using(public.is_project_member(project_id) and (created_by=auth.uid() or public.is_project_admin(project_id))) with check(public.is_project_member(project_id));
drop policy if exists "expenses admin or creator delete" on public.expenses;
create policy "expenses admin or creator delete" on public.expenses for delete to authenticated using(public.is_project_member(project_id) and (created_by=auth.uid() or public.is_project_admin(project_id)));

drop policy if exists "settlements member read" on public.settlements;
create policy "settlements member read" on public.settlements for select to authenticated using(public.is_project_member(project_id));
drop policy if exists "settlements member insert" on public.settlements;
create policy "settlements member insert" on public.settlements for insert to authenticated with check(public.is_project_member(project_id) and created_by=auth.uid());
drop policy if exists "settlements admin delete" on public.settlements;
create policy "settlements admin delete" on public.settlements for delete to authenticated using(public.is_project_admin(project_id) or created_by=auth.uid());

-- Storage privado para comprovantes, com caminho {project_id}/{arquivo}.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('alicerce-receipts','alicerce-receipts',false,10485760,array['image/jpeg','image/png','image/webp','application/pdf'])
on conflict(id) do nothing;
drop policy if exists "receipt member read" on storage.objects;
create policy "receipt member read" on storage.objects for select to authenticated using(bucket_id='alicerce-receipts' and public.is_project_member((storage.foldername(name))[1]::uuid));
drop policy if exists "receipt member upload" on storage.objects;
create policy "receipt member upload" on storage.objects for insert to authenticated with check(bucket_id='alicerce-receipts' and public.is_project_member((storage.foldername(name))[1]::uuid));
drop policy if exists "receipt member delete" on storage.objects;
create policy "receipt member delete" on storage.objects for delete to authenticated using(bucket_id='alicerce-receipts' and public.is_project_member((storage.foldername(name))[1]::uuid));

-- Realtime para atualização dos painéis compartilhados.
do $$ begin
  alter publication supabase_realtime add table public.expenses;
exception when duplicate_object then null; when others then null;
end $$;

-- Criação segura e completa de uma obra, incluindo o administrador e categorias iniciais.
create or replace function public.create_project_with_defaults(project_name_input text)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  new_project_id uuid;
  creator_name text;
begin
  if auth.uid() is null then
    raise exception 'Faça login para criar uma obra.';
  end if;

  if nullif(trim(project_name_input), '') is null then
    raise exception 'Informe o nome da obra.';
  end if;

  select coalesce(nullif(trim(full_name), ''), '')
    into creator_name
  from public.profiles
  where id = auth.uid();

  insert into public.projects (name, created_by)
  values (trim(project_name_input), auth.uid())
  returning id into new_project_id;

  insert into public.project_members (project_id, user_id, role, display_name)
  values (new_project_id, auth.uid(), 'admin',
          coalesce(nullif(creator_name, ''), 'Administrador'));

  insert into public.categories (project_id, name, color, icon, is_default)
  values
    (new_project_id, 'Materiais de construção', '#4774ee', 'bricks', true),
    (new_project_id, 'Mão de obra', '#f28b36', 'users', true),
    (new_project_id, 'Elétrica', '#e8b83f', 'zap', true),
    (new_project_id, 'Hidráulica', '#36a6bd', 'droplets', true),
    (new_project_id, 'Acabamento', '#9a70d6', 'paint', true),
    (new_project_id, 'Ferramentas e equipamentos', '#e66c8d', 'wrench', true),
    (new_project_id, 'Transporte e frete', '#46a77a', 'truck', true),
    (new_project_id, 'Aluguel de máquinas', '#7587a9', 'tractor', true),
    (new_project_id, 'Alimentação', '#d58a4c', 'utensils', true),
    (new_project_id, 'Outros', '#8792a5', 'shapes', true);

  return new_project_id;
end;
$$;

grant execute on function public.create_project_with_defaults(text) to authenticated;


-- Participantes da obra: independentes das contas de acesso ao Alicerce.
create table if not exists public.project_people (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.projects(id) on delete cascade,
  name text not null check (length(trim(name)) > 0),
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  unique (project_id, name)
);
alter table public.project_people enable row level security;
drop policy if exists "project people member read" on public.project_people;
create policy "project people member read" on public.project_people for select to authenticated using (public.is_project_member(project_id));
drop policy if exists "project people admin insert" on public.project_people;
create policy "project people admin insert" on public.project_people for insert to authenticated with check (public.is_project_admin(project_id) and created_by=auth.uid());
drop policy if exists "project people admin update" on public.project_people;
create policy "project people admin update" on public.project_people for update to authenticated using (public.is_project_admin(project_id)) with check (public.is_project_admin(project_id));
drop policy if exists "project people admin delete" on public.project_people;
create policy "project people admin delete" on public.project_people for delete to authenticated using (public.is_project_admin(project_id));

-- Preserva nomes já usados em despesas antigas e cadastra os administradores como participantes iniciais.
insert into public.project_people (project_id, name, created_by)
select distinct on (e.project_id, trim(e.payer_name)) e.project_id, trim(e.payer_name), e.created_by
from public.expenses e
where nullif(trim(e.payer_name), '') is not null
order by e.project_id, trim(e.payer_name), e.created_at
on conflict (project_id, name) do nothing;
insert into public.project_people (project_id, name, created_by)
select pm.project_id, coalesce(nullif(trim(pm.display_name), ''), 'Administrador'), pm.user_id
from public.project_members pm
where pm.role = 'admin'
on conflict (project_id, name) do nothing;
