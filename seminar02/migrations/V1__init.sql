-- =====================================================================
--  V1 — первая версия схемы проекта.
-- =====================================================================
create schema if not exists project;
set search_path = project;

-- Справочники
create table unit_kind (
    code  text primary key,
    name  text not null
);
comment on table unit_kind is 'Справочник типов агрегатов';

create table station (
    id      int  generated always as identity primary key,
    code    text not null unique,
    name    text not null,
    region  text not null
);
comment on table station is 'Площадка, на которой стоит оборудование';

create table unit (
    id            int  generated always as identity primary key,
    code          text not null unique,
    station_id    int  not null references station(id) on delete restrict,
    kind          text not null references unit_kind(code),
    model         text not null,
    commissioned  date not null,
    created_at    timestamptz not null default now()
);
comment on table unit is 'Агрегат на площадке';

create table sensor (
    id              int  generated always as identity primary key,
    serial_no       text not null unique,
    unit_id         int  not null references unit(id) on delete cascade,
    kind            text not null check (kind in ('temp','vibration','pressure','load')),
    unit_of_measure text not null
);
comment on table sensor is 'Датчик на агрегате';

create table telemetry (
    sensor_id int         not null references sensor(id) on delete cascade,
    ts        timestamptz not null,
    value     numeric     not null,
    primary key (sensor_id, ts)
);
comment on table telemetry is 'Измерения телеметрии';

create table engineer (
    id        int  generated always as identity primary key,
    tab_no    text not null unique,
    full_name text not null
);
comment on table engineer is 'Исполнитель работ';

create table part (
    id              int  generated always as identity primary key,
    code            text not null unique,
    name            text not null,
    unit_of_measure text not null
);
comment on table part is 'Запчасть или расходник';

create table maintenance (
    id           int  generated always as identity primary key,
    unit_id      int  not null references unit(id) on delete cascade,
    engineer_id  int  not null references engineer(id) on delete restrict,
    performed_at timestamptz not null,
    notes        text
);
comment on table maintenance is 'Ремонт или ТО агрегата';

create table maintenance_part (
    maintenance_id int not null references maintenance(id) on delete cascade,
    part_id        int not null references part(id) on delete restrict,
    qty            int not null check (qty > 0),
    primary key (maintenance_id, part_id)
);
comment on table maintenance_part is 'Расход запчастей в ремонте';

create table event (
    id       int  generated always as identity primary key,
    unit_id  int  not null references unit(id) on delete cascade,
    ts       timestamptz not null,
    severity text not null check (severity in ('info','warning','alarm','unplanned_stop')),
    message  text not null
);
comment on table event is 'Событие или авария на агрегате';

create table document (
    id       int  generated always as identity primary key,
    unit_id  int  not null references unit(id) on delete cascade,
    doc_type text not null,
    url      text not null
);
comment on table document is 'Документ по агрегату';

-- =====================================================================
--  Тестовые данные
-- =====================================================================
insert into unit_kind (code, name) values
    ('gpa',    'Газоперекачивающий агрегат'),
    ('pump',   'Насос'),
    ('cooler', 'Холодильник');

insert into station (code, name, region) values
    ('N', 'Северная', 'Ямал'),
    ('S', 'Южная',    'Юг'),
    ('E', 'Восточная','Восток');

insert into unit (code, station_id, kind, model, commissioned) values
    ('K-1', 1, 'gpa',  'GPU-16', '2020-01-10'),
    ('K-2', 1, 'gpa',  'GPU-16', '2020-01-10'),
    ('P-1', 2, 'pump', 'NP-200', '2021-05-01');

insert into sensor (serial_no, unit_id, kind, unit_of_measure) values
    ('TE-301', 1, 'temp',      '°C'),
    ('VT-101', 1, 'vibration', 'мм/с'),
    ('TE-302', 2, 'temp',      '°C');

insert into engineer (tab_no, full_name) values
    ('T-01', 'Иванов И.И.');

insert into part (code, name, unit_of_measure) values
    ('6312', 'Подшипник 6312', 'шт');

insert into maintenance (unit_id, engineer_id, performed_at, notes) values
    (1, 1, '2025-09-02 19:00+03', 'Плановое ТО');

insert into maintenance_part (maintenance_id, part_id, qty) values
    (1, 1, 2);

insert into event (unit_id, ts, severity, message) values
    (1, '2025-09-02 14:20+03', 'unplanned_stop', 'Останов по вибрации');

insert into telemetry (sensor_id, ts, value) values
    (1, '2025-09-02 12:00+03', 65.4),
    (1, '2025-09-02 12:01+03', 65.8);
