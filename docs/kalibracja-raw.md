# Kalibracja wyglądu RAW pod JPEG z aparatu

Cel: żeby wywołanie ARW w Photo Sift wyglądało jak JPEG z Sony A7 III, a nie jak domyślny wygląd Apple (`CIRAWFilter`). Status: plan, nic jeszcze nie jest zaimplementowane.

## Co przygotować

Potrzebne jest 30–50 par RAW+JPEG (ten sam `DSC0xxxx` w obu formatach), zrobionych w takich ustawieniach:

| Ustawienie w aparacie | Wartość | Dlaczego |
|---|---|---|
| Format pliku | RAW & JPEG | JPEG jest wzorcem, do którego dopasowujemy RAW |
| Jakość JPEG | Extra fine | Mniej artefaktów kompresji w kolorach |
| Przestrzeń barw | sRGB | Jedna znana przestrzeń docelowa |
| Creative Style | Standard (jeden styl na cały zestaw) | Każdy styl wymaga osobnej kalibracji i osobnego zestawu zdjęć |
| DRO / Auto HDR | Wyłączone | DRO zmienia cienie lokalnie i inaczej na każdym zdjęciu, więc psuje dopasowanie |
| Balans bieli | Dowolny | Render RAW użyje balansu „as shot”, więc oba pliki go dzielą |

Zdjęcia mają pokrywać możliwie dużo kolorów i warunków:

- skóra, najlepiej kilka różnych karnacji,
- zieleń: liście, trawa,
- niebo: błękit, zachód słońca,
- sztuczne światło: żarówki, LED, światło mieszane,
- nasycone przedmioty: kwiaty, ubrania, szyldy,
- sceny ciemne i bardzo jasne, w tym prześwietlone fragmenty.

Do zestawu nadają się też pary JPG+ARW ze starszych sesji, jeśli spełniają warunki z tabeli. Zdjęcia wrzuć do jednego folderu poza repo i podaj ścieżkę.

## Jak przebiega kalibracja (automatycznie)

1. Każdy ARW jest dekodowany przez `CIRAWFilter` ze stałymi ustawieniami: balans „as shot”, `boostAmount` = 0, bez `localToneMap`.
2. Render RAW i JPEG są zmniejszane do około 500 px. To usuwa różnice w odszumianiu, wyostrzaniu i korekcji dystorsji. Brzegi kadru i prześwietlone piksele są odrzucane.
3. Z par pikseli (kolor z RAW → kolor z JPEG) dopasowywana jest najpierw krzywa tonalna, a potem LUT 3D (np. 33×33×33), który koryguje to, co zostało.
4. Część zdjęć jest odkładana do testu. Na nich liczony jest błąd ΔE2000. Średnia poniżej około 2 jest praktycznie niewidoczna dla oka.
5. Wynik to plik `.cube` z LUT-em, osobny dla każdego Creative Style. Aplikacja nakłada go na wywołanie RAW (`CIColorCubeWithColorSpace`), w tej samej kolejności, w jakiej był dopasowany.

Nie trzeba oceniać kolorów na oko. Liczba ΔE mówi, czy kalibracja jest dobra, a oglądanie jest tylko końcowym sprawdzeniem.

Kalibracja nie odtworzy DRO ani odszumiania z aparatu, bo działają lokalnie. Obejmuje kolor i tonację, czyli większość różnicy.

## Pojęcia

- **Wywołanie RAW, krok po kroku:** odjęcie poziomu czerni i balans bieli → demozaikowanie (z mozaiki Bayera do pełnego RGB) → macierz kolorów 3×3 (kolory matrycy → standardowa przestrzeń barw) → ekspozycja → krzywa tonalna → LUT. `CIRAWFilter` wykonuje wszystko do macierzy włącznie. Krzywa i LUT to nasza warstwa.
- **Krzywa tonalna:** funkcja 1D „jasność wejściowa → jasność wyjściowa”, np. S-krzywa dla kontrastu. Działa tak samo na każdy kolor, więc nie zmieni jednego odcienia bez ruszania pozostałych.
- **LUT 3D:** tablica „kolor RGB → kolor RGB” na siatce punktów, z interpolacją między nimi. Może osobno zmienić skórę, zieleń i niebo. Krzywa tonalna to szczególny przypadek LUT-a.
- **Macierz kolorów 3×3:** 9 liczb, prosta globalna konwersja kolorów. To coś innego niż LUT.
- **DRO (Dynamic Range Optimizer):** funkcja Sony, która lokalnie rozjaśnia cienie w JPEG-u. Nie zmienia danych RAW.
- **ΔE2000:** standardowa miara różnicy między dwoma kolorami, dopasowana do ludzkiego oka.

## Dlaczego nie preset z suwaków

Vibrance czy kontrast nałożone na wygląd Apple zbliżą ogólne wrażenie, ale nie przesuną odcieni. Skóra, zieleń i niebo u Sony różnią się od Apple właśnie odcieniem. Do tego potrzebny jest LUT.

## Inne źródła wyglądu Sony

- **JPEG z pary RAW+JPEG:** wygląd dokładnie jak z aparatu. Z niego Photo Sift już pokazuje podgląd.
- **Podgląd osadzony w ARW:** też wierny, ale w A7 III ma tylko 1616×1080.
- **Sony Imaging Edge Desktop:** jedyny program z algorytmami Sony. Sony nie udostępnia ich w żadnym SDK.
- **Profile Camera Matching od Adobe (DCP):** instaluje je darmowy Adobe DNG Converter. Ich format jest opisany w specyfikacji DNG, ale samych plików nie wolno rozpowszechniać.
