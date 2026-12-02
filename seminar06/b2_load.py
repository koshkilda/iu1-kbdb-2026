"""Задача B2. Пакетная запись.

Сборщик телеметрии записывает 20 000 показаний. Четыре способа — сравните время.
Запуск:  python seminar06/b2_load.py
Реализуйте функции by_execute_values и by_copy (сейчас в них NotImplementedError).
"""
import io
import time
from datetime import datetime, timedelta, timezone

from psycopg2.extras import execute_values

from db import connect

N = 20_000
START = datetime(2026, 10, 1, tzinfo=timezone(timedelta(hours=3)))
ROWS = [(START + timedelta(seconds=i // 18), i % 18 + 1, round(50 + (i % 100) / 10, 3)) for i in range(N)]


def by_one_with_commit(conn, rows):
    """Как пишут «в лоб»: каждая строка — отдельная транзакция."""
    cur = conn.cursor()
    for r in rows:
        cur.execute("insert into load_test (ts, sensor_id, value) values (%s, %s, %s)", r)
        conn.commit()


def by_executemany(conn, rows):
    """Один вызов, одна транзакция. Но сколько обращений к серверу?"""
    cur = conn.cursor()
    cur.executemany("insert into load_test (ts, sensor_id, value) values (%s, %s, %s)", rows)
    conn.commit()


def by_execute_values(conn, rows):
    """psycopg2.extras.execute_values — по 1000 строк в одном insert."""
    cur = conn.cursor()
    execute_values(
        cur,
        "insert into load_test (ts, sensor_id, value) values %s",
        rows,
        page_size=1000,
    )
    conn.commit()


def by_copy(conn, rows):
    """COPY load_test (ts, sensor_id, value) FROM STDIN через copy_expert."""
    cur = conn.cursor()
    buf = io.StringIO()
    for ts, sensor_id, value in rows:
        buf.write(f"{ts.isoformat()}\t{sensor_id}\t{value}\n")
    buf.seek(0)
    cur.copy_expert(
        "copy load_test (ts, sensor_id, value) from stdin",
        buf,
    )
    conn.commit()

def main():
    conn = connect()
    cur = conn.cursor()
    cur.execute("drop table if exists load_test;"
                "create table load_test (ts timestamptz not null, sensor_id int not null, value numeric(10,3) not null)")
    conn.commit()
    methods = [
        ("по одной строке с commit (1 000 строк, × 20)", by_one_with_commit, ROWS[:1000], 20),
        ("executemany", by_executemany, ROWS, 1),
        ("execute_values", by_execute_values, ROWS, 1),
        ("COPY", by_copy, ROWS, 1),
    ]
    for name, fn, rows, scale in methods:
        cur.execute("truncate load_test")
        conn.commit()
        t = time.perf_counter()
        try:
            fn(conn, rows)
        except NotImplementedError:
            conn.rollback()
            print(f"{name:48s} не реализовано")
            continue
        ms = (time.perf_counter() - t) * 1000 * scale
        cur.execute("select count(*) from load_test")
        n = cur.fetchone()[0]
        conn.commit()
        print(f"{name:48s} {ms:9.0f} мс   строк в таблице: {n}")
    cur.execute("drop table load_test")
    conn.commit()
    conn.close()


if __name__ == "__main__":
    main()
