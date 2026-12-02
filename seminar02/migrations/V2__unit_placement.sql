-- V2 — история размещения агрегатов по площадкам
set search_path = project;

create table unit_placement (
    unit_id    int  not null references unit(id) on delete cascade,
    station_id int  not null references station(id) on delete restrict,
    valid_from timestamptz not null,
    valid_to   timestamptz,
    primary key (unit_id, valid_from),
    check (valid_to is null or valid_to > valid_from)
);
comment on table unit_placement is 'История размещения агрегата по площадкам';
