-- ============================================================================
-- ILOŚCIOWA ANALIZA MIKROSTRUKTURY SESJI RYNKOWYCH (SQL / SQLite / PostgreSQL)
-- Baza danych: sql/sesje_rynkowe.db (266 sesji, schemat gwiazdy: fact_sesje + dim_kalendarz)
-- Autor: Mikołaj Haberka
-- ============================================================================

-- 1. INNER JOIN (Schemat gwiazdy): Porównanie dni roboczych vs weekendowych
-- Cel: Sprawdzenie różnic w zmienności absolutnej i kierunkowości między dniami
-- o wysokiej aktywności instytucjonalnej (Pon-Pt) a sesjami weekendowymi.
SELECT
    k.typ_sesji,
    COUNT(f.id_sesji) AS liczba_sesji,
    ROUND(AVG(f.zwrot_zamkniecie_ny_pct), 3) AS sredni_zwrot_ny_pct,
    ROUND(AVG(ABS(f.zwrot_zamkniecie_ny_pct)), 3) AS srednia_zmiennosc_abs_pct,
    ROUND(100.0 * SUM(CASE WHEN f.zwrot_zamkniecie_ny_pct > 0 THEN 1 ELSE 0 END)
          / COUNT(f.zwrot_zamkniecie_ny_pct), 1) AS odsetek_wzrostowych_pct
FROM fact_sesje f
INNER JOIN dim_kalendarz k
    ON f.dzien_tygodnia = k.dzien_tygodnia
WHERE f.zwrot_zamkniecie_ny_pct IS NOT NULL
GROUP BY k.typ_sesji
ORDER BY srednia_zmiennosc_abs_pct DESC;


-- 2. Agregacje warunkowe (CASE WHEN + HAVING): Reżimy interakcji z Midnight Open
-- Cel: Ocena asymetrii zysków i strat na zamknięciu NY w zależności od zachowania
-- ceny wokół poziomu otwarcia dobowego podczas sesji londyńskiej.
SELECT
    interakcja_londyn_midnight AS rezim_londyn,
    COUNT(*) AS liczba_sesji,
    ROUND(AVG(zwrot_zamkniecie_ny_pct), 3) AS sredni_zwrot_pct,
    ROUND(AVG(CASE WHEN zwrot_zamkniecie_ny_pct > 0 THEN zwrot_zamkniecie_ny_pct END), 2) AS sredni_zysk_gdy_wzrost_pct,
    ROUND(AVG(CASE WHEN zwrot_zamkniecie_ny_pct < 0 THEN zwrot_zamkniecie_ny_pct END), 2) AS srednia_strata_gdy_spadek_pct,
    ROUND(100.0 * SUM(CASE WHEN zwrot_zamkniecie_ny_pct > 0 THEN 1 ELSE 0 END) / COUNT(*), 1) AS win_rate_wzrost_pct
FROM fact_sesje
WHERE zwrot_zamkniecie_ny_pct IS NOT NULL
GROUP BY interakcja_londyn_midnight
HAVING COUNT(*) >= 15
ORDER BY sredni_zwrot_pct DESC;


-- 3. Wielowymiarowy GROUP BY: Macierz konfluencji (Impuls Londynu + Spread otwarcia NY vs UTC)
-- Cel: Identyfikacja najsilniejszych setupów łączących kierunek sesji londyńskiej
-- z położeniem otwarcia NY względem otwarcia dobowego UTC.
SELECT
    CASE
        WHEN kierunek_londyn_skala >= 1 THEN '1. Impuls wzrostowy Londyn (>= +1)'
        WHEN kierunek_londyn_skala <= -1 THEN '2. Impuls spadkowy Londyn (<= -1)'
        ELSE '3. Konsolidacja Londyn (0)'
    END AS profil_londynu,
    CASE
        WHEN otwarcie_ny_vs_utc_pct > 0 THEN 'Otwarcie NY POWYŻEJ UTC'
        WHEN otwarcie_ny_vs_utc_pct < 0 THEN 'Otwarcie NY PONIŻEJ UTC'
        ELSE 'Otwarcie NY RÓWNO z UTC'
    END AS pozycja_otwarcia_ny,
    COUNT(*) AS liczba_sesji,
    ROUND(AVG(zwrot_zamkniecie_ny_pct), 3) AS sredni_zwrot_ny_pct,
    ROUND(100.0 * SUM(CASE WHEN zwrot_zamkniecie_ny_pct > 0 THEN 1 ELSE 0 END) / COUNT(*), 1) AS odsetek_wzrostowych_pct
FROM fact_sesje
WHERE zwrot_zamkniecie_ny_pct IS NOT NULL
  AND otwarcie_ny_vs_utc_pct IS NOT NULL
GROUP BY profil_londynu, pozycja_otwarcia_ny
HAVING COUNT(*) >= 10
ORDER BY profil_londynu, sredni_zwrot_ny_pct DESC;


-- 4. Funkcja okna LAG() + CTE: Efekt przeniesienia między dniami (Mean Reversion vs Momentum)
-- Cel: Zbadanie, jak zachowuje się rynek kolejnego dnia po sesjach o ekstremalnym
-- ruchu dziennym (>= +2.0% lub <= -2.0%).
WITH poprzednia_sesja AS (
    SELECT
        id_sesji,
        data_sesji,
        zwrot_zamkniecie_ny_pct,
        LAG(zwrot_zamkniecie_ny_pct, 1) OVER (ORDER BY data_sesji) AS zwrot_wczoraj_pct
    FROM fact_sesje
    WHERE zwrot_zamkniecie_ny_pct IS NOT NULL
)
SELECT
    CASE
        WHEN zwrot_wczoraj_pct >= 2.0 THEN '1. Po silnym wzroście wczoraj (>= +2.0%)'
        WHEN zwrot_wczoraj_pct <= -2.0 THEN '2. Po silnym spadku wczoraj (<= -2.0%)'
        ELSE '3. Po sesji o umiarkowanej zmienności (-2% do +2%)'
    END AS rezym_dnia_poprzedniego,
    COUNT(*) AS liczba_sesji,
    ROUND(AVG(zwrot_zamkniecie_ny_pct), 3) AS sredni_zwrot_dzis_pct,
    ROUND(100.0 * SUM(CASE WHEN zwrot_zamkniecie_ny_pct > 0 THEN 1 ELSE 0 END) / COUNT(*), 1) AS odsetek_wzrostowych_dzis_pct
FROM poprzednia_sesja
WHERE zwrot_wczoraj_pct IS NOT NULL
GROUP BY rezym_dnia_poprzedniego
ORDER BY rezym_dnia_poprzedniego;


-- 5. Funkcja okna kroczącego (AVG OVER ROWS BETWEEN): Stabilność reżimu ODRZUCENIE_GORA
-- Cel: Monitorowanie 20-sesyjnej średniej kroczącej zwrotów dla sygnału ODRZUCENIE_GORA
-- w celu wykrycia okresów pogorszenia lub poprawy efektywności setupu.
WITH kroczaca AS (
    SELECT
        data_sesji,
        interakcja_londyn_midnight,
        zwrot_zamkniecie_ny_pct,
        ROW_NUMBER() OVER (ORDER BY data_sesji) AS nr_sygnalu,
        ROUND(AVG(zwrot_zamkniecie_ny_pct) OVER (
            ORDER BY data_sesji
            ROWS BETWEEN 19 PRECEDING AND CURRENT ROW
        ), 3) AS kroczacy_sredni_zwrot_20_sesji
    FROM fact_sesje
    WHERE interakcja_londyn_midnight = 'ODRZUCENIE_GORA'
      AND zwrot_zamkniecie_ny_pct IS NOT NULL
)
SELECT
    nr_sygnalu,
    data_sesji,
    zwrot_zamkniecie_ny_pct,
    kroczacy_sredni_zwrot_20_sesji
FROM kroczaca
WHERE nr_sygnalu IN (10, 20, 30, 40, 49);


-- 6. Funkcja okna RANK() OVER (PARTITION BY): Top 2 najbardziej zmienne sesje w każdym dniu tygodnia
-- Cel: Wyłonienie ekstremalnych odchyleń dla każdego dnia tygodnia wraz z kontekstem sesyjnym.
WITH ranking_dni AS (
    SELECT
        dzien_tygodnia,
        data_sesji,
        kierunek_londyn,
        interakcja_londyn_midnight,
        zwrot_zamkniecie_ny_pct,
        RANK() OVER (
            PARTITION BY dzien_tygodnia
            ORDER BY ABS(zwrot_zamkniecie_ny_pct) DESC
        ) AS pozycja_zmiennosci
    FROM fact_sesje
    WHERE zwrot_zamkniecie_ny_pct IS NOT NULL
)
SELECT
    dzien_tygodnia,
    pozycja_zmiennosci,
    data_sesji,
    kierunek_londyn,
    interakcja_londyn_midnight,
    zwrot_zamkniecie_ny_pct
FROM ranking_dni
WHERE pozycja_zmiennosci <= 2
ORDER BY dzien_tygodnia, pozycja_zmiennosci;
