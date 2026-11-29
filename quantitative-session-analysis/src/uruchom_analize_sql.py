"""
Skrypt uruchamiający raporty analityczne SQL na bazie SQLite (sql/sesje_rynkowe.db)
Autor: Mikołaj Haberka
"""

from pathlib import Path
import sqlite3
import pandas as pd


def main() -> None:
    katalog_bazowy = Path(__file__).resolve().parent.parent
    sciezka_db = katalog_bazowy / "sql" / "sesje_rynkowe.db"
    sciezka_sql = katalog_bazowy / "sql" / "analiza_mikrostruktury_sesji.sql"

    sql_text = sciezka_sql.read_text(encoding="utf-8")
    zapytania = [q.strip() for q in sql_text.split(";") if q.strip()]

    conn = sqlite3.connect(sciezka_db)
    try:
        for idx, query in enumerate(zapytania, start=1):
            naglowek = [line for line in query.splitlines() if line.startswith("--")][0]
            print(f"\n==================== ZAPYTANIE {idx} ====================")
            print(naglowek)
            df_res = pd.read_sql_query(query, conn)
            print(df_res.to_string(index=False))
    finally:
        conn.close()


if __name__ == "__main__":
    main()
