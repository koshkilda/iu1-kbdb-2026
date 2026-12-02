-- V3 — индексы под частые запросы проекта.
set search_path = project;

create index if not exists telemetry_sensor_ts_idx
    on telemetry (sensor_id, ts desc);

create index if not exists event_unit_ts_idx
    on event (unit_id, ts desc);

create index if not exists maintenance_unit_performed_idx
    on maintenance (unit_id, performed_at desc);
