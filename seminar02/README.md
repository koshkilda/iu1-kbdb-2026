# Семинар 2 · Схема нашего проекта

## Команда и предметная область

- Команда: Емельянов Антон, Мухамедзянов Амир, Федюнева Анастасия
- Объект: компрессорная станция (промышленный объект)

## Сущности (часть 1)

| Сущность | Естественный ключ | Атрибуты | Примечание |
|---|---|---|---|
| station | code | name, region | площадка |
| unit_kind | code | name | справочник типов агрегатов |
| unit | code | station_id, kind, model, commissioned | агрегат |
| sensor | serial_no | unit_id, kind, unit_of_measure | датчик на агрегате |
| telemetry | (sensor_id, ts) | value | измерения |
| event | — | unit_id, ts, severity, message | события и аварии |
| engineer | tab_no | full_name | исполнитель работ |
| maintenance | — | unit_id, engineer_id, performed_at, notes | ремонт / ТО |
| part | code | name, unit_of_measure | запчасть |
| maintenance_part | (maintenance_id, part_id) | qty | расход запчастей |
| document | — | unit_id, doc_type, url | документ по агрегату |

## Связи

| A — B | Кардинальность | Обязательна? | Атрибуты связи |
|---|---|---|---|
| station — unit | 1:N | да, со стороны unit | — |
| unit_kind — unit | 1:N | да | — |
| unit — sensor | 1:N | да | — |
| sensor — telemetry | 1:N | да | — |
| unit — event | 1:N | да | — |
| unit — maintenance | 1:N | да | — |
| engineer — maintenance | 1:N | да | — |
| maintenance — part | M:N через maintenance_part | да | qty |
| unit — document | 1:N | да | — |

## Что меняется во времени

- Размещение агрегата по площадкам — история (valid_from / valid_to), реализуем в V2.
- Калибровка датчика — отдельная таблица истории (в следующих миграциях).
- Пороги срабатывания — отдельная таблица с версиями (в следующих миграциях).

## Диаграмма «сущность — связь» (часть 2)

```mermaid
erDiagram
    station ||--o{ unit : "размещает"
    unit_kind ||--o{ unit : "тип"
    unit ||--o{ sensor : "несёт"
    sensor ||--o{ telemetry : "измеряет"
    unit ||--o{ event : "порождает"
    unit ||--o{ maintenance : "обслуживается"
    engineer ||--o{ maintenance : "выполняет"
    maintenance }o--o{ part : "расходует"
    unit ||--o{ document : "описан"
```

## Атрибуты сущностей

### station
- `id` — суррогатный PK
- `code` — естественный ключ (N, S, E)
- `name` — название площадки
- `region` — регион

### unit
- `id` — PK
- `code` — естественный ключ (K-1, P-1)
- `station_id` — FK на station (текущая площадка)
- `kind` — FK на unit_kind (gpa, pump, cooler)
- `model` — модель
- `commissioned` — дата ввода
- `created_at` — время создания записи

### sensor
- `id` — PK
- `serial_no` — естественный ключ (TE-301)
- `unit_id` — FK на unit
- `kind` — CHECK (temp, vibration, pressure, load)
- `unit_of_measure` — единица измерения

### telemetry
- `sensor_id` — FK на sensor, часть составного PK
- `ts` — момент измерения, часть составного PK
- `value` — числовое значение (numeric)

### event
- `id` — PK
- `unit_id` — FK на unit
- `ts` — время события
- `severity` — CHECK (info, warning, alarm, unplanned_stop)
- `message` — текст

### maintenance
- `id` — PK
- `unit_id` — FK на unit
- `engineer_id` — FK на engineer
- `performed_at` — время выполнения
- `notes` — примечания

### engineer
- `id` — PK
- `tab_no` — табельный номер (естественный ключ)
- `full_name` — ФИО

### part
- `id` — PK
- `code` — код запчасти (естественный ключ)
- `name` — название
- `unit_of_measure` — единица

### maintenance_part
- `maintenance_id` — FK на maintenance, часть PK
- `part_id` — FK на part, часть PK
- `qty` — количество (numeric)

### document
- `id` — PK
- `unit_id` — FK на unit
- `doc_type` — CHECK (manual, certificate, drawing, report, other)
- `url` — ссылка

### unit_placement
- `unit_id` — FK на unit, часть PK
- `station_id` — FK на station
- `valid_from` — начало интервала, часть PK
- `valid_to` — конец интервала (null = по сей день) 
