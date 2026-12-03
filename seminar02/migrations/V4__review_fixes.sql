-- V4 — исправления по ревью:
--   1. удалён дублирующий индекс telemetry_sensor_ts_idx (покрыт telemetry_pkey)
--   2. комментарии к оставшимся индексам — какой запрос обслуживают
--   3. document.doc_type — перечисление через CHECK
--   4. unit_placement: запрет пересекающихся интервалов (exclude using gist)
--   5. unit_placement заполнена из unit.station_id
--   6. maintenance_part.qty — numeric вместо int (дробные литры/кг)
set search_path = project;

-- 1. Лишний индекс: (sensor_id, ts) уже покрыт primary key telemetry_pkey,
--    B-дерево читается и в обратном порядке, отдельный индекс только замедляет вставку.
drop index if exists telemetry_sensor_ts_idx;

-- 2. Комментарии к индексам.
comment on index event_unit_ts_idx is
    'События агрегата по времени: select ... where unit_id = ? order by ts desc';
comment on index maintenance_unit_performed_idx is
    'Ремонты агрегата по времени: select ... where unit_id = ? order by performed_at desc';

-- 3. doc_type — перечисление, а не свободный text.
alter table document
    add constraint document_doc_type_check
    check (doc_type in ('manual', 'certificate', 'drawing', 'report', 'other'));

-- 4. Запрет двух открытых интервалов у одного агрегата.
create extension if not exists btree_gist;
alter table unit_placement
    add constraint unit_placement_no_overlap
    exclude using gist (unit_id with =, tstzrange(valid_from, valid_to) with &&);

-- 5. Заполнить историю из текущего unit.station_id (если ещё пусто).
insert into unit_placement (unit_id, station_id, valid_from, valid_to)
select u.id, u.station_id, u.commissioned::timestamptz, null
from unit u
where not exists (
    select 1 from unit_placement up where up.unit_id = u.id
);

-- 6. qty — numeric, чтобы можно было записать 0.5 л.
alter table maintenance_part
    alter column qty type numeric(10,3);

-- 7. Комментарии к неочевидным столбцам.
comment on column unit.station_id is
    'Текущая площадка (кеш; полная история — в unit_placement)';
comment on column unit_placement.valid_from is
    'Начало интервала размещения (включительно)';
comment on column unit_placement.valid_to is
    'Конец интервала (не включая); null — по сей день';
