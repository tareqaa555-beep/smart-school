-- Smart School — مخطط قاعدة البيانات (Supabase)
-- شغّل هذا الملف كاملًا في: Supabase ← SQL Editor ← New query ← Run
-- ملاحظة: هذا مشروع منفصل عن مشروع عون — لا تستخدم مفاتيح مشروع آخر.

-- ============ الجداول ============

create table if not exists public.schools (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text unique,
  logo_url text,
  primary_color text default '#1F5FA8',
  accent_color text default '#7A8B3D',
  phone text,
  email text,
  address text,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.plans (
  id uuid primary key default gen_random_uuid(),
  code text unique not null,          -- basic / advanced
  name text not null,
  price_monthly numeric not null default 0,
  students_limit int,
  features jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

insert into public.plans (code, name, price_monthly) values
  ('basic', 'الأساسية', 15000),
  ('advanced', 'المتقدمة', 30000)
on conflict (code) do nothing;

create table if not exists public.subscriptions (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  plan_id uuid not null references public.plans(id),
  status text not null default 'active' check (status in ('active','expired','suspended','cancelled')),
  starts_at timestamptz not null default now(),
  expires_at timestamptz,
  paid_until timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  school_id uuid references public.schools(id) on delete set null,
  full_name text not null,
  email text,
  phone text,
  role text not null check (role in ('super_admin','admin','manager','teacher','parent','student')),
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.classes (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  name text not null,
  grade_level text,
  section text,
  capacity int,
  created_at timestamptz not null default now()
);

create table if not exists public.subjects (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  name text not null,
  created_at timestamptz not null default now()
);

create table if not exists public.students (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  class_id uuid references public.classes(id) on delete set null,
  full_name text not null,
  gender text,
  birth_date date,
  guardian_id uuid references public.profiles(id) on delete set null,
  guardian_phone text,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.attendance (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  student_id uuid not null references public.students(id) on delete cascade,
  class_id uuid references public.classes(id) on delete set null,
  date date not null,
  status text not null check (status in ('present','absent','late','excused')),
  note text,
  created_at timestamptz not null default now(),
  unique (student_id, date)
);

create table if not exists public.grades (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  student_id uuid not null references public.students(id) on delete cascade,
  subject_id uuid references public.subjects(id) on delete set null,
  term text not null default 'الفصل الأول',
  score numeric,
  max_score numeric default 100,
  exam_type text default 'اختبار',
  approved boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.fees (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  student_id uuid references public.students(id) on delete cascade,
  title text not null,
  amount numeric not null default 0,
  due_date date,
  status text not null default 'unpaid' check (status in ('paid','unpaid','partial')),
  created_at timestamptz not null default now()
);

create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  fee_id uuid references public.fees(id) on delete set null,
  student_id uuid references public.students(id) on delete set null,
  amount numeric not null default 0,
  method text default 'نقدًا',
  paid_at timestamptz not null default now(),
  received_by uuid references public.profiles(id) on delete set null,
  note text
);

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  school_id uuid references public.schools(id) on delete cascade,
  user_id uuid references public.profiles(id) on delete cascade,
  title text not null,
  body text,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.activity_log (
  id uuid primary key default gen_random_uuid(),
  school_id uuid references public.schools(id) on delete cascade,
  user_id uuid references public.profiles(id) on delete set null,
  action text not null,
  details jsonb default '{}'::jsonb,
  created_at timestamptz not null default now()
);

-- لقطة كاملة لحالة التطبيق للمزامنة بين الأجهزة في الوضع التجريبي السحابي
create table if not exists public.app_state (
  school_id uuid primary key references public.schools(id) on delete cascade,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

-- ============ RLS ============
alter table public.schools enable row level security;
alter table public.plans enable row level security;
alter table public.subscriptions enable row level security;
alter table public.profiles enable row level security;
alter table public.classes enable row level security;
alter table public.subjects enable row level security;
alter table public.students enable row level security;
alter table public.attendance enable row level security;
alter table public.grades enable row level security;
alter table public.fees enable row level security;
alter table public.payments enable row level security;
alter table public.notifications enable row level security;
alter table public.activity_log enable row level security;
alter table public.app_state enable row level security;

-- المستخدم يرى ملفه الشخصي فقط، وبيانات مدرسته
create policy "own profile" on public.profiles
  for all using (auth.uid() = id) with check (auth.uid() = id);

create policy "school members read" on public.schools
  for select using (
    exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = schools.id)
    or exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'super_admin')
  );

-- بقية جداول المدرسة: أعضاء المدرسة يقرؤون ويكتبون بيانات مدرستهم فقط
do $$
declare t text;
begin
  foreach t in array array[
    'subscriptions','classes','subjects','students','attendance',
    'grades','fees','payments','notifications','activity_log','app_state'
  ] loop
    execute format(
      'create policy "school data" on public.%I for all
         using (exists (select 1 from public.profiles p
                         where p.id = auth.uid() and p.school_id = %I.school_id))
         with check (exists (select 1 from public.profiles p
                             where p.id = auth.uid() and p.school_id = %I.school_id))', t, t, t);
  end loop;
end $$;

create policy "plans readable" on public.plans for select using (true);

-- ============ دوال الاشتراك ============

create or replace function public.activate_plan(p_school uuid, p_plan uuid, p_days int default 30)
returns void language plpgsql security definer as $$
begin
  update public.subscriptions
     set status = 'expired'
   where school_id = p_school and status = 'active';
  insert into public.subscriptions (school_id, plan_id, status, starts_at, expires_at, paid_until)
  values (p_school, p_plan, 'active', now(), now() + (p_days || ' days')::interval, now() + (p_days || ' days')::interval);
end $$;

create or replace function public.expire_plans()
returns void language plpgsql security definer as $$
begin
  update public.subscriptions
     set status = 'expired'
   where status = 'active' and expires_at is not null and expires_at < now();
end $$;

create or replace function public.suspend_school(p_school uuid)
returns void language plpgsql security definer as $$
begin
  update public.subscriptions set status = 'suspended' where school_id = p_school and status = 'active';
  update public.schools set is_active = false where id = p_school;
end $$;
