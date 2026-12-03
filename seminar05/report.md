# Отчёт · Семинар 5–6 · Индексы и слой данных

ФИО / команда: Федюнева Анастасия Юрьевна   Группа: ИУ1-72Б

Правила: время — лучшее из 2–3 запусков; план — только ключевые строки (узел, rows, actual time, Buffers);
«почему» — 1–3 предложения со словами лекции 5 или 6.

## Часть A · Оптимизационный марафон

| Задача | До, мс | После, мс | Во сколько раз | Решение (индекс / переписанный запрос) |
|---|---|---|---|---|
| A1 | | | | |
| A2 | | | | |
| A3 | | | | |
| A4 | | | | |
| A5 | | | | |
| A6 | | | | |
| A7 | | | | |

### A1. Показания датчика за сутки
- План до (ключевые строки):
- План после:
- Почему стало быстрее:

### A2. Последние аварийные остановы
- План до:
- План после:
- Почему стало быстрее:

### A3. Последнее показание каждого датчика
- План до:
- План после:
- Почему одного индекса было мало:

### A4. Поиск по номеру в тексте
- План до:
- План после:
- Почему B-дерево здесь не помогает:

### A5. Неподтверждённые события за неделю
- План до:
- План после:
- Почему выбран такой индекс, а не другой:

### A6. Поиск без учёта регистра
- План до:
- План после:
- Почему понадобился индекс по выражению:

### A7. Почасовые средние за сутки
- B-дерево по ts: время ___ мс, размер ___
- BRIN по ts: время ___ мс, размер ___
- Можно ли ускорить в 100 раз? Почему (по плану):

### A8. Цена индексов
- Вставка 100 000 событий: без индексов ___ мс, со всеми индексами ___ мс
- Размер индексов big_event и big_telemetry: ___
- Какой индекс самый дорогой и почему:
- Какие индексы не использовались ни разу (idx_scan = 0):

### A9*. Устаревшая статистика (по желанию)
- Оценка rows и факт до ANALYZE:
- План до и после:

## Часть B · Слой данных из кода

### B1. Проблема N+1

- До: запросов 231, время 343,7 мс (без прокси) / 1667,3 мс (через slow_net.py, задержка 2 мс в каждую сторону)
- После: запросов 3, время 22,4 мс / 53,3 мс
- Контрольная сумма не изменилась: 1237 (200 заявок, 498 строк) в обоих прогонах
- Что изменили в коде: добавили `.options(selectinload(Order.lines).selectinload(Line.part))` в `orders_page` вместо ленивой загрузки по умолчанию. Число запросов перестало зависеть от числа заявок.
- Почему запчастей загружалось меньше, чем строк заявок: на 200 заявок приходится 498 строк, но уникальных `part` — 30. `selectinload` собирает все `part_code` и грузит их одним запросом `WHERE part.code IN (...)`, а не по одному на каждую строку.
- Ускорение: ×15 без прокси, ×31 через прокси. Чем больше сетевая задержка, тем дороже каждый лишний round-trip — поэтому на реальной сети N+1 катастрофичнее, чем на localhost.

### B2. Пакетная запись

| Способ | Время, мс |
|---|---|
| по одной строке с commit (1 000 строк, × 20) | 91 890 |
| executemany | 8 006 |
| execute_values | 382 |
| COPY | 102 |

- Почему `executemany` почти не быстрее записи по одной строке: `executemany` в psycopg2 — это цикл на стороне драйвера, он шлёт N отдельных `INSERT`. Транзакция одна, поэтому commit дешевле, но сетевых round-trip и парсинга SQL всё равно N. `execute_values` собирает один `INSERT ... VALUES (...), (...)` на 1000 строк → 20 запросов вместо 20 000. `COPY` идёт потоковым протоколом без парсинга SQL вообще.
- Итог: `COPY` быстрее записи «в лоб» в ~900 раз, `execute_values` — в ~240 раз.

### B3. SQL-инъекция

- Значение для `find`, показавшее чужие заявки: `K-2' or '1'='1` — при f-строке даёт `where unit_id = 'K-2' or '1'='1'`, возвращает все строки.
- Значение, удалившее строки `demo_order`: `x'; delete from demo_order; --` (для `find`) и `id; delete from demo_order; --` (для `list`).
- Как исправили:
  - `find_new_orders` — параметризованный запрос: `cur.execute("... where unit_id = %s and status = 'new' order by id", (unit,))`. Значение уходит отдельно от SQL, кавычки внутри него не ломают запрос.
  - `list_orders` — белый список столбцов: `ALLOWED_SORT_COLUMNS = {"id", "unit_id", "created_at", "status", "title"}`, всё остальное → `ValueError`. Имя столбца параметризовать через `%s` нельзя, поэтому только whitelist.
- Вывод `python seminar06/b3_injection.py check` после исправления:
ЗАЩИЩЕНО find("K-2' or '1'='1"): строк в ответе 0, в demo_order было 100, стало 100
ЗАЩИЩЕНО find("x'; delete from demo_order; --"): строк в ответе 0, в demo_order было 100, стало 100
ЗАЩИЩЕНО list('id; delete from demo_order; --'): строк в ответе 0, в demo_order было 100, стало 100, отказ: ValueError
ЗАЩИЩЕНО list('(select count(*) from pg_shadow)'): строк в ответе 0, в demo_order было 100, стало 100, отказ: ValueError
Все атаки отражены.


- Легальный вход не сломан: `find "K-2"` возвращает 13 строк, `demo_order` остаётся 100.

### B4. Пул соединений

Замеры через `slow_net.py 6543 2` (2 мс в каждую сторону), 20 потоков × 25 запросов:

| Режим | Запросов/с | Медиана, мс | 95 %, мс |
|---|---|---|---|
| подключение на каждый запрос | 224 | 87,0 | 101,6 |
| пул 2 | 96 | 21,2 | 22,6 |
| пул 5 | 250 | 19,8 | 22,7 |
| пул 10 | 496 | 19,9 | 22,7 |
| пул 20 | 938 | 20,4 | 25,2 |

- Наблюдения:
  - Медиана одного запроса с готовым соединением — ~20 мс, у `connect` — 87 мс. Разница (~67 мс) — стоимость установки соединения (TCP, аутентификация, fork бэкенда в PostgreSQL).
  - Пропускная способность пула растёт линейно: `pool N` ≈ `N / 0,02 с` = `50N` rps (2→96, 5→250, 10→496, 20→938). Пока БД не насыщена, throughput ограничен только размером пула.
  - `pool 2` хуже `connect` по rps (96 против 224): при 20 потоках и пуле 2 восемнадцать потоков ждут `Semaphore`, реально работают только два. Медиана ниже, потому что в неё не попадает ожидание в очереди.
- Какой размер пула выбрали бы и почему: 16–32 на 8-ядерном сервере. Ориентир — число ядер × 2–4, но не больше числа одновременных запросов. У меня на 20 потоках плато не достигнуто — `pool 20` даёт 938 rps и упирается в число потоков, а не в CPU. Меньше `pool 10` — очередь и падение throughput; больше `pool 20` — PostgreSQL создаёт отдельный процесс на соединение, переключение контекста съедает выигрыш.

### B5. Роли и политики защиты строк

- Что вернула проверка под `plant_app`:
  - `insert into work_order ...` — `INSERT 0 1` (успех, затем `ROLLBACK`);
  - `delete from work_order where id = 1` — `ERROR: permission denied for table work_order`.
  - Принцип минимальных привилегий: `grant select, insert, update` без `delete` и без прав на изменение схемы.
- Что вернула проверка под `dispatcher_north`:
  - `visible_orders = 11360` — только заявки своей площадки (station 1);
  - `group by unit_id` — только `K-1..K-4` (2802 + 2830 + 2928 + 2800 = 11360);
  - `insert ... 'P-1'` — `ERROR: new row violates row-level security policy` (сработал `with check`);
  - `update ... where unit_id = 'P-1'` — `UPDATE 0` (сработал `using`).
- Почему `student` видит все заявки: `student` — суперпользователь, RLS на него не действует без `force row level security`. Поэтому финальный `select count(*)` вернул 20000.

### B6. Тесты (`pytest seminar06/tests -v`)

- До исправления B1 тест `test_orders_page_has_no_n_plus_1` падал (N+1 → больше 3 запросов).
- После исправления — 3 из 3 прошли:
  - `test_schema_loaded` PASSED
  - `test_orders_page_has_no_n_plus_1` PASSED
  - `test_negative_qty_rejected` PASSED
- Время: 59,82 с (первый запуск, testcontainers поднимал отдельный postgres:17).
- `test_negative_qty_rejected` подтверждает, что `CHECK (qty > 0)` в `work_order_line` работает.

## Проект: миграция индексов

- Файл `seminar02/migrations/V3__indexes.sql`:
  - `create index if not exists telemetry_sensor_ts_idx on telemetry (sensor_id, ts desc);`
  - `create index if not exists event_unit_ts_idx on event (unit_id, ts desc);`
  - `create index if not exists maintenance_unit_performed_idx on maintenance (unit_id, performed_at desc);`
- Применено через `make migrate` (вывод: `+ V3 indexes`), проверено `\di project.*` — 21 индекс, три новых на месте.
- Обоснование: индексы под частые запросы проекта — телеметрия по датчику за период, события по агрегату, ремонты по агрегату. Композитные, с `desc` по времени, чтобы `ORDER BY ... DESC LIMIT` шёл по индексу без сортировки.

## Проект: главные запросы и планы

Три запроса под частые сценарии проекта, `EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)`.

### Запрос 1. Последние события агрегата K-1 (unit_id=1)
explain (analyze, buffers, costs off)
select id, ts, severity, message from event
where unit_id = 1 order by ts desc limit 20;

План:
Limit (actual time=0.037..0.043 rows=20 loops=1)
Buffers: shared hit=3
-> Index Scan using event_unit_ts_idx on event (actual time=0.034..0.039 rows=20 loops=1)
Index Cond: (unit_id = 1)
Execution Time: 0.102 ms

Обслуживается индексом `event_unit_ts_idx (unit_id, ts desc)`: фильтр по unit_id и обратный порядок по ts — один проход по индексу, без отдельной сортировки.

### Запрос 2. Телеметрия датчика за сутки (sensor_id=1)
explain (analyze, buffers, costs off)
select ts, value from telemetry
where sensor_id = 1
and ts >= '2025-09-02'::timestamptz
and ts < '2025-09-03'::timestamptz
order by ts;

План:
Index Scan using telemetry_pkey on telemetry (actual time=0.034..2.096 rows=10002 loops=1)
Index Cond: ((sensor_id = 1) AND (ts >= '2025-09-02') AND (ts < '2025-09-03'))
Execution Time: 2.548 ms

Обслуживается первичным ключом `telemetry_pkey (sensor_id, ts)` — отдельный индекс не нужен, B-дерево читается в обе стороны. (Ранее в V3 был дублирующий `telemetry_sensor_ts_idx`, в V4 удалён.)

### Запрос 3. Ремонты K-2 за июнь 2024 (unit_id=2, диапазон дат)
explain (analyze, buffers, costs off)
select id, performed_at, engineer_id, notes from maintenance
where unit_id = 2
and performed_at >= '2024-06-01'::timestamptz
and performed_at < '2024-07-01'::timestamptz
order by performed_at desc;

План:
ort (actual time=0.385..0.410 rows=240 loops=1)
Sort Key: performed_at DESC
Sort Method: quicksort Memory: 36kB
-> Bitmap Heap Scan on maintenance (actual time=0.097..0.178 rows=240 loops=1)
Recheck Cond: ((unit_id = 2) AND (performed_at >= ...) AND (performed_at < ...))
-> Bitmap Index Scan on maintenance_unit_performed_idx (actual time=0.072..0.072 rows=240 loops=1)
Index Cond: ((unit_id = 2) AND (performed_at >= ...) AND (performed_at < ...))
Execution Time: 0.557 ms

Обслуживается `maintenance_unit_performed_idx (unit_id, performed_at desc)`. Планировщик выбрал `Bitmap Index Scan` (240 строк), потому что пакетное чтение heap дешевле постраничных прыжков по индексу. `Sort` остался — на 240 строках quicksort в памяти дешевле, чем отдельный индекс под `(unit_id, performed_at desc)` без диапазона.
