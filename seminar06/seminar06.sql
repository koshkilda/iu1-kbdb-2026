-- =====================================================================
--  Семинар 5–6, задача B5 · Роли и политики защиты строк. Ваши решения.
--  ФИО: Федюнева Анастасия Юрьевна   Группа: ИУ1-72Б
--
--  Перед началом:   make setup SEM=06
--  Прогнать файл:   make run SEM=06     (файл можно запускать много раз — в начале всё удаляется)
-- =====================================================================

-- ---------- уборка от прошлого запуска (не менять)
drop policy if exists station_only on work_order;
alter table work_order disable row level security;
drop table if exists app_user_station;
do $$ begin
  if exists (select from pg_roles where rolname = 'plant_app') then
    execute 'drop owned by plant_app'; execute 'drop role plant_app'; end if;
  if exists (select from pg_roles where rolname = 'dispatcher_north') then
    execute 'drop owned by dispatcher_north'; execute 'drop role dispatcher_north'; end if;
end $$;

-- =====================================================================
--  B5.1 · Роль приложения plant_app (принцип минимальных привилегий)
--  Права: читать unit, part, station; читать, добавлять и изменять work_order и work_order_line.
--  Ни удалять, ни менять схему plant_app не может.
--  Ожидается: в проверке ниже insert проходит, delete — ERROR: permission denied for table work_order
-- =====================================================================
create role plant_app login password 'app';
grant usage on schema public to plant_app;
grant select on unit, part, station to plant_app;
grant select, insert, update on work_order, work_order_line to plant_app;
grant usage, select on all sequences in schema public to plant_app;



-- проверка (каждое действие — в транзакции с откатом: данные не меняются)
set role plant_app;
begin; insert into work_order (unit_id, created_at, status, title) values ('K-1', now(), 'new', 'Проверка прав'); rollback;
begin; delete from work_order where id = 1; rollback;
reset role;


-- =====================================================================
--  B5.2 · Политика защиты строк: диспетчер видит только свою площадку
--  Таблица app_user_station: какая роль за какую площадку отвечает.
--  Напишите политику station_only на work_order и включите защиту строк.
--  Ожидается: под dispatcher_north — 11 360 заявок, только K-1…K-4;
--             вставка заявки для 'P-1' — ERROR: new row violates row-level security policy;
--             update заявок 'P-1' — UPDATE 0
-- =====================================================================
create table app_user_station (role_name text primary key, station_id int not null references station (id));
insert into app_user_station values ('dispatcher_north', 1);
create role dispatcher_north login password 'north';
grant select, insert, update on work_order to dispatcher_north;
grant select on unit, app_user_station to dispatcher_north;

alter table work_order enable row level security;

create policy station_only on work_order
  using (
    unit_id in (
      select u.id
      from unit u
      join app_user_station aus on aus.station_id = u.station_id
      where aus.role_name = current_user
    )
  )
  with check (
    unit_id in (
      select u.id
      from unit u
      join app_user_station aus on aus.station_id = u.station_id
      where aus.role_name = current_user
    )
  );



-- проверка
set role dispatcher_north;
select count(*) as visible_orders from work_order;
select unit_id, count(*) from work_order group by unit_id order by unit_id;
begin; insert into work_order (unit_id, created_at, status, title) values ('P-1', now(), 'new', 'Чужая площадка'); rollback;
begin; update work_order set status = 'cancelled' where unit_id = 'P-1'; rollback;
reset role;
select count(*) as all_orders from work_order;           -- student — суперпользователь: политика его не ограничивает

-- уборка, чтобы политика не мешала задачам B1–B4 (не менять)
drop policy if exists station_only on work_order;
alter table work_order disable row level security;



-- =====================================================================
--  Проектная часть: главные запросы и планы
-- =====================================================================
set search_path = project;

-- Запрос 1. Последние события по агрегату (страница диспетчера)
-- Обслуживается индексом event_unit_ts_idx.
explain (analyze, buffers, costs off)
select id, ts, severity, message
from event
where unit_id = 'K-1'
order by ts desc
limit 20;

-- Запрос 2. Телеметрия датчика за сутки
-- Обслуживается telemetry_pkey (sensor_id, ts), B-дерево читается в обе стороны.
explain (analyze, buffers, costs off)
select ts, value
from telemetry
where sensor_id = 1
  and ts >= '2025-09-02'::timestamptz
  and ts <  '2025-09-03'::timestamptz
order by ts;

-- Запрос 3. Ремонты K-2 за июнь 2024
-- Обслуживается maintenance_unit_performed_idx (unit_id, performed_at desc).
-- План (EXPLAIN ANALYZE):
--   Sort (actual time=0.385..0.410 rows=240 loops=1)
--     Sort Key: performed_at DESC
--     Sort Method: quicksort  Memory: 36kB
--     ->  Bitmap Heap Scan on maintenance
--           Recheck Cond: ((unit_id = 2) AND (performed_at >= ...) AND (performed_at < ...))
--           ->  Bitmap Index Scan on maintenance_unit_performed_idx
--                 Index Cond: ((unit_id = 2) AND (performed_at >= ...) AND (performed_at < ...))
--   Execution Time: ~0.5 ms
explain (analyze, buffers, costs off)
select id, performed_at, engineer_id, notes
from maintenance
where unit_id = 2
  and performed_at >= '2024-06-01'::timestamptz
  and performed_at <  '2024-07-01'::timestamptz
order by performed_at desc;

-- Запрос 4. Агрегаты с последним размещением на площадке (история)
explain (analyze, buffers, costs off)
select u.id, u.code, up.station_id, up.valid_from
from unit u
join unit_placement up on up.unit_id = u.id
where up.valid_to is null
order by u.code;
