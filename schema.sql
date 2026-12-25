-- ===== EAGLES EYE : Supabase schema (run once in SQL Editor) =====
create table profiles(
  id uuid primary key references auth.users on delete cascade,
  name text, phone text,
  role text not null default 'ext' check (role in ('admin','ext','int')),   -- admin / ext = purchaser (outside staff) / int = melting unit staff
  modules text[] not null default '{buy}',                                  -- buy,pellet,foundry,dross
  items int[] not null default '{}',                                        -- allowed item ids (empty = all)
  active boolean not null default false,
  created_at timestamptz default now());
create table items(id serial primary key, name text unique not null, active boolean not null default true);
create table parties(id serial primary key, code text unique, name text not null, phone text, place text,
  created_by uuid default auth.uid(), created_at timestamptz default now(), updated_at timestamptz default now());
create table purchases(
  id uuid primary key default gen_random_uuid(),
  date date not null default current_date,
  party_id int not null references parties, item_id int not null references items,
  kg numeric not null check (kg>0), rate numeric default 0, transport numeric default 0,
  photo text, created_by uuid default auth.uid(),
  created_at timestamptz default now(), updated_at timestamptz default now(), deleted boolean not null default false);
create table entries(                                                        -- pellet / foundry / dross / sell / trade
  id uuid primary key default gen_random_uuid(),
  module text not null check (module in ('pellet','foundry','dross','sell','trade')),
  date date not null default current_date, data jsonb not null,
  created_by uuid default auth.uid(),
  created_at timestamptz default now(), updated_at timestamptz default now(), deleted boolean not null default false);
create table audit_log(id bigserial primary key, tbl text, row_id text, action text, old jsonb, new jsonb,
  by uuid default auth.uid(), at timestamptz default now());

insert into items(name) values ('UBC'),('Turning'),('Radiator');

-- ===== helper functions =====
create function my_role() returns text language sql security definer stable as $$ select role from profiles where id=auth.uid() and active $$;
create function my_items() returns int[] language sql security definer stable as $$ select coalesce((select items from profiles where id=auth.uid()),'{}') $$;
create function is_admin() returns boolean language sql security definer stable as $$ select coalesce(my_role()='admin',false) $$;
create function has_mod(m text) returns boolean language sql security definer stable as
$$ select exists(select 1 from profiles where id=auth.uid() and active and (role='admin' or m=any(modules))) $$;

-- new signup -> inactive profile (admin approves later)
create function new_user() returns trigger language plpgsql security definer as $$
begin insert into profiles(id,name,phone) values(new.id,new.raw_user_meta_data->>'name',new.raw_user_meta_data->>'phone'); return new; end $$;
create trigger on_signup after insert on auth.users for each row execute function new_user();

-- party code P-001 ...
create function party_code() returns trigger language plpgsql as $$ begin new.code:='P-'||lpad(new.id::text,3,'0'); return new; end $$;
create trigger t_party_code before insert on parties for each row execute function party_code();

-- audit trail: every insert / edit / delete is logged with old + new values
create function audit() returns trigger language plpgsql security definer as $$
begin
  if tg_op='INSERT' then
    insert into audit_log(tbl,row_id,action,new) values(tg_table_name,new.id::text,'insert',to_jsonb(new));
  else
    new.updated_at:=now();
    insert into audit_log(tbl,row_id,action,old,new)
    values(tg_table_name,new.id::text,case when to_jsonb(new)->>'deleted'='true' and to_jsonb(old)->>'deleted'='false' then 'delete' else 'update' end,to_jsonb(old),to_jsonb(new));
  end if; return new; end $$;
create trigger a_pur before insert or update on purchases for each row execute function audit();
create trigger a_ent before insert or update on entries   for each row execute function audit();
create trigger a_par before insert or update on parties   for each row execute function audit();

-- ===== row level security =====
alter table profiles enable row level security; alter table items enable row level security;
alter table parties enable row level security;  alter table purchases enable row level security;
alter table entries enable row level security;  alter table audit_log enable row level security;

create policy pf_sel on profiles for select using (id=auth.uid() or is_admin());
create policy pf_upd on profiles for update using (is_admin()) with check (is_admin());
create policy it_sel on items for select using (auth.uid() is not null);
create policy it_all on items for all using (is_admin()) with check (is_admin());
create policy pa_sel on parties for select using (has_mod('buy'));
create policy pa_ins on parties for insert with check (has_mod('buy'));
create policy pa_upd on parties for update using (is_admin());

-- purchases: ext = add only (sees own last 2 days) | int = add + edit all | admin = all
create policy pu_ins on purchases for insert with check (has_mod('buy') and created_by=auth.uid()
  and (cardinality(my_items())=0 or item_id=any(my_items()) or is_admin()));
create policy pu_sel on purchases for select using (is_admin() or (my_role()='int' and has_mod('buy'))
  or (my_role()='ext' and created_by=auth.uid() and date>=current_date-1));
create policy pu_upd on purchases for update using (is_admin() or (my_role()='int' and has_mod('buy')))
  with check (is_admin() or (my_role()='int' and has_mod('buy')));

-- pellet / foundry / dross: int + admin (sell / trade: admin only)
create policy en_sel on entries for select using (is_admin() or (my_role()='int' and has_mod(module)));
create policy en_ins on entries for insert with check ((my_role()='int' or is_admin()) and has_mod(module) and created_by=auth.uid());
create policy en_upd on entries for update using (is_admin() or (my_role()='int' and has_mod(module)))
  with check (is_admin() or (my_role()='int' and has_mod(module)));

create policy au_sel on audit_log for select using (is_admin());

-- ===== private photo storage (slip photos) =====
insert into storage.buckets(id,name,public) values('slips','slips',false) on conflict do nothing;
create policy sl_ins on storage.objects for insert with check (bucket_id='slips' and has_mod('buy') and (storage.foldername(name))[1]=auth.uid()::text);
create policy sl_sel on storage.objects for select using (bucket_id='slips' and (is_admin() or (storage.foldername(name))[1]=auth.uid()::text));



-- ===== party history shown to purchasers while entering a purchase (last 5 only, no photos / other parties) =====
create function party_recent(p int) returns table(date date, item text, kg numeric, rate numeric, transport numeric)
language sql security definer stable as $$
  select pu.date, i.name, pu.kg, pu.rate, pu.transport from purchases pu join items i on i.id=pu.item_id
  where pu.party_id=p and not pu.deleted and has_mod('buy') order by pu.date desc, pu.created_at desc limit 5 $$;
create function item_avg(it int) returns numeric language sql security definer stable as $$
  select round(sum(kg*rate)/nullif(sum(kg),0),2) from purchases
  where item_id=it and not deleted and date>=current_date-30 and has_mod('buy') $$;
revoke execute on function party_recent(int), item_avg(int) from public, anon;
grant execute on function party_recent(int), item_avg(int) to authenticated;

-- ===== MOBILE NOTIFICATION on every new purchase entry (Telegram and/or ntfy) =====
create extension if not exists pg_net;
create table app_settings(key text primary key, value text);
alter table app_settings enable row level security;            -- no policy = nobody can read it from the app
create function notify_purchase() returns trigger language plpgsql security definer as $$
declare tok text; chat text; topic text; msg text; pn text; inm text; sn text;
begin
  select name into pn from parties where id=new.party_id;
  select name into inm from items where id=new.item_id;
  select name into sn from profiles where id=new.created_by;
  msg:=format('NEW PURCHASE: %s | %s | %s kg @ Rs %s | transport Rs %s | by %s', pn, inm, new.kg, new.rate, new.transport, coalesce(sn,'?'));
  select value into tok from app_settings where key='telegram_token';
  select value into chat from app_settings where key='telegram_chat';
  select value into topic from app_settings where key='ntfy_topic';
  if tok is not null and chat is not null then
    perform net.http_post(url:='https://api.telegram.org/bot'||tok||'/sendMessage', headers:='{"Content-Type":"application/json"}'::jsonb, body:=jsonb_build_object('chat_id',chat,'text',msg));
  end if;
  if topic is not null then
    perform net.http_post(url:='https://ntfy.sh', headers:='{"Content-Type":"application/json"}'::jsonb, body:=jsonb_build_object('topic',topic,'title','Eagles Eye','message',msg));
  end if;
  return new;
exception when others then return new;                           -- a notification problem must never block a purchase entry
end $$;
create trigger n_pur after insert on purchases for each row execute function notify_purchase();
-- Then run ONE of these (see GUIDE.md):
--   insert into app_settings values ('telegram_token','123456:ABC...'),('telegram_chat','123456789');
--   insert into app_settings values ('ntfy_topic','eagles-eye-your-long-random-name');

-- ===== FIRST ADMIN: after you register yourself in the app, run this once (put your phone number) =====
-- update profiles set role='admin', active=true, modules='{buy,pellet,foundry,dross}' where phone='9XXXXXXXXX';
