# Ilościowa analiza mikrostruktury sesji (Excel + SQL + Python)

![Python](https://img.shields.io/badge/Python-3.10%2B-blue)
![SQL](https://img.shields.io/badge/SQL-CTE%20%7C%20Window%20Functions%20%7C%20JOIN-purple)
![Excel](https://img.shields.io/badge/MS%20Excel-AVERAGEIFS%20%7C%20COUNTIFS-green)
![Walidacja](https://img.shields.io/badge/Walidacja-TimeSeriesSplit-orange)

## Opis projektu
Repozytorium prezentuje kompletny, wielowarstwowy projekt analityczny badający śróddzienną mikrostrukturę rynku, kontynuację impetu pomiędzy sesjami handlowymi oraz reakcje ceny wokół kluczowych poziomów referencyjnych (**otwarcie dobowe UTC Midnight Open** oraz **otwarcie tygodniowe Monday Open**).

Projekt bazuje na autorskim zbiorze **266 kolejnych sesji** (zebranych od stycznia 2026 do września 2026) i wykorzystuje trzy kluczowe narzędzia analityczne:
1. **MS Excel (`model_excel/model_ilosciowy_sesji_266.xlsx`):** Pełny skorowidz z bazą 266 sesji, dynamicznymi formułami (`AVERAGEIFS`, `COUNTIFS`, `STDEV.S`) oraz wbudowanym wykresem.
2. **SQL (`sql/analiza_mikrostruktury_sesji.sql` + `sql/sesje_rynkowe.db`):** Relacyjna baza danych w schemacie gwiazdy (`fact_sesje` + `dim_kalendarz`) wraz z zestawem zapytań analitycznych (`INNER JOIN`, `CTE`, `CASE WHEN`, funkcje okna `LAG()`, `RANK()`, średnie kroczące `AVG() OVER`).
3. **Python (`src/analiza_sesji.py` + `src/uruchom_analize_sql.py`):** Automatyczny pipeline czyszczenia danych, walidacji kroczącej modeli ML poza próbą (*Walk-Forward `TimeSeriesSplit`*) oraz raportowania SQL.

---

## Struktura repozytorium
```text
quantitative-session-analysis/
├── dane/
│   └── baza_sesji_pelna_266.csv                  # Pełny oczyszczony zbiór 266 sesji
├── model_excel/
│   └── model_ilosciowy_sesji_266.xlsx            # Skorowidz Excel z pełną bazą, formułami i wykresem
├── sql/
│   ├── analiza_mikrostruktury_sesji.sql          # 6 zapytań analitycznych (JOIN, CTE, Window Functions)
│   └── sesje_rynkowe.db                          # Gotowa baza SQLite (fact_sesje + dim_kalendarz)
├── src/
│   ├── analiza_sesji.py                          # Pipeline statystyczny i walidacja ML TimeSeriesSplit
│   └── uruchom_analize_sql.py                    # Skrypt wykonujący raporty SQL na bazie SQLite
├── wykresy/
│   ├── rozklad_zwrotow_sesji.png                 # Rozkład zwrotów oraz sezonowość dni tygodnia
│   ├── wplyw_poziomow_referencyjnych.png         # Wpływ interakcji z poziomami i impetu Londynu
│   ├── analiza_sql_konfluencja.png               # Macierz konfluencji SQL oraz zmienność dni roboczych
│   └── walidacja_walk_forward.png                # Wyniki 5-częściowej walidacji TimeSeriesSplit
├── requirements.txt                              # Wymagane biblioteki Pythona
└── README.md                                     # Dokumentacja projektu
```

---

## Kluczowe wyniki analizy (pełny zbiór 266 sesji)

### 1. Analiza relacyjna SQL: Konfluencja sygnałów oraz zmienność dni tygodnia
* **Macierz konfluencji (`GROUP BY` + `CASE WHEN`):** Połączenie kierunku sesji londyńskiej z położeniem otwarcia NY względem otwarcia dobowego UTC wyraźnie rozdziela rozkład wyników:
  * **Londyn WZROST (`>= +1`) + Otwarcie NY POWYŻEJ UTC (`n = 42`):** średni zwrot zamknięcia NY wynosi **`+1,50%`**, a aż **`83,3%`** sesji kończy się na plusie.
  * **Londyn SPADEK (`<= -1`) + Otwarcie NY PONIŻEJ UTC (`n = 44`):** średni zwrot zamknięcia NY spada do **`-0,90%`**, a jedynie **`22,7%`** sesji zamyka się powyżej otwarcia.
* **Schemat gwiazdy (`INNER JOIN fact_sesje` z `dim_kalendarz`):** Średnia zmienność absolutna w dniach roboczych (`Pon–Pt`, `n = 188`) wynosi **`1,73%`**, wobec **`1,24%`** podczas sesji weekendowych (`Sob–Ndz`, `n = 76`).
* **Funkcja okna `LAG()` (efekt przeniesienia między dniami):** Po sesjach o silnym wzroście (`>= +2,0%`, `n = 36`) kolejna sesja wykazuje lekki powrót do średniej (średni zwrot **`-0,14%`**, `41,7%` sesji wzrostowych).

![Analiza SQL Konfluencja](wykresy/analiza_sql_konfluencja.png)

### 2. Reżimy interakcji z poziomem Midnight Open oraz impet sesji londyńskiej
* **Odrzucenie od góry (`ODRZUCENIE_GORA`, `n = 49`):** Gdy podczas sesji londyńskiej cena przetestowała poziom otwarcia od góry i wróciła ponad niego, średni zwrot zamknięcia NY wyniósł **`+0,89%`** (`63,3%` sesji wzrostowych; średni zysk w sesjach wzrostowych `+1,94%` przy średniej stracie `-0,99%`).
* **Odrzucenie od dołu (`ODRZUCENIE_DOL`, `n = 41`):** Podejście od dołu i odrzucenie pod poziom skutkowało średnim zwrotem **`-0,77%`** (`29,3%` sesji wzrostowych).

![Wpływ poziomów referencyjnych](wykresy/wplyw_poziomow_referencyjnych.png)

### 3. Rozkład zwrotów oraz sezonowość dni tygodnia
Dla 264 kompletnych sesji dzienne zwroty względem otwarcia NY skupiają się wokół zera (średnia `+0,01%`, mediana `0,00%`) przy odchyleniu standardowym `2,27%`. Najwyższą dodatnią średnią wykazują poniedziałki (`+0,49%`), natomiast środek tygodnia (wtorek–czwartek) cechuje się ujemną średnią stopą zwrotu.

![Rozkład zwrotów sesji](wykresy/rozklad_zwrotow_sesji.png)

### 4. Walidacja krocząca Out-of-Sample (Walk-Forward `TimeSeriesSplit`)
Zamiast losowego podziału danych (`KFold`), który w szeregach czasowych powoduje wyciek informacji z przyszłości, zastosowano **5-częściową walidację z rozszerzającym się oknem czasowym (`TimeSeriesSplit`)** wyłącznie na zmiennych znanych przed zamknięciem sesji NY:
* **Regresja logistyczna:** Osiągnęła średnio **`69,0%` trafności kierunkowej poza próbą** we wszystkich 5 oknach czasowych (rosnąc do **`78,6%`** w 5. oknie przy 213 sesjach treningowych).
* **Random Forest (`max_depth=4`):** Osiągnął średnio **`61,0%` trafności kierunkowej poza próbą**, przewyższając model bazowy.

![Walidacja Walk-Forward](wykresy/walidacja_walk_forward.png)

---

## Uruchomienie lokalne
```bash
git clone https://github.com/mikhab118/quantitative-session-analysis.git
cd quantitative-session-analysis
pip install -r requirements.txt

# 1. Uruchomienie analizy statystycznej i walidacji ML
python src/analiza_sesji.py

# 2. Uruchomienie raportów SQL na bazie SQLite
python src/uruchom_analize_sql.py
```
