-- =====================================================================
--  Семинар 5–6, часть A · Оптимизационный марафон. Ваши решения.
--  ФИО: ______________________   Группа: ________
--
--  Перед началом:   make setup SEM=05     (около минуты: 3,1 млн показаний и 500 тыс. событий, без индексов)
--  Работать удобнее в make psql: копируйте запрос, смотрите план, создавайте индекс, смотрите снова.
--  Прогнать весь файл:  make run SEM=05
--
--  Для каждой задачи:
--    1) выполните запрос с explain (analyze, buffers) два-три раза, запишите лучшее время — «до»;
--    2) найдите в плане узел, где уходит время;
--    3) решение — индекс и/или переписанный запрос (результат должен остаться тем же!);
--    4) снова explain (analyze, buffers) — «после». Цель: быстрее минимум в 100 раз.
--    Всё — в report.md: время до/после, ключевые строки плана, почему стало быстрее.
-- =====================================================================
\timing on
set timezone = 'Europe/Moscow';


-- =====================================================================
--  A1 · Показания датчика 11 за 3 сентября
--  Ожидается: 1 440 строк
-- =====================================================================
explain (analyze, buffers)
select ts, value from big_telemetry
where sensor_id = 11 and ts::date = '2026-09-03'
order by ts;

-- решение:



-- =====================================================================
--  A2 · Последние 20 аварийных остановов насоса P-2
--  Ожидается: 20 строк, самая новая — 2026-09-28
-- =====================================================================
explain (analyze, buffers)
select ts, severity, message from big_event
where unit_id = 'P-2' and severity = 'unplanned_stop'
order by ts desc
limit 20;

-- решение:



-- =====================================================================
--  A3 · Последнее показание каждого датчика (экран «текущее состояние»)
--  Ожидается: 18 строк, у всех ts = 2026-09-28 23:59:00+03
--  Подсказка: одного индекса мало — запрос придётся переписать (lateral … limit 1)
-- =====================================================================
explain (analyze, buffers)
select distinct on (sensor_id) sensor_id, ts, value
from big_telemetry
order by sensor_id, ts desc;

-- решение:



-- =====================================================================
--  A4 · Поиск в журнале событий по номеру сообщения
--  Ожидается: 50 строк
-- =====================================================================
explain (analyze, buffers)
select id, ts, unit_id, message from big_event
where message like '%№ 7771';

-- решение:



-- =====================================================================
--  A5 · Неподтверждённые оператором события (ack = false) за последнюю неделю, по агрегатам
--  Ожидается: 7 строк, всего 688 событий
-- =====================================================================
explain (analyze, buffers)
select unit_id, count(*) from big_event
where attrs @> '{"ack": false}' and ts >= '2026-09-21 00:00+03'
group by unit_id
order by unit_id;

-- решение:



-- =====================================================================
--  A6 · Поиск без учёта регистра по началу сообщения
--  Ожидается: 93 строки
-- =====================================================================
explain (analyze, buffers)
select id, ts, unit_id, message from big_event
where lower(message) like 'срабатывание защиты по вибрации № 512%';

-- решение:



-- =====================================================================
--  A7 · Почасовые средние всех датчиков за сутки (отчёт за 3 сентября)
--  Ожидается: 432 строки (24 часа × 18 датчиков)
--  Вопрос: можно ли здесь ускорить в 100 раз? Если нет — докажите планом, почему.
--  Сравните B-дерево по ts и BRIN по ts: время, размер, создание.
-- =====================================================================
explain (analyze, buffers)
select date_trunc('hour', ts) as hour, sensor_id, round(avg(value), 2) as avg_value
from big_telemetry
where ts >= '2026-09-03 00:00+03' and ts < '2026-09-04 00:00+03'
group by 1, 2
order by 1, 2;

-- решение:



-- =====================================================================
--  A8 · Цена ваших индексов
--  Вставьте 100 000 событий в две копии big_event: без индексов и со всеми вашими индексами.
-- =====================================================================
drop table if exists ev_bare, ev_indexed;
create table ev_bare (like big_event);                       -- только столбцы
create table ev_indexed (like big_event including all);      -- столбцы + все индексы big_event

insert into ev_bare select * from big_event where id <= 100000;
insert into ev_indexed overriding system value select * from big_event where id <= 100000;

select relname,
       pg_size_pretty(pg_table_size(oid))   as table_size,
       pg_size_pretty(pg_indexes_size(oid)) as indexes_size
from pg_class where relname in ('ev_bare', 'ev_indexed', 'big_event', 'big_telemetry');

-- какие индексы использовались, какие — нет
select relname, indexrelname, idx_scan, pg_size_pretty(pg_relation_size(indexrelid)) as size
from pg_stat_user_indexes
where relname in ('big_event', 'big_telemetry')
order by relname, indexrelname;

drop table ev_bare, ev_indexed;


-- =====================================================================
--  A9* · Ошибка оптимизатора: устаревшая статистика (по желанию)
--  Загрузка 300 000 событий нового агрегата K-5 — и запрос сразу после неё.
--  Сравните оценку rows и факт до и после ANALYZE.
-- =====================================================================
alter table big_event set (autovacuum_enabled = off);       -- чтобы autovacuum не успел вмешаться
insert into big_event (unit_id, station, ts, severity, message, attrs)
select 'K-5', 'Северная', timestamptz '2026-09-29 00:00+03' + i * interval '1 second',
       'info', 'Пусконаладка № ' || i, '{}'
from generate_series(1, 300000) as i;

explain (analyze, buffers)
select severity, count(*) from big_event where unit_id = 'K-5' group by severity;

analyze big_event;

explain (analyze, buffers)
select severity, count(*) from big_event where unit_id = 'K-5' group by severity;

-- уборка (не менять)
delete from big_event where unit_id = 'K-5';
alter table big_event reset (autovacuum_enabled);
vacuum analyze big_event;
