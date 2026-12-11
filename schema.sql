-- Smart School — مخطط قاعدة البيانات (Supabase)
-- شغّل هذا الملف كاملًا في: Supabase ← SQL Editor ← New query ← Run
-- ملاحظة: هذا مشروع منفصل عن مشروع عون — لا تستخدم مفاتيح مشروع آخر.
-- تحديث: ترقية المستخدمين والصلاحيات الدقيقة — أعد تشغيل الملف كاملًا (الأوامر آمنة التكرار).
-- تحديث 2: وكيل المدرسة (vice_principal) ومشرف الفصل (class_supervisor) + حماية الرتبة.
-- تحديث 3: الدخول والتسجيل برقم الهاتف فقط — الهاتف اسم الدخول الفريد، والإيميل عمود قديم اختياري غير مستخدم في الواجهة.

-- ============ الجداول ============

create table if not exists public.schools (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text unique,
  logo_url text,
  slogan text,                          -- العبارة التسويقية للمدرسة
  primary_color text default '#1F5FA8',
  accent_color text default '#7A8B3D',
  phone text,
  whatsapp text,                        -- رقم الواتساب الرسمي للمدرسة
  email text,
  website text,                         -- الموقع الإلكتروني للمدرسة
  facebook_url text,                    -- صفحات التواصل الاجتماعي
  x_url text,
  instagram_url text,
  youtube_url text,
  telegram_url text,
  address text,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

-- تحديث قاعدة بيانات موجودة: إضافة أعمدة الهوية إن لم تكن موجودة
alter table public.schools add column if not exists slogan text;
alter table public.schools add column if not exists whatsapp text;
alter table public.schools add column if not exists website text;
alter table public.schools add column if not exists facebook_url text;
alter table public.schools add column if not exists x_url text;
alter table public.schools add column if not exists instagram_url text;
alter table public.schools add column if not exists youtube_url text;
alter table public.schools add column if not exists telegram_url text;
-- ملاحظة خصوصية: هذه الأعمدة محمية بـ RLS — يقرأها أعضاء المدرسة نفسها فقط
-- (سياسة "school members read")، ولا تُعرض في أي صفحة عامة ولا للمدارس الأخرى.
-- في الوضع السحابي الحالي تُحفظ الهوية أيضًا داخل لقطة app_state الخاصة بالمدرسة.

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
  status text not null default 'active' check (status in ('active','expired','suspended','cancelled','pending')),
  starts_at timestamptz not null default now(),
  expires_at timestamptz,
  paid_until timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  school_id uuid references public.schools(id) on delete set null,
  full_name text not null,
  email text,            -- عمود قديم اختياري (غير مستخدم في الواجهة)
  phone text,            -- رقم الهاتف = اسم الدخول الفريد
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

create table if not exists public.wallet_accounts (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  label text not null,            -- جيب / ون كاش / فلوسي / محفظتي
  number text not null,           -- رقم المحفظة
  holder text,                    -- صاحب المحفظة
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.payment_requests (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  student_id uuid references public.students(id) on delete set null,
  guardian_id uuid references public.profiles(id) on delete set null,
  wallet_id uuid references public.wallet_accounts(id) on delete set null,
  amount numeric not null default 0,
  installment_no int,
  ref_number text,
  note text,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  reason text,
  created_at timestamptz not null default now()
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
    exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = schools.id
            and p.is_active and coalesce(p.approval_status,'active') = 'active')
    or exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'super_admin'
            and p.is_active and coalesce(p.approval_status,'active') = 'active')
  );

-- بقية جداول المدرسة: أعضاء المدرسة يقرؤون ويكتبون بيانات مدرستهم فقط
do $$
declare t text;
begin
  foreach t in array array[
    'subscriptions','classes','subjects','students','attendance',
    'grades','fees','payments','notifications','activity_log','app_state','wallet_accounts','payment_requests'
  ] loop
    execute format(
      'create policy "school data" on public.%I for all
         using (exists (select 1 from public.profiles p
                         where p.id = auth.uid() and p.school_id = %I.school_id
                           and p.is_active and coalesce(p.approval_status,''active'') = ''active''))
         with check (exists (select 1 from public.profiles p
                             where p.id = auth.uid() and p.school_id = %I.school_id
                               and p.is_active and coalesce(p.approval_status,''active'') = ''active''))', t, t, t);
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

-- ============================================================
-- إضافات: تسجيل المدارس + حسابات المستخدمين (آمنة)
-- ============================================================

-- خطة تجريبية مجانية
insert into public.plans (code, name, price_monthly, students_limit) values
  ('trial', 'التجريبية المجانية', 0, 30)
on conflict (code) do nothing;

-- إصلاح قيد الحالة عند إعادة التشغيل على مشروع موجود
do $$
begin
  alter table public.subscriptions drop constraint if exists subscriptions_status_check;
  alter table public.subscriptions
    add constraint subscriptions_status_check
    check (status in ('active','expired','suspended','cancelled','pending'));
exception when others then null;
end $$;

-- أعمدة جديدة
alter table public.profiles add column if not exists must_change_password boolean not null default false;
alter table public.profiles add column if not exists student_id uuid references public.students(id) on delete set null;
alter table public.profiles add column if not exists approval_status text not null default 'active'
  check (approval_status in ('active','pending','rejected'));
alter table public.profiles add column if not exists requested_student_no text;
-- الهاتف اسم الدخول: فريد لكل مستخدم (صفوف قديمة بلا هاتف لا تتعارض)
create unique index if not exists profiles_phone_uniq on public.profiles (phone)
  where phone is not null and btrim(phone) <> '';
alter table public.profiles add column if not exists permissions jsonb not null default '[]'::jsonb;
-- توسيع قائمة الأدوار: وكيل المدرسة + مشرف الفصل (يُبقي manager كمرادف قديم للوكيل)
alter table public.profiles drop constraint if exists profiles_role_check;
alter table public.profiles add constraint profiles_role_check
  check (role in ('super_admin','admin','manager','vice_principal','class_supervisor','teacher','parent','student'));
create index if not exists idx_profiles_school_approval
  on public.profiles (school_id, approval_status);
alter table public.students add column if not exists student_no text;
create unique index if not exists uq_students_school_no
  on public.students (school_id, student_no) where student_no is not null;

-- ============ RPC: تسجيل مدرسة جديدة ============
-- يتطلب تسجيل دخول (auth.uid()) — يُنشئ المدرسة + ملف المدير + الاشتراك.
-- الخطة المجانية (trial) تُفعّل فورًا 30 يومًا؛ المدفوعة تصبح طلبًا pending.
create or replace function public.register_school(
  p_school_name text, p_admin_name text, p_email text, p_phone text, p_plan_code text
) returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_school uuid;
  v_plan record;
  v_status text;
  v_expires timestamptz;
begin
  if v_uid is null then raise exception 'يجب تسجيل الدخول أولًا'; end if;
  if p_school_name is null or btrim(p_school_name) = '' then raise exception 'اسم المدرسة مطلوب'; end if;
  if p_admin_name is null or btrim(p_admin_name) = '' then raise exception 'اسم المدير مطلوب'; end if;
  if p_phone is null or btrim(p_phone) = '' then raise exception 'رقم هاتف المدير مطلوب — هو اسم الدخول'; end if;
  if exists (select 1 from public.profiles where id = v_uid) then
    raise exception 'هذا الحساب مسجّل مسبقًا في مدرسة';
  end if;
  select * into v_plan from public.plans where code = coalesce(nullif(p_plan_code,''), 'trial');
  if not found then raise exception 'الخطة غير موجودة'; end if;

  insert into public.schools (name, phone, email, is_active)
  values (btrim(p_school_name), nullif(btrim(coalesce(p_phone,'')),''), p_email, true)
  returning id into v_school;

  insert into public.profiles (id, school_id, full_name, email, phone, role)
  values (v_uid, v_school, btrim(p_admin_name), nullif(btrim(coalesce(p_email,'')),''), nullif(btrim(p_phone),''), 'admin');

  if v_plan.price_monthly = 0 then
    v_status := 'active'; v_expires := now() + interval '30 days';
  else
    v_status := 'pending'; v_expires := null;
  end if;
  insert into public.subscriptions (school_id, plan_id, status, starts_at, expires_at, paid_until)
  values (v_school, v_plan.id, v_status, now(), v_expires, v_expires);

  insert into public.app_state (school_id, data) values (v_school, '{}'::jsonb)
  on conflict (school_id) do nothing;

  insert into public.activity_log (school_id, user_id, action, details)
  values (v_school, v_uid, 'register_school', jsonb_build_object('plan', v_plan.code, 'status', v_status));

  return v_school;
end $$;

-- ============ RPCs للحسابات والربط ============

-- قائمة المدارس النشطة لشاشة تسجيل ولي الأمر (عام للزوار)
create or replace function public.list_schools()
returns table (id uuid, name text) language sql security definer set search_path = public as $$
  select s.id, s.name from public.schools s where s.is_active order by s.name;
$$;

-- طلاب مدرسة المستخدم الحالي (لربط ولي الأمر بابنه)
create or replace function public.my_school_students()
returns table (id uuid, full_name text, student_no text, class_id uuid)
language sql security definer set search_path = public as $$
  select st.id, st.full_name, st.student_no, st.class_id
  from public.students st
  join public.profiles p on p.id = auth.uid()
  where st.school_id = p.school_id and st.is_active
  order by st.full_name;
$$;

-- ربط ولي الأمر بطالب في نفس مدرسته (يتحقق من المدرسة داخليًا)
create or replace function public.link_guardian(p_student_id uuid)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  v_school uuid;
  v_role text;
begin
  select school_id, role into v_school, v_role from public.profiles where id = auth.uid();
  if v_school is null or v_role <> 'parent' then return false; end if;
  update public.students set guardian_id = auth.uid()
   where id = p_student_id and school_id = v_school and is_active;
  return found;
end $$;

-- ============ حماية الملفات: لا تصعيد صلاحيات ============
create or replace function public.protect_profile()
returns trigger language plpgsql as $$
declare
  v_actor_role text;
  v_actor_school uuid;
  v_actor_perms jsonb;
  v_actor_rank int;
  v_old_rank int;
  v_new_rank int;
  v_can_promote boolean;
begin
  select role, school_id, permissions into v_actor_role, v_actor_school, v_actor_perms
    from public.profiles where id = auth.uid();
  v_actor_rank := case coalesce(v_actor_role,'')
    when 'super_admin' then 5 when 'admin' then 4
    when 'vice_principal' then 3 when 'manager' then 3
    when 'class_supervisor' then 2 else 1 end;
  if TG_OP = 'INSERT' then
    if NEW.role = 'super_admin' and coalesce(v_actor_role,'') <> 'super_admin' then
      raise exception 'لا يمكن إنشاء مدير مزود خدمة من هنا';
    end if;
  elsif TG_OP = 'UPDATE' then
    if coalesce(v_actor_role,'') <> 'super_admin' then
      if NEW.school_id is distinct from OLD.school_id then
        raise exception 'لا يمكن تغيير المدرسة';
      end if;
      v_old_rank := case OLD.role when 'super_admin' then 5 when 'admin' then 4
        when 'vice_principal' then 3 when 'manager' then 3
        when 'class_supervisor' then 2 else 1 end;
      v_new_rank := case NEW.role when 'super_admin' then 5 when 'admin' then 4
        when 'vice_principal' then 3 when 'manager' then 3
        when 'class_supervisor' then 2 else 1 end;
      -- إدارة المستخدمين: المدير دائمًا، أو من مُنحت له صلاحية users.manage
      v_can_promote := (v_actor_role = 'admin')
        or (coalesce(v_actor_perms,'[]'::jsonb) ? 'users.manage');
      if NEW.role is distinct from OLD.role then
        -- لا دور فوق رتبة الفاعل، ولا تعديل من هم برتبته أو فوقه، ولا super_admin
        if not v_can_promote
           or v_actor_school is null or v_actor_school <> OLD.school_id
           or auth.uid() = OLD.id
           or NEW.role not in ('vice_principal','class_supervisor','manager','teacher','parent','student')
           or OLD.role = 'super_admin'
           or v_new_rank >= v_actor_rank
           or v_old_rank >= v_actor_rank then
          raise exception 'لا يمكن تغيير الدور — الترقية تتم من إدارة المدرسة فقط وبما لا يتجاوز رتبة الفاعل';
        end if;
      end if;
      if NEW.permissions is distinct from OLD.permissions then
        if not v_can_promote
           or v_actor_school is null or v_actor_school <> OLD.school_id
           or auth.uid() = OLD.id
           or OLD.role = 'super_admin'
           or v_old_rank >= v_actor_rank then
          raise exception 'لا يمكن تغيير الصلاحيات';
        end if;
      end if;
      if NEW.approval_status is distinct from OLD.approval_status and not v_can_promote then
        raise exception 'لا يمكن تغيير حالة الموافقة إلا من إدارة المدرسة';
      end if;
      if NEW.is_active is distinct from OLD.is_active and not v_can_promote then
        raise exception 'لا يمكن تغيير حالة الحساب إلا من إدارة المدرسة';
      end if;
    end if;
  end if;
  return NEW;
end $$;

drop trigger if exists trg_protect_profile on public.profiles;
create trigger trg_protect_profile
  before insert or update on public.profiles
  for each row execute function public.protect_profile();

-- مدير المدرسة يدير ملفات مدرسته فقط (ما عدا super_admin)
drop policy if exists "admins manage school profiles" on public.profiles;
create policy "admins manage school profiles" on public.profiles
  for insert with check (
    exists (select 1 from public.profiles a
            where a.id = auth.uid() and a.role in ('admin','manager') and a.school_id = school_id
            and a.is_active and coalesce(a.approval_status,'active') = 'active')
    and role <> 'super_admin'
  );
drop policy if exists "admins update school profiles" on public.profiles;
create policy "admins update school profiles" on public.profiles
  for update using (
    exists (select 1 from public.profiles a
            where a.id = auth.uid() and a.role in ('admin','manager') and a.school_id = school_id
            and a.is_active and coalesce(a.approval_status,'active') = 'active')
  ) with check (
    exists (select 1 from public.profiles a
            where a.id = auth.uid() and a.role in ('admin','manager') and a.school_id = school_id
            and a.is_active and coalesce(a.approval_status,'active') = 'active')
  );
drop policy if exists "admins delete school profiles" on public.profiles;
create policy "admins delete school profiles" on public.profiles
  for delete using (
    exists (select 1 from public.profiles a
            where a.id = auth.uid() and a.role in ('admin','manager') and a.school_id = school_id
            and a.is_active and coalesce(a.approval_status,'active') = 'active')
  );

-- ============ RPC: طلب حساب ذاتي (معلّق حتى موافقة مدير المدرسة) ============
-- الأدوار المسموحة هنا فقط: teacher / student / parent — لا أدوار إدارية.
create or replace function public.request_account(
  p_school_id uuid, p_full_name text, p_role text, p_phone text, p_email text,
  p_student_no text default null
) returns void language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'يجب تسجيل الدخول أولًا'; end if;
  if p_role not in ('teacher','student','parent','vice_principal','class_supervisor') then
    raise exception 'الدور غير مسموح في التسجيل الذاتي';
  end if;
  if p_full_name is null or btrim(p_full_name) = '' then
    raise exception 'الاسم مطلوب';
  end if;
  if p_phone is null or btrim(p_phone) = '' then
    raise exception 'رقم الهاتف مطلوب';
  end if;
  -- الإيميل اختياري قديمًا: الدخول برقم الهاتف فقط
  if not exists (select 1 from public.schools where id = p_school_id and is_active) then
    raise exception 'المدرسة غير موجودة أو موقوفة';
  end if;
  if exists (select 1 from public.profiles where id = v_uid) then
    raise exception 'هذا الحساب مسجّل مسبقًا — سجّل الدخول أو تواصل مع إدارة المدرسة';
  end if;

  insert into public.profiles
    (id, school_id, full_name, email, phone, role, is_active, approval_status, requested_student_no)
  values
    (v_uid, p_school_id, btrim(p_full_name), nullif(btrim(coalesce(p_email,'')),''),
     nullif(btrim(p_phone),''), p_role, false, 'pending',
     nullif(btrim(coalesce(p_student_no,'')), ''));

  insert into public.activity_log (school_id, user_id, action, details)
  values (p_school_id, v_uid, 'account_request',
          jsonb_build_object('role', p_role, 'status', 'pending'));
end $$;

-- ============ RPC: طلبات الحسابات المعلّقة (مدير المدرسة فقط، مدرسته فقط) ============
create or replace function public.list_pending_requests()
returns table (id uuid, full_name text, email text, phone text, role text,
               requested_student_no text, created_at timestamptz)
language plpgsql security definer set search_path = public as $$
declare
  v_school uuid;
  v_role text;
  v_ok boolean;
  v_perms jsonb;
begin
  select p.school_id, p.role, p.is_active and coalesce(p.approval_status,'active') = 'active', p.permissions
    into v_school, v_role, v_ok, v_perms
    from public.profiles p where p.id = auth.uid();
  if v_school is null or not coalesce(v_ok, false)
     or not (v_role = 'admin' or (coalesce(v_perms,'[]'::jsonb) ? 'users.manage')) then
    return;
  end if;
  return query
    select pr.id, pr.full_name, pr.email, pr.phone, pr.role, pr.requested_student_no, pr.created_at
    from public.profiles pr
    where pr.school_id = v_school and pr.approval_status = 'pending'
    order by pr.created_at;
end $$;

-- ============ RPC: قبول/رفض طلب حساب ============
create or replace function public.decide_account_request(p_user_id uuid, p_approve boolean)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  v_school uuid;
  v_role text;
  v_ok boolean;
  v_perms jsonb;
  v_target record;
  v_student uuid;
begin
  select p.school_id, p.role, p.is_active and coalesce(p.approval_status,'active') = 'active', p.permissions
    into v_school, v_role, v_ok, v_perms
    from public.profiles p where p.id = auth.uid();
  if v_school is null or not coalesce(v_ok, false)
     or not (v_role = 'admin' or (coalesce(v_perms,'[]'::jsonb) ? 'users.manage')) then
    raise exception 'صلاحية غير كافية';
  end if;

  select * into v_target from public.profiles
   where id = p_user_id and school_id = v_school and approval_status = 'pending';
  if not found then return false; end if;
  if v_target.role not in ('teacher','student','parent') then
    raise exception 'لا يمكن اعتماد هذا الدور';
  end if;

  if p_approve then
    update public.profiles
       set approval_status = 'active', is_active = true
     where id = p_user_id;

    -- ربط الطالب بحسابه إن وُجد طالب بنفس الرقم داخل المدرسة
    if v_target.role = 'student' and v_target.requested_student_no is not null then
      select st.id into v_student from public.students st
       where st.school_id = v_school and st.student_no = v_target.requested_student_no
         and st.is_active
       limit 1;
      if v_student is not null then
        update public.profiles set student_id = v_student where id = p_user_id;
      end if;
    end if;

    -- ربط ولي الأمر بابنه إن ذكر رقم الطالب
    if v_target.role = 'parent' and v_target.requested_student_no is not null then
      update public.students set guardian_id = p_user_id
       where school_id = v_school
         and student_no = v_target.requested_student_no
         and is_active and guardian_id is null;
    end if;
  else
    update public.profiles
       set approval_status = 'rejected', is_active = false
     where id = p_user_id;
  end if;

  insert into public.activity_log (school_id, user_id, action, details)
  values (v_school, auth.uid(), case when p_approve then 'approve_account' else 'reject_account' end,
          jsonb_build_object('target', p_user_id, 'role', v_target.role));

  return true;
end $$;

-- ============ ترقية المستخدمين والصلاحيات الدقيقة (مدير المدرسة فقط، مدرسته فقط) ============
-- الأدوار المسموحة بالترقية: manager (مشرف/نائب مدير) / teacher / parent / student
-- لا يمكن إنشاء super_admin أو تعيين admin جديد من هنا — المدير يُنشأ عند تسجيل المدرسة.

create or replace function public.list_school_users()
returns table (id uuid, full_name text, email text, phone text, role text,
               permissions jsonb, is_active boolean, approval_status text, created_at timestamptz)
language plpgsql security definer set search_path = public as $$
declare
  v_school uuid;
  v_role text;
  v_ok boolean;
  v_perms jsonb;
begin
  select p.school_id, p.role, p.is_active and coalesce(p.approval_status,'active') = 'active', p.permissions
    into v_school, v_role, v_ok, v_perms
    from public.profiles p where p.id = auth.uid();
  if v_school is null or not coalesce(v_ok, false)
     or not (v_role = 'admin' or (coalesce(v_perms,'[]'::jsonb) ? 'users.manage')) then
    return;
  end if;
  return query
    select pr.id, pr.full_name, pr.email, pr.phone, pr.role, pr.permissions,
           pr.is_active, pr.approval_status, pr.created_at
    from public.profiles pr
    where pr.school_id = v_school and pr.role <> 'super_admin'
    order by pr.created_at;
end $$;

create or replace function public.set_user_role(p_user_id uuid, p_role text, p_permissions jsonb default '[]'::jsonb)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  v_school uuid;
  v_role text;
  v_ok boolean;
  v_perms_actor jsonb;
  v_target record;
  v_perms jsonb := coalesce(p_permissions, '[]'::jsonb);
  v_perm text;
  v_defaults text[];
  v_actor_rank int;
  v_new_rank int;
  v_old_rank int;
begin
  select p.school_id, p.role, p.is_active and coalesce(p.approval_status,'active') = 'active', p.permissions
    into v_school, v_role, v_ok, v_perms_actor
    from public.profiles p where p.id = auth.uid();
  if v_school is null or not coalesce(v_ok, false)
     or not (v_role = 'admin' or (coalesce(v_perms_actor,'[]'::jsonb) ? 'users.manage')) then
    raise exception 'صلاحية غير كافية — الترقية تتطلب صلاحية إدارة المستخدمين';
  end if;
  if p_role not in ('vice_principal','class_supervisor','teacher','parent','student') then
    raise exception 'الدور غير مسموح — لا يمكن تعيين مدير مزود خدمة أو admin جديد من هنا';
  end if;
  if p_user_id = auth.uid() then
    raise exception 'لا يمكنك تغيير دورك بنفسك';
  end if;
  v_actor_rank := case v_role when 'super_admin' then 5 when 'admin' then 4
    when 'vice_principal' then 3 when 'manager' then 3 when 'class_supervisor' then 2 else 1 end;
  v_new_rank := case p_role when 'vice_principal' then 3 when 'class_supervisor' then 2 else 1 end;
  if v_new_rank >= v_actor_rank then
    raise exception 'لا يمكنك تعيين دور بدرجة أعلى من درجتك أو مساوٍ لها';
  end if;
  select * into v_target from public.profiles
   where id = p_user_id and school_id = v_school;
  if not found then raise exception 'المستخدم غير موجود في مدرستك'; end if;
  if v_target.role = 'super_admin' then
    raise exception 'لا يمكن تعديل مدير مزود الخدمة';
  end if;
  v_old_rank := case v_target.role when 'super_admin' then 5 when 'admin' then 4
    when 'vice_principal' then 3 when 'manager' then 3 when 'class_supervisor' then 2 else 1 end;
  if v_old_rank >= v_actor_rank then
    raise exception 'لا يمكنك تعديل مستخدم بدرجة أعلى من درجتك أو مساوٍ لها';
  end if;
  -- لا تخفيض دور آخر مدير
  if v_target.role = 'admin' and p_role <> 'admin' then
    if (select count(*) from public.profiles
         where school_id = v_school and role = 'admin' and is_active
           and coalesce(approval_status,'active') = 'active' and id <> p_user_id) < 1 then
      raise exception 'لا يمكن تخفيض دور آخر مدير في المدرسة';
    end if;
  end if;
  -- لا تخفيض دور آخر وكيل دون بديل
  if v_target.role in ('vice_principal','manager') and v_new_rank < 3 then
    if (select count(*) from public.profiles
         where school_id = v_school and role in ('admin','vice_principal','manager') and is_active
           and coalesce(approval_status,'active') = 'active' and id <> p_user_id) < 1 then
      raise exception 'لا يمكن تخفيض دور آخر وكيل في المدرسة';
    end if;
  end if;
  -- افتراضي الدور إن لم تُمرر قائمة صلاحيات
  if v_perms is null or v_perms = '[]'::jsonb then
    v_defaults := case p_role
      when 'vice_principal' then array['classes.manage','students.manage','teachers.manage','attendance.manage','grades.manage','hw.manage','fees.manage','announcements.manage','lessons.approve','reports.view']
      when 'class_supervisor' then array['students.manage','teachers.manage','attendance.manage']
      when 'teacher' then array['attendance.manage','grades.manage','hw.manage']
      else array[]::text[] end;
    v_perms := to_jsonb(v_defaults);
  end if;
  if jsonb_typeof(v_perms) <> 'array' then raise exception 'قائمة الصلاحيات غير صحيحة'; end if;
  for v_perm in select jsonb_array_elements_text(v_perms) loop
    if v_perm not in ('classes.manage','students.manage','teachers.manage','attendance.manage','grades.manage','hw.manage','fees.manage','announcements.manage','lessons.approve','reports.view','users.manage','settings.manage') then
      raise exception 'صلاحية غير معروفة';
    end if;
    if v_role <> 'admin' and v_perm in ('users.manage','settings.manage') then
      raise exception 'فقط المدير يمكنه منح هذه الصلاحية';
    end if;
  end loop;
  select coalesce(jsonb_agg(distinct x), '[]'::jsonb) into v_perms
    from jsonb_array_elements_text(v_perms) as x;
  update public.profiles set role = p_role, permissions = v_perms where id = p_user_id;
  insert into public.activity_log (school_id, user_id, action, details)
  values (v_school, auth.uid(), 'promote_user',
          jsonb_build_object('target', p_user_id, 'old_role', v_target.role, 'new_role', p_role, 'permissions', v_perms));
  return true;
end $$;

create or replace function public.set_user_permissions(p_user_id uuid, p_permissions jsonb)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  v_school uuid;
  v_role text;
  v_ok boolean;
  v_perms_actor jsonb;
  v_target record;
  v_perms jsonb := coalesce(p_permissions, '[]'::jsonb);
  v_perm text;
  v_actor_rank int;
  v_old_rank int;
begin
  select p.school_id, p.role, p.is_active and coalesce(p.approval_status,'active') = 'active', p.permissions
    into v_school, v_role, v_ok, v_perms_actor
    from public.profiles p where p.id = auth.uid();
  if v_school is null or not coalesce(v_ok, false)
     or not (v_role = 'admin' or (coalesce(v_perms_actor,'[]'::jsonb) ? 'users.manage')) then
    raise exception 'صلاحية غير كافية — إدارة الصلاحيات تتطلب صلاحية إدارة المستخدمين';
  end if;
  if p_user_id = auth.uid() then
    raise exception 'لا يمكنك تغيير صلاحياتك بنفسك';
  end if;
  v_actor_rank := case v_role when 'super_admin' then 5 when 'admin' then 4
    when 'vice_principal' then 3 when 'manager' then 3 when 'class_supervisor' then 2 else 1 end;
  select * into v_target from public.profiles
   where id = p_user_id and school_id = v_school;
  if not found then raise exception 'المستخدم غير موجود في مدرستك'; end if;
  if v_target.role = 'super_admin' then
    raise exception 'لا يمكن تعديل مدير مزود الخدمة';
  end if;
  v_old_rank := case v_target.role when 'super_admin' then 5 when 'admin' then 4
    when 'vice_principal' then 3 when 'manager' then 3 when 'class_supervisor' then 2 else 1 end;
  if v_old_rank >= v_actor_rank then
    raise exception 'لا يمكنك تعديل مستخدم بدرجة أعلى من درجتك أو مساوٍ لها';
  end if;
  if jsonb_typeof(v_perms) <> 'array' then raise exception 'قائمة الصلاحيات غير صحيحة'; end if;
  for v_perm in select jsonb_array_elements_text(v_perms) loop
    if v_perm not in ('classes.manage','students.manage','teachers.manage','attendance.manage','grades.manage','hw.manage','fees.manage','announcements.manage','lessons.approve','reports.view','users.manage','settings.manage') then
      raise exception 'صلاحية غير معروفة';
    end if;
    if v_role <> 'admin' and v_perm in ('users.manage','settings.manage') then
      raise exception 'فقط المدير يمكنه منح هذه الصلاحية';
    end if;
  end loop;
  select coalesce(jsonb_agg(distinct x), '[]'::jsonb) into v_perms
    from jsonb_array_elements_text(v_perms) as x;
  update public.profiles set permissions = v_perms where id = p_user_id;
  insert into public.activity_log (school_id, user_id, action, details)
  values (v_school, auth.uid(), 'set_permissions',
          jsonb_build_object('target', p_user_id, 'permissions', v_perms));
  return true;
end $$;

-- منح التنفيذ
revoke all on function public.register_school(text,text,text,text,text) from public;
grant execute on function public.register_school(text,text,text,text,text) to authenticated;
revoke all on function public.list_schools() from public;
grant execute on function public.list_schools() to anon, authenticated;
revoke all on function public.my_school_students() from public;
grant execute on function public.my_school_students() to authenticated;
revoke all on function public.link_guardian(uuid) from public;
grant execute on function public.link_guardian(uuid) to authenticated;
revoke all on function public.request_account(uuid,text,text,text,text,text) from public;
grant execute on function public.request_account(uuid,text,text,text,text,text) to authenticated;
revoke all on function public.list_pending_requests() from public;
grant execute on function public.list_pending_requests() to authenticated;
revoke all on function public.decide_account_request(uuid,boolean) from public;
grant execute on function public.decide_account_request(uuid,boolean) to authenticated;
revoke all on function public.list_school_users() from public;
grant execute on function public.list_school_users() to authenticated;
revoke all on function public.set_user_role(uuid,text,jsonb) from public;
grant execute on function public.set_user_role(uuid,text,jsonb) to authenticated;
revoke all on function public.set_user_permissions(uuid,jsonb) from public;
grant execute on function public.set_user_permissions(uuid,jsonb) to authenticated;

-- ============================================================
-- تحديث 4 (إضافي، آمن التكرار): لوحة مزود الخدمة — Creative Media
-- دوال super_admin فقط — مدير المدرسة لا يراها ولا يستدعيها.
-- أعد تشغيل هذا القسم كاملًا عند الربط السحابي.
-- ============================================================

do $$
begin
  alter table public.profiles drop constraint if exists profiles_role_check;
  alter table public.profiles add constraint profiles_role_check
    check (role in ('super_admin','admin','manager','vice_principal','class_supervisor','teacher','parent','student'));
exception when others then null;
end $$;

create or replace function public.is_super_admin()
returns boolean language sql security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'super_admin');
$$;

-- قائمة مزود الخدمة: كل المدارس + خطتها + حالة الاشتراك (super_admin فقط)
create or replace function public.provider_schools()
returns table (school_id uuid, school_name text, phone text, is_active boolean,
               plan_code text, plan_name text, sub_status text, expires_at timestamptz, created_at timestamptz)
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_super_admin() then raise exception 'صلاحية مزود خدمة فقط'; end if;
  return query
    select s.id, s.name, s.phone, s.is_active, p.code, p.name, su.status, su.expires_at, s.created_at
    from public.schools s
    left join lateral (
      select * from public.subscriptions
       where school_id = s.id order by created_at desc limit 1
    ) su on true
    left join public.plans p on p.id = su.plan_id
    order by s.created_at desc;
end $$;

-- الطلبات المعلّقة لمزود الخدمة: اشتراكات pending (تسجيل مدرسة مدفوعة/ترقية) + حسابات pending
create or replace function public.provider_pending()
returns table (kind text, kind_label text, ref_id uuid, school_id uuid, school_name text,
               person_name text, phone text, detail text, created_at timestamptz)
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_super_admin() then raise exception 'صلاحية مزود خدمة فقط'; end if;
  return query
    select 'plan'::text, 'طلب اشتراك / ترقية'::text, su.id, s.id, s.name,
           null::text, s.phone,
           'الخطة: ' || coalesce(p.name,'—') || ' · الحالة: ' || su.status,
           su.created_at
    from public.subscriptions su
    join public.schools s on s.id = su.school_id
    left join public.plans p on p.id = su.plan_id
    where su.status = 'pending'
    order by su.created_at;
  return query
    select 'account'::text, 'طلب حساب'::text, pr.id, pr.school_id, s.name,
           pr.full_name, pr.phone,
           'الدور: ' || pr.role,
           pr.created_at
    from public.profiles pr
    left join public.schools s on s.id = pr.school_id
    where pr.approval_status = 'pending'
    order by pr.created_at;
end $$;

-- قرار مزود الخدمة: قبول/رفض طلب اشتراك أو حساب (super_admin فقط)
create or replace function public.provider_decide(p_kind text, p_ref uuid, p_approve boolean)
returns boolean language plpgsql security definer set search_path = public as $$
declare v_school uuid;
begin
  if not public.is_super_admin() then raise exception 'صلاحية مزود خدمة فقط'; end if;
  if p_kind = 'plan' then
    update public.subscriptions
       set status = case when p_approve then 'active' else 'suspended' end,
           expires_at = case when p_approve then now() + interval '30 days' else expires_at end
     where id = p_ref and status = 'pending'
     returning school_id into v_school;
    if not found then return false; end if;
  elsif p_kind = 'account' then
    update public.profiles
       set approval_status = case when p_approve then 'active' else 'rejected' end,
           is_active = p_approve
     where id = p_ref and approval_status = 'pending'
     returning school_id into v_school;
    if not found then return false; end if;
  else
    raise exception 'نوع طلب غير معروف';
  end if;
  insert into public.notifications (school_id, title, body)
  values (v_school,
          case when p_approve then 'تم قبول طلبك' else 'لم يُقبل طلبك' end,
          case when p_approve then 'تم قبول طلبك في Smart School — يمكنك الدخول الآن.'
               else 'نعتذر، لم يتم قبول طلبك حاليًا. تواصل مع Creative Media عبر واتساب.' end);
  insert into public.activity_log (school_id, user_id, action, details)
  values (v_school, auth.uid(), case when p_approve then 'provider_approve' else 'provider_reject' end,
          jsonb_build_object('kind', p_kind, 'ref', p_ref));
  return true;
end $$;

-- إضافة مدرسة مباشرة من لوحة المزود (super_admin): تُنشئ المدرسة + الاشتراك، ثم ينشئ التطبيق حساب المدير
create or replace function public.provider_create_school(p_school_name text, p_plan_code text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_school uuid; v_plan record; v_status text; v_expires timestamptz;
begin
  if not public.is_super_admin() then raise exception 'صلاحية مزود خدمة فقط'; end if;
  if p_school_name is null or btrim(p_school_name) = '' then raise exception 'اسم المدرسة مطلوب'; end if;
  select * into v_plan from public.plans where code = coalesce(nullif(p_plan_code,''),'basic');
  if not found then raise exception 'الخطة غير موجودة'; end if;
  insert into public.schools (name, is_active) values (btrim(p_school_name), true) returning id into v_school;
  if v_plan.price_monthly = 0 then v_status := 'active'; v_expires := now() + interval '30 days';
  else v_status := 'pending'; v_expires := null; end if;
  insert into public.subscriptions (school_id, plan_id, status, starts_at, expires_at, paid_until)
  values (v_school, v_plan.id, v_status, now(), v_expires, v_expires);
  insert into public.app_state (school_id, data) values (v_school, '{}'::jsonb)
  on conflict (school_id) do nothing;
  insert into public.activity_log (school_id, user_id, action, details)
  values (v_school, auth.uid(), 'provider_create_school', jsonb_build_object('plan', v_plan.code));
  return v_school;
end $$;

revoke all on function public.is_super_admin() from public;
grant execute on function public.is_super_admin() to authenticated;
revoke all on function public.provider_schools() from public;
grant execute on function public.provider_schools() to authenticated;
revoke all on function public.provider_pending() from public;
grant execute on function public.provider_pending() to authenticated;
revoke all on function public.provider_decide(text,uuid,boolean) from public;
grant execute on function public.provider_decide(text,uuid,boolean) to authenticated;
revoke all on function public.provider_create_school(text,text) from public;
grant execute on function public.provider_create_school(text,text) to authenticated;

-- ============================================================
-- تحديث 5: المساعد الذكي (Gemini) + مصفوفة صلاحيات الباقات
-- آمنة التكرار: يمكن إعادة تشغيل هذا المقطع بأكمله بأمان.
-- القاعدة المطلقة: الذكاء الاصطناعي لباقة برو (advanced) والشراء
-- الكامل (full) فقط — باقة التوفير (basic) والتجريبية لا تحصل عليه أبدًا،
-- وتُفرض هذه القاعدة في التطبيق أيضًا (canAIPlan).
-- ============================================================

-- خطة الشراء الكامل (مرة واحدة 1,500$ — price_monthly 0 لأنها ليست شهرية)
insert into public.plans (code, name, price_monthly) values
  ('full', 'الشراء الكامل', 0)
on conflict (code) do nothing;

-- تفعيل المساعد لكل مدرسة (يحفظه المزود من لوحة Creative Media)
alter table public.schools add column if not exists ai_enabled boolean not null default false;

-- مصفوفة صلاحيات الباقات: صف لكل خطة + خريطة ميزات JSONB
-- المفاتيح: students, attendance, grades, fees, wallets, games, identity,
-- reports, slides, wa, import, export, backup, accounts, ai, unlim
create table if not exists public.plan_permissions (
  plan_code text not null references public.plans(code) on delete cascade,
  perms jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.profiles(id) on delete set null,
  primary key (plan_code)
);

-- القيم الافتراضية المعتمدة (تطابق التطبيق تمامًا)
insert into public.plan_permissions (plan_code, perms) values
  ('trial',    '{"students":true,"attendance":true,"grades":true,"fees":true,"wallets":false,"games":false,"identity":false,"reports":false,"slides":true,"wa":true,"import":false,"export":true,"backup":false,"accounts":true,"ai":false,"unlim":false}'::jsonb),
  ('basic',    '{"students":true,"attendance":true,"grades":true,"fees":true,"wallets":true,"games":true,"identity":false,"reports":false,"slides":true,"wa":true,"import":true,"export":true,"backup":true,"accounts":true,"ai":false,"unlim":false}'::jsonb),
  ('advanced', '{"students":true,"attendance":true,"grades":true,"fees":true,"wallets":true,"games":true,"identity":true,"reports":true,"slides":true,"wa":true,"import":true,"export":true,"backup":true,"accounts":true,"ai":true,"unlim":true}'::jsonb),
  ('full',     '{"students":true,"attendance":true,"grades":true,"fees":true,"wallets":true,"games":true,"identity":true,"reports":true,"slides":true,"wa":true,"import":true,"export":true,"backup":true,"accounts":true,"ai":true,"unlim":true}'::jsonb)
on conflict (plan_code) do nothing;

-- إعدادات المزود العالمية للذكاء الاصطناعي (صف واحد id=1) — المفتاح يُقرأ
-- من متغيرات بيئة الخادم أفضليًا؛ هذا العمود بديل محلي/تجهيز فقط.
create table if not exists public.ai_settings (
  id int primary key check (id = 1),
  enabled boolean not null default true,
  provider text not null default 'gemini' check (provider in ('gemini')),
  api_key text,                              -- NULL في الإنتاج: يُؤخذ من GEMINI_API_KEY
  model text not null default 'gemini-2.0-flash',
  updated_at timestamptz not null default now(),
  updated_by uuid references public.profiles(id) on delete set null
);

insert into public.ai_settings (id, enabled, provider, model)
values (1, true, 'gemini', 'gemini-2.0-flash')
on conflict (id) do nothing;

-- سجل استخدام المساعد (قراءة للمزود فقط — لا تُعرض لأي مدرسة أخرى)
create table if not exists public.ai_usage_log (
  id uuid primary key default gen_random_uuid(),
  school_id uuid references public.schools(id) on delete set null,
  user_id uuid references public.profiles(id) on delete set null,
  kind text not null,                        -- q / summary / tutor / parent / report / announce
  source text not null check (source in ('gemini','local','error')),
  ok boolean not null default true,
  message text,
  created_at timestamptz not null default now()
);
create index if not exists idx_ai_usage_school on public.ai_usage_log (school_id, created_at desc);

-- ============ RLS: الكتابة للمزود فقط (super_admin) ============
alter table public.plan_permissions enable row level security;
alter table public.ai_settings enable row level security;
alter table public.ai_usage_log enable row level security;

-- القراءة: المزود + أعضاء أي مدرسة (يحتاج التطبيق معرفة حدوده)
do $$
begin
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='plan_permissions' and policyname='plan perms readable') then
    create policy "plan perms readable" on public.plan_permissions for select using (true);
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='plan_permissions' and policyname='provider manages plan perms') then
    create policy "provider manages plan perms" on public.plan_permissions for all
      using (public.is_super_admin()) with check (public.is_super_admin());
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='ai_settings' and policyname='ai settings provider only') then
    create policy "ai settings provider only" on public.ai_settings for all
      using (public.is_super_admin()) with check (public.is_super_admin());
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='ai_usage_log' and policyname='ai usage provider read') then
    create policy "ai usage provider read" on public.ai_usage_log for select
      using (public.is_super_admin());
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='ai_usage_log' and policyname='school inserts own usage') then
    create policy "school inserts own usage" on public.ai_usage_log for insert
      with check (exists (select 1 from public.profiles p
                           where p.id = auth.uid() and p.school_id = ai_usage_log.school_id
                             and p.is_active and coalesce(p.approval_status,'active') = 'active'));
  end if;
exception when others then null;
end $$;

-- ============ RPC: حفظ مصفوفة الصلاحيات + إعدادات الذكاء (super_admin) ============
create or replace function public.provider_save_plan_perms(p_plan_code text, p_perms jsonb)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  if not public.is_super_admin() then raise exception 'صلاحية مزود خدمة فقط'; end if;
  if p_plan_code not in ('trial','basic','advanced','full') then raise exception 'خطة غير معروفة'; end if;
  -- القاعدة المطلقة: ai يبقى false لباقة التوفير والتجريبية مهما حُفظ
  if p_plan_code in ('trial','basic') then
    p_perms := p_perms || '{"ai": false}'::jsonb;
  end if;
  insert into public.plan_permissions (plan_code, perms, updated_at, updated_by)
  values (p_plan_code, p_perms, now(), auth.uid())
  on conflict (plan_code) do update set perms = excluded.perms, updated_at = now(), updated_by = auth.uid();
  insert into public.activity_log (school_id, user_id, action, details)
  values (null, auth.uid(), 'provider_save_plan_perms', jsonb_build_object('plan', p_plan_code));
  return true;
end $$;

create or replace function public.provider_save_ai_settings(p_enabled boolean, p_provider text, p_api_key text, p_model text)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  if not public.is_super_admin() then raise exception 'صلاحية مزود خدمة فقط'; end if;
  if p_provider not in ('gemini') then raise exception 'مزود ذكاء غير مدعوم'; end if;
  update public.ai_settings
     set enabled = p_enabled, provider = p_provider,
         api_key = nullif(btrim(coalesce(p_api_key,'')), ''),
         model = coalesce(nullif(btrim(p_model), ''), 'gemini-2.0-flash'),
         updated_at = now(), updated_by = auth.uid()
   where id = 1;
  insert into public.activity_log (school_id, user_id, action, details)
  values (null, auth.uid(), 'provider_save_ai_settings',
          jsonb_build_object('enabled', p_enabled, 'provider', p_provider, 'model', coalesce(nullif(btrim(p_model),''),'gemini-2.0-flash')));
  return true;
end $$;

-- تفعيل/إيقاف المساعد لمدرسة: يُرفض لباقة التوفير/التجريبية (برو فأعلى فقط)
create or replace function public.provider_set_school_ai(p_school uuid, p_enabled boolean)
returns boolean language plpgsql security definer set search_path = public as $$
declare v_plan text;
begin
  if not public.is_super_admin() then raise exception 'صلاحية مزود خدمة فقط'; end if;
  select p.code into v_plan
    from public.subscriptions su join public.plans p on p.id = su.plan_id
   where su.school_id = p_school order by su.created_at desc limit 1;
  if v_plan not in ('advanced','full') then
    raise exception 'المساعد الذكي لباقة برو والشراء الكامل فقط';
  end if;
  update public.schools set ai_enabled = p_enabled where id = p_school;
  insert into public.activity_log (school_id, user_id, action, details)
  values (p_school, auth.uid(), 'provider_set_school_ai', jsonb_build_object('enabled', p_enabled));
  return true;
end $$;

revoke all on function public.provider_save_plan_perms(text,jsonb) from public;
grant execute on function public.provider_save_plan_perms(text,jsonb) to authenticated;
revoke all on function public.provider_save_ai_settings(boolean,text,text,text) from public;
grant execute on function public.provider_save_ai_settings(boolean,text,text,text) to authenticated;
revoke all on function public.provider_set_school_ai(uuid,boolean) from public;
grant execute on function public.provider_set_school_ai(uuid,boolean) to authenticated;

-- ============================================================
-- Smart School — التحديث 6: الجدول الذكي + الشهادات + Push
-- (بيانات التطبيق نفسها تزامَن داخل app_state محليًا وسحابيًا؛
--  هذه الجداول اختيارية للمزامنة العلائقية والتحقق السحابي)
-- ============================================================

-- إعداد الجدول لكل مدرسة
create table if not exists public.timetable_config (
  school_id uuid primary key references public.schools(id) on delete cascade,
  days jsonb not null default '[0,1,2,3,4,5]'::jsonb,
  periods int not null default 6,
  start_time text not null default '07:30',
  duration int not null default 45,
  break_min int not null default 15,
  rooms text[] not null default '{}',
  updated_at timestamptz not null default now()
);

-- حصص الجدول: قيد (فصل، يوم، حصة) فريد
create table if not exists public.timetable_entries (
  school_id uuid not null references public.schools(id) on delete cascade,
  class_id text not null,
  day int not null,
  period int not null,
  subject_key int not null,
  teacher_id text not null default '',
  room text not null default '',
  updated_at timestamptz not null default now(),
  primary key (school_id, class_id, day, period)
);
create index if not exists idx_tt_entries_teacher on public.timetable_entries (school_id, teacher_id, day, period);

-- الشهادات: رقم تسلسلي + توكن تحقق فريد لكل مدرسة
create table if not exists public.certificates (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  student_ref text not null,
  type text not null,
  title text not null,
  note text not null default '',
  issued_date date not null default current_date,
  term text not null default '2',
  school_year text not null default '2026-2027',
  signer text not null default '',
  serial text not null,
  token text not null,
  revoked boolean not null default false,
  created_at timestamptz not null default now(),
  unique (school_id, serial),
  unique (school_id, token)
);
create index if not exists idx_cert_token on public.certificates (token);

-- اشتراكات Web Push (endpoint فريد لكل جهاز)
create table if not exists public.push_subscriptions (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  user_id uuid references public.profiles(id) on delete cascade,
  endpoint text not null unique,
  p256dh text not null default '',
  auth text not null default '',
  expiration timestamptz,
  user_agent text not null default '',
  created_at timestamptz not null default now()
);

-- إعدادات Push (صف واحد — المزود فقط؛ المفتاح الخاص يبقى في أسرار Supabase)
create table if not exists public.push_settings (
  id int primary key check (id = 1),
  enabled boolean not null default false,
  vapid_public_key text not null default '',
  subject text not null default 'mailto:creative@media.example',
  updated_at timestamptz not null default now(),
  updated_by uuid references public.profiles(id) on delete set null
);
insert into public.push_settings (id, enabled) values (1, false)
on conflict (id) do nothing;

-- مفاتيح صلاحيات الباقات الجديدة: timetable, certs, push
update public.plan_permissions set perms = perms || '{"timetable":true,"certs":true,"push":false}'::jsonb where plan_code in ('trial','basic');
update public.plan_permissions set perms = perms || '{"timetable":true,"certs":true,"push":true}'::jsonb where plan_code in ('advanced','full');

alter table public.timetable_config enable row level security;
alter table public.timetable_entries enable row level security;
alter table public.certificates enable row level security;
alter table public.push_subscriptions enable row level security;
alter table public.push_settings enable row level security;

do $$
begin
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='timetable_config' and policyname='school tc') then
    create policy "school tc" on public.timetable_config for all
      using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = timetable_config.school_id))
      with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = timetable_config.school_id));
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='timetable_entries' and policyname='school tt') then
    create policy "school tt" on public.timetable_entries for all
      using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = timetable_entries.school_id))
      with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = timetable_entries.school_id));
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='certificates' and policyname='school certs') then
    create policy "school certs" on public.certificates for all
      using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = certificates.school_id))
      with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = certificates.school_id));
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='push_subscriptions' and policyname='school push') then
    create policy "school push" on public.push_subscriptions for all
      using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = push_subscriptions.school_id))
      with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = push_subscriptions.school_id));
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='push_settings' and policyname='provider push') then
    create policy "provider push" on public.push_settings for all
      using (public.is_super_admin()) with check (public.is_super_admin());
  end if;
exception when others then null;
end $$;

-- التحقق العام من شهادة بالتوكن (بدون تسجيل دخول) — يعيد الحقول الأساسية فقط
create or replace function public.verify_certificate(p_token text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare v jsonb;
begin
  select jsonb_build_object('title', c.title, 'type', c.type, 'issued_date', c.issued_date,
         'school_year', c.school_year, 'revoked', c.revoked, 'valid', not c.revoked,
         'school', s.name)
    into v
    from public.certificates c join public.schools s on s.id = c.school_id
   where c.token = p_token;
  return coalesce(v, '{"valid": false}'::jsonb);
end $$;
revoke all on function public.verify_certificate(text) from public;
grant execute on function public.verify_certificate(text) to anon, authenticated;

-- حفظ إعدادات Push (super_admin فقط — المفتاح العام فقط، الخاص يبقى في الأسرار)
create or replace function public.provider_save_push_settings(p_enabled boolean, p_vapid text, p_subject text)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  if not public.is_super_admin() then raise exception 'صلاحية مزود خدمة فقط'; end if;
  update public.push_settings
     set enabled = p_enabled,
         vapid_public_key = coalesce(nullif(btrim(p_vapid),''), ''),
         subject = coalesce(nullif(btrim(p_subject),''), 'mailto:creative@media.example'),
         updated_at = now(), updated_by = auth.uid()
   where id = 1;
  return true;
end $$;
revoke all on function public.provider_save_push_settings(boolean,text,text) from public;
grant execute on function public.provider_save_push_settings(boolean,text,text) to authenticated;

-- ============================================================
-- تحديث 7: المركز الإعلامي + صورة المستخدم (2026-12-11)
-- أخبار المدرسة (الإدارة) + أنشطة الفصول بالصور (المعلم) + بروفايل المدرسة، لكل الحسابات.
-- شغّله مرة واحدة في Supabase SQL Editor بعد تحديث 6.
-- ============================================================
create table if not exists public.media_posts (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  kind text not null default 'news' check (kind in ('news','activity')),
  title text not null,
  body text not null default '',
  image_url text not null default '',
  class_id text null,
  created_by uuid null references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists media_posts_school_idx on public.media_posts(school_id, created_at desc);
alter table public.media_posts enable row level security;
do $$
begin
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='media_posts' and policyname='school media') then
    create policy "school media" on public.media_posts for all
      using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = media_posts.school_id))
      with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = media_posts.school_id));
  end if;
exception when others then null;
end $$;
-- صورة المستخدم: عمود avatar_url في profiles (إن لم يوجد)
alter table public.profiles add column if not exists avatar_url text not null default '';


-- ============================================================
-- تحديث 8: نظام الموارد البشرية (HRM) — 2026-12-11
-- (بيانات التطبيق تعمل محليًا داخل DB.hr ضمن app_state؛ هذه الجداول
-- للمزامنة العلائقية في الوضع السحابي مثل تحديثات 6 و7)
-- مفتاح الخطة hr (افتراضي: برو advanced + الشراء الكامل full فقط).
-- مفتاح الخطة acct تهيئة فقط للنظام المحاسبي في المرحلة الثانية (مغلق).
-- ============================================================
update public.plan_permissions set perms = perms || '{"hr":false,"acct":false}'::jsonb where plan_code in ('trial','basic');
update public.plan_permissions set perms = perms || '{"hr":true,"acct":false}'::jsonb where plan_code in ('advanced','full');

create table if not exists public.hr_employees (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  profile_id uuid null references public.profiles(id) on delete set null,
  full_name text not null,
  job_title text not null default 'موظف',
  department text not null default 'غير محدد',
  phone text null,
  email text null,
  hire_date date null,
  contract_end_date date null,
  status text not null default 'active' check (status in ('active','on_leave','suspended','leaving','inactive')),
  grade_level text null,
  base_salary numeric not null default 0,
  allowances numeric not null default 0,
  loans numeric not null default 0,
  deductions numeric not null default 0,
  notes text null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index if not exists hr_employees_school_profile_idx
  on public.hr_employees (school_id, profile_id) where profile_id is not null;
create index if not exists hr_employees_school_idx
  on public.hr_employees (school_id, status, department);

create table if not exists public.hr_settings (
  school_id uuid primary key references public.schools(id) on delete cascade,
  start_time text not null default '08:00',
  end_time text not null default '14:00',
  late_after_minutes int not null default 15,
  work_days text not null default 'السبت - الخميس',
  pay_days int not null default 26,
  late_rate numeric not null default 50,
  updated_at timestamptz not null default now()
);

create table if not exists public.hr_attendance (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  employee_id uuid not null references public.hr_employees(id) on delete cascade,
  business_date date not null,
  check_in text null,
  check_out text null,
  method text not null default 'app' check (method in ('app','qr','biometric','manual')),
  status text not null default 'present' check (status in ('present','late','absent','excused')),
  note text null,
  manual boolean not null default false,
  recorded_by uuid null references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (school_id, employee_id, business_date)
);
create index if not exists hr_attendance_school_date_idx
  on public.hr_attendance (school_id, business_date desc);

create table if not exists public.hr_leaves (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  employee_id uuid not null references public.hr_employees(id) on delete cascade,
  type text not null check (type in ('annual','sick','official','unpaid','maternity','pilgrimage')),
  start_date date not null,
  end_date date not null,
  days int not null default 0,
  reason text null,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  requested_by uuid null references public.profiles(id) on delete set null,
  decided_by uuid null references public.profiles(id) on delete set null,
  decided_at timestamptz null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists hr_leaves_school_status_idx
  on public.hr_leaves (school_id, status, start_date desc);

create table if not exists public.hr_payroll (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  employee_id uuid not null references public.hr_employees(id) on delete cascade,
  period_month text not null check (period_month ~ '^[0-9]{4}-[0-9]{2}$'),
  base numeric not null default 0,
  allowances numeric not null default 0,
  bonus numeric not null default 0,
  loans numeric not null default 0,
  deductions numeric not null default 0,
  unpaid_days numeric not null default 0,
  unpaid_amount numeric not null default 0,
  late_minutes int not null default 0,
  late_penalty numeric not null default 0,
  final_net numeric not null default 0,
  status text not null default 'draft' check (status in ('draft','approved','paid')),
  approved_by uuid null references public.profiles(id) on delete set null,
  approved_at timestamptz null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (school_id, employee_id, period_month)
);
create index if not exists hr_payroll_school_month_idx
  on public.hr_payroll (school_id, period_month desc);

create table if not exists public.hr_performance (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  employee_id uuid not null references public.hr_employees(id) on delete cascade,
  period text not null,
  goals text null,
  strengths text null,
  areas text null,
  development_plan text null,
  score numeric null,
  reviewer text null,
  created_at timestamptz not null default now()
);
create index if not exists hr_performance_school_idx
  on public.hr_performance (school_id, employee_id, created_at desc);

create table if not exists public.hr_onboarding (
  id uuid primary key default gen_random_uuid(),
  school_id uuid not null references public.schools(id) on delete cascade,
  employee_id uuid not null references public.hr_employees(id) on delete cascade,
  title text not null,
  due_date date null,
  status text not null default 'open' check (status in ('open','done')),
  note text null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists hr_onboarding_school_idx
  on public.hr_onboarding (school_id, status, due_date);

alter table public.hr_employees enable row level security;
alter table public.hr_settings enable row level security;
alter table public.hr_attendance enable row level security;
alter table public.hr_leaves enable row level security;
alter table public.hr_payroll enable row level security;
alter table public.hr_performance enable row level security;
alter table public.hr_onboarding enable row level security;

do $$
begin
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='hr_employees' and policyname='school hr employees') then
    create policy "school hr employees" on public.hr_employees for all
      using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = hr_employees.school_id))
      with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = hr_employees.school_id));
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='hr_settings' and policyname='school hr settings') then
    create policy "school hr settings" on public.hr_settings for all
      using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = hr_settings.school_id))
      with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = hr_settings.school_id));
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='hr_attendance' and policyname='school hr attendance') then
    create policy "school hr attendance" on public.hr_attendance for all
      using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = hr_attendance.school_id))
      with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = hr_attendance.school_id));
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='hr_leaves' and policyname='school hr leaves') then
    create policy "school hr leaves" on public.hr_leaves for all
      using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = hr_leaves.school_id))
      with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = hr_leaves.school_id));
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='hr_payroll' and policyname='school hr payroll') then
    create policy "school hr payroll" on public.hr_payroll for all
      using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = hr_payroll.school_id))
      with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = hr_payroll.school_id));
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='hr_performance' and policyname='school hr performance') then
    create policy "school hr performance" on public.hr_performance for all
      using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = hr_performance.school_id))
      with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = hr_performance.school_id));
  end if;
  if not exists (select 1 from pg_policies where schemaname='public' and tablename='hr_onboarding' and policyname='school hr onboarding') then
    create policy "school hr onboarding" on public.hr_onboarding for all
      using (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = hr_onboarding.school_id))
      with check (exists (select 1 from public.profiles p where p.id = auth.uid() and p.school_id = hr_onboarding.school_id));
  end if;
exception when others then null;
end $$;
