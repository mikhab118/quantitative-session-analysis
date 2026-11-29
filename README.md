# Ilościowa analiza mikrostruktury sesji oraz walidacja krocząca (Walk-Forward)

![Python](https://img.shields.io/badge/Python-3.10%2B-blue)
![Excel](https://img.shields.io/badge/MS%20Excel-Modelowanie%20statystyczne-green)
![Walidacja](https://img.shields.io/badge/Walidacja-TimeSeriesSplit-orange)

## Opis projektu
Repozytorium prezentuje empiryczny model ilościowy służący do badania śróddziennej mikrostruktury rynku, kontynuacji impetu pomiędzy sesjami handlowymi oraz reakcji ceny wokół kluczowych poziomów referencyjnych (**otwarcie dobowe UTC Midnight Open** oraz **otwarcie tygodniowe Monday Open**).

Projekt powstał w oparciu o autorską bazę **266 kolejnych sesji** (zebranych od stycznia 2026 do września 2026) i łączy ustrukturyzowaną agregację danych w **MS Excel** z automatyczną analizą statystyczną oraz walidacją modeli uczenia maszynowego poza próbą (*out-of-sample*) w **Pythonie**.

---

## Główne pytania badawcze
1. **Kontynuacja impetu sesyjnego:** W jakim stopniu kierunek i siła ruchu podczas sesji azjatyckiej oraz londyńskiej wpływają na zamknięcie doby względem otwarcia sesji nowojorskiej (NY)?
2. **Mikrostruktura poziomów referencyjnych:** Jak konkretne reakcje ceny na poziomach otwarcia (odrzucenie po dotknięciu od góry/dołu vs. trwałe przebicie poziomu) zmieniają rozkład zwrotów na koniec dnia?
3. **Odporność modeli poza próbą:** Czy zmienne znane przed zamknięciem sesji NY utrzymują zdolność predykcyjną w rygorystycznej, chronologicznej walidacji **Walk-Forward** bez wycieku informacji z przyszłości (*data leakage*)?

---

## Struktura repozytorium
```text
quantitative-session-analysis/
├── dane/
│   └── probka_mikrostruktura_sesji.csv       # Zanonimizowana próbka 75 sesji
├── model_excel/
│   └── podsumowanie_ilosciowe_sesji.xlsx     # Arkusz Excel z formułami, statystykami i wykresem
├── wykresy/
│   ├── rozklad_zwrotow_sesji.png             # Histogram zwrotów oraz sezonowość dni tygodnia
│   ├── wplyw_poziomow_referencyjnych.png     # Wpływ interakcji z poziomami i impetu Londynu
│   └── walidacja_walk_forward.png            # Wyniki 5-częściowej walidacji TimeSeriesSplit
├── src/
│   └── analiza_sesji.py                      # Skrypt w Pythonie do analizy i walidacji modeli
├── requirements.txt                          # Wymagane biblioteki Pythona
└── README.md                                 # Dokumentacja projektu
```

---

## Metodologia i inżynieria cech
Aby zachować rygor metodologiczny i całkowicie wyeliminować błąd patrzenia w przyszłość (*look-ahead bias*), do zestawu zmiennych objaśniających trafiły wyłącznie informacje dostępne **przed zamknięciem sesji nowojorskiej**:

* **Skala impetu sesyjnego (`-4` do `+4`):** Uporządkowane kodowanie siły ruchu kierunkowego dla sesji azjatyckiej (`kierunek_azja_skala`), londyńskiej (`kierunek_londyn_skala`) oraz początkowego odchylenia zakresu (`kierunek_odchylenie_poczatkowe_skala`).
* **Spread otwarcia (`otwarcie_ny_vs_utc_pct`):** Procentowa różnica pomiędzy poziomem otwarcia sesji NY a poziomem otwarcia dobowego UTC (`00:00`).
* **Reżimy interakcji z poziomami referencyjnymi:** Klasyfikacja zachowania ceny wokół poziomów *Midnight Open* oraz *Weekly Open*:
  * `ODRZUCENIE_GORA` — zejście ceny z góry do poziomu i odrzucenie z powrotem nad poziom.
  * `ODRZUCENIE_DOL` — podejście ceny od dołu do poziomu i odrzucenie z powrotem pod poziom.
  * `PRZEBICIE_GORA` / `PRZEBICIE_DOL` — trwałe wybicie odpowiednio powyżej lub poniżej poziomu referencyjnego.
  * `BRAK` — brak bezpośredniej interakcji z poziomem w badanym oknie czasowym.

---

## Wyniki analizy (pełny zbiór 266 sesji)

### 1. Rozkład zwrotów oraz sezonowość dni tygodnia
Dla 264 kompletnych sesji dzienne zwroty względem otwarcia NY skupiają się wokół zera (średnia `+0,01%`, mediana `0,00%`) przy wysokim rozproszeniu (`odchylenie std = 2,27%`, zakres od `-8,35%` do `+9,10%`). Najwyższą dodatnią średnią wykazują poniedziałki (`+0,49%`), natomiast środek tygodnia (wtorek–czwartek) charakteryzuje się ujemną średnią stopą zwrotu.

![Rozkład zwrotów sesji](wykresy/rozklad_zwrotow_sesji.png)

### 2. Wpływ interakcji z poziomami oraz impetu sesji londyńskiej
* **Reakcje na poziom Midnight Open w Londynie:** Gdy podczas sesji londyńskiej cena przetestowała poziom od góry i wróciła ponad niego (`ODRZUCENIE_GORA`, `n = 49`), średni zwrot na zamknięciu NY wyniósł **`+0,89%`** (`63,3%` sesji wzrostowych). Z kolei przy podejściu od dołu i odrzuceniu pod poziom (`ODRZUCENIE_DOL`, `n = 41`) średni zwrot spadł do **`-0,77%`** (`29,3%` sesji wzrostowych).
* **Siła impetu sesji londyńskiej:** Silny impuls spadkowy w Londynie (`skala = -2`, `n = 42`) poprzedzał średni zwrot zamknięcia NY na poziomie **`-1,41%`** (`21,4%` sesji wzrostowych), podczas gdy silny impuls wzrostowy (`skala = +3`, `n = 9`) wiązał się ze średnim zwrotem **`+3,84%`** (`88,9%` sesji wzrostowych).

![Wpływ poziomów referencyjnych](wykresy/wplyw_poziomow_referencyjnych.png)

### 3. Walidacja krocząca Out-of-Sample (Walk-Forward)
Standardowa losowa walidacja krzyżowa (`KFold`) prowadzi w szeregach czasowych do wycieku danych z przyszłości. Zamiast niej zastosowano **5-częściową walidację z rozszerzającym się oknem czasowym (`TimeSeriesSplit`)**:
* **Regresja logistyczna:** Osiągnęła średnio **`69,0%` trafności kierunkowej poza próbą** we wszystkich 5 oknach czasowych (rosnąc do **`78,6%`** w 5. oknie przy próbie treningowej obejmującej 213 sesji).
* **Random Forest (`max_depth=4`):** Osiągnął średnio **`61,0%` trafności kierunkowej poza próbą**, przewyższając model bazowy oparty na klasie dominującej.

![Walidacja Walk-Forward](wykresy/walidacja_walk_forward.png)

---

## Uruchomienie lokalne
```bash
git clone https://github.com/mikhab118/quantitative-session-analysis.git
cd quantitative-session-analysis
pip install -r requirements.txt
python src/analiza_sesji.py
```
