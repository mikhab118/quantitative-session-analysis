"""
Ilościowa analiza mikrostruktury sesji oraz walidacja krocząca (Walk-Forward)
Autor: Mikołaj Haberka
"""

from pathlib import Path
import pandas as pd
from sklearn.model_selection import TimeSeriesSplit
from sklearn.ensemble import RandomForestClassifier
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score


def wczytaj_dane_sesji(sciezka: str | Path) -> pd.DataFrame:
    """Wczytuje ustandaryzowany zbiór danych o mikrostrukturze sesji."""
    df = pd.read_csv(sciezka)
    df = df.dropna(subset=["zwrot_zamkniecie_ny_pct", "otwarcie_ny_vs_utc_pct"]).copy()
    return df


def oblicz_statystyki_poziomow(df: pd.DataFrame) -> pd.DataFrame:
    """Agreguje statystyki zwrotów względem interakcji z poziomem Midnight Open w Londynie."""
    podsumowanie = (
        df.groupby("interakcja_londyn_midnight")["zwrot_zamkniecie_ny_pct"]
        .agg(
            liczba_sesji="count",
            sredni_zwrot_pct="mean",
            mediana_zwrotu_pct="median",
            odchylenie_std_pct="std",
            odsetek_wzrostowych_pct=lambda s: (s > 0).mean() * 100,
        )
        .round(3)
    )
    return podsumowanie


def uruchom_walidacje_walk_forward(df: pd.DataFrame, n_splits: int = 5) -> pd.DataFrame:
    """
    Ocenia trafność kierunkową poza próbą (out-of-sample) z użyciem rozszerzającego się
    okna czasowego TimeSeriesSplit, eliminując wyciek danych z przyszłości (data leakage).
    """
    model_df = df[df["zwrot_zamkniecie_ny_pct"] != 0].copy()
    model_df["cel_wzrost"] = (model_df["zwrot_zamkniecie_ny_pct"] > 0).astype(int)

    cechy = [
        "kierunek_azja_skala",
        "kierunek_londyn_skala",
        "kierunek_odchylenie_poczatkowe_skala",
        "otwarcie_ny_vs_utc_pct",
        "interakcja_azja_midnight",
        "interakcja_londyn_midnight",
        "interakcja_azja_tydzien",
        "interakcja_londyn_tydzien",
    ]

    X = pd.get_dummies(model_df[cechy], drop_first=False)
    y = model_df["cel_wzrost"].values

    tscv = TimeSeriesSplit(n_splits=n_splits)
    wyniki = []

    for okno, (train_idx, test_idx) in enumerate(tscv.split(X), start=1):
        X_train, X_test = X.iloc[train_idx], X.iloc[test_idx]
        y_train, y_test = y[train_idx], y[test_idx]

        rf_model = RandomForestClassifier(
            n_estimators=150, max_depth=4, random_state=42
        )
        rf_model.fit(X_train, y_train)
        rf_acc = accuracy_score(y_test, rf_model.predict(X_test))

        lr_model = LogisticRegression(max_iter=1000)
        lr_model.fit(X_train, y_train)
        lr_acc = accuracy_score(y_test, lr_model.predict(X_test))

        baseline_acc = max(y_test.mean(), 1.0 - y_test.mean())

        wyniki.append(
            {
                "okno": okno,
                "zbior_treningowy": len(train_idx),
                "zbior_testowy": len(test_idx),
                "baseline_trafnosc": round(baseline_acc, 4),
                "random_forest_trafnosc": round(rf_acc, 4),
                "regresja_logistyczna_trafnosc": round(lr_acc, 4),
            }
        )

    return pd.DataFrame(wyniki)


def main() -> None:
    katalog_bazowy = Path(__file__).resolve().parent.parent
    sciezka_danych = katalog_bazowy / "dane" / "probka_mikrostruktura_sesji.csv"

    df = wczytaj_dane_sesji(sciezka_danych)
    print(f"Wczytano {len(df)} poprawnych sesji.\n")

    print("--- Statystyki interakcji z poziomem otwarcia (Londyn) ---")
    print(oblicz_statystyki_poziomow(df))
    print()

    print("--- Walidacja krocząca Out-of-Sample (Walk-Forward) ---")
    wyniki_wf = uruchom_walidacje_walk_forward(df, n_splits=5)
    print(wyniki_wf.to_string(index=False))


if __name__ == "__main__":
    main()
