# Workflow Photo Sift

Photo Sift służy do szybkiej selekcji zdjęć z Sony A7 III (JPEG + ARW) na MacBooku. Przeglądam JPEG-i i usuwam słabe ujęcia. RAW-y zdjęć do mocnej obróbki wysyłam do „Ciemni”, czyli folderu dla Lightrooma. Wszystkie pozostawione zdjęcia, także te z Ciemni, po ewentualnej lekkiej poprawce eksportuję jako JPEG do folderu z gotowymi zdjęciami. Oryginały nigdy nie są modyfikowane.

## Proces krok po kroku

1. Wrzucam do folderu wszystkie zdjęcia z sesji, JPEG i ARW razem.
2. Otwieram folder w Photo Sift. Naraz oglądam tylko jeden folder.
   Mogę też w Finderze kliknąć prawym na zdjęcie (JPEG lub ARW) i wybrać **Otwórz za pomocą → PhotoSift**. Aplikacja otwiera cały folder tego zdjęcia, ustawiona na nim, zamiast na zapamiętanej pozycji. Jeśli inny folder był otwarty, zostaje zastąpiony.
3. Usuwam słabe zdjęcia: duplikaty, nieostre. Pewne od razu (⌫), wątpliwe oznaczam **do usunięcia** (X) i decyduję do eksportu.
4. Zdjęcia do lekkiej obróbki poprawiam: kadr, prostowanie, balans bieli.
5. Zdjęcia do mocnej obróbki oznaczam jako **Ciemnia**.
6. Klikam **Do Ciemni**: kopie oznaczonych RAW-ów trafiają do `Ciemnia/`. Oryginały zostają w folderze sesji.
7. Klikam **Eksportuj**: oznaczone do usunięcia trafiają do Kosza, a pozostawione zdjęcia (razem z tymi z Ciemni) do `Album/`.
8. Na folderze `Ciemnia/` uruchamiam Lightrooma i eksportuję z niego gotowe zdjęcia do `Album/`, z oryginalnymi nazwami plików.

## Menu Plik

- **Nowe (⌘N)** uruchamia kolejną instancję Photo Sift z własnym oknem, więc można mieć otwartych kilka folderów naraz. Każda instancja ma własny folder. Ustawienia i lista ostatnich folderów są wspólne. Zmiana Ustawień w jednej instancji dociera do pozostałych dopiero po ich ponownym uruchomieniu. Zdjęcie otwierane z Findera trafia do jednej z otwartych instancji.
- Nie należy otwierać tego samego folderu w dwóch instancjach: obie zapisują te same pliki XMP i ostatni zapis wygrywa.
- **Otwórz… (⌘O)** wybiera folder. **Otwórz ostatnie** pokazuje te same foldery co ekran startowy. **Wyczyść menu** czyści listę w menu i na ekranie startowym. Obie pozycje są wyłączone, gdy otwarty jest arkusz albo trwa eksport lub wysyłka do Ciemni.
- **Eksportuj do Album/ (⌘E)**: zob. „Eksport jednego zdjęcia”. Nazwa folderu w menu pochodzi z Ustawień.
- Kolejność w menu: Nowe, Otwórz…, Otwórz ostatnie, Eksportuj do Album/, a na końcu systemowe Zamknij (⌘W).

## Menu Widok

- **Pokaż siatkę (G)** / **Pokaż pojedyncze zdjęcie (G)** działa jak G. Pozycja nie ma przypisanego klawisza w menu, bo samo G w menu działałoby też przy pisaniu w polu tekstowym Ustawień. Skrót G obsługuje aplikacja. Wyłączona w trybie F i przy otwartym arkuszu.

## Język i nazwy folderów

- Interfejs jest po angielsku (domyślnie) albo po polsku. Język wybiera się w Ustawieniach (⌘,) i zmienia się od razu, bez ponownego uruchamiania. Dokumentacja zostaje po polsku i używa polskich nazw z interfejsu.
- Nazwy podfolderów Ciemni i Albumu ustawia się w Ustawieniach. Domyślnie `Darkroom/` i `Album/`. Instalacje sprzed wersji 0.10.0 dostają `Ciemnia/`, żeby wcześniejsze sesje dalej się zgadzały. W tym dokumencie `Ciemnia/` i `Album/` oznaczają foldery o nazwach z Ustawień.
- Nazwy nie mogą być puste, nie mogą być takie same, zawierać „/” ani „:” ani zaczynać się kropką. Zmiana działa po Return albo po zamknięciu Ustawień: otwarty folder jest wczytywany ponownie, na tym samym zdjęciu. Istniejące podfoldery nie zmieniają nazwy.
- Nazwa folderu jest taka sama w obu językach: zmiana języka nie zmienia folderów.

## Para JPEG + ARW to jedno zdjęcie

Pliki o tej samej nazwie bazowej (`DSC01234.JPG` i `DSC01234.ARW`) aplikacja pokazuje jako jedną pozycję.

- Podgląd zawsze pochodzi z JPEG-a. RAW jest dekodowany tylko na czas przytrzymania B (podgląd RAW).
- Plik ARW bez pary JPEG pokazuję z podglądu osadzonego w pliku RAW. Takiego zdjęcia nie da się edytować i nie trafia do eksportu. Można je usunąć albo wysłać do Ciemni.
- Jedyne decyzje o zdjęciu to **usuń** (od razu lub przy eksporcie) i **Ciemnia**. Nie ma ocen, gwiazdek ani etykiet.
- ARW-y zdjęć zostawionych jako JPEG zostają w folderze sesji. Aplikacja nic z nimi nie robi.

## Przeglądanie

- **Metadane przy każdym zdjęciu:** model aparatu, obiektyw, ISO, przysłona (f), czas naświetlania, ogniskowa, data wykonania.
- **Histogram** jest zawsze widoczny na samej górze prawego panelu: w widoku pojedynczym, w siatce i w edycji. Pokazuje bieżące zdjęcie z edycjami (z kadrem): jasność na szaro, a na niej kanały R, G, B. Przy przytrzymaniu M pokazuje zdjęcie bez zmian światła i koloru.
- **Zoom** w miejscu kursora, do oceny ostrości: przytrzymanie Z albo przytrzymanie przycisku myszy na zdjęciu. Poziom powiększenia (100 / 150 / 200 / 300%, domyślnie 100%) wybiera się w oknie Ustawienia (⌘,); aplikacja go pamięta. W trakcie zoomu = przybliża, a - oddala o jeden stopień. Zmieniony poziom zostaje zapamiętany i widać go w Ustawieniach.
- **Przed/po:** przytrzymanie M pokazuje zdjęcie bez zmian światła i koloru (temperatura, tint, ekspozycja, kontrast, vibrance). Kadr i prostowanie zostają widoczne.
- **Podgląd RAW:** przytrzymanie B pokazuje prawdziwe wywołanie pliku ARW (bez edycji Photo Sift), do porównania z JPEG-iem. Zdjęcie bez RAW-a pokazuje „Brak RAW”.
- **Pamiętanie pozycji:** po ponownym otwarciu folderu wracam do zdjęcia, na którym skończyłem.
- **Filtry:** wszystkie, Ciemnia, edytowane, do usunięcia.
- **Siatka wszystkich zdjęć:** widok miniatur całego folderu. G przełącza siatkę ↔ pojedyncze zdjęcie, a Enter lub dwuklik otwiera zdjęcie z siatki. W siatce ⌫, X i P działają na wszystkie zaznaczone zdjęcia.
- **Tryb F (tylko zdjęcie):** F pokazuje samo bieżące zdjęcie na czarnym tle, bez paska narzędzi, paska miniatur i panelu bocznego, a okno przechodzi na pełny ekran. ← / → przechodzą do następnego / poprzedniego zdjęcia. Działają też ⌫, X, P, C, Z, M, B. Edycja (D, R) i siatka (G) są wyłączone. F lub Esc wraca do zwykłego widoku i wychodzi z pełnego ekranu, jeśli to tryb F go włączył. Włączony z siatki przechodzi do widoku pojedynczego.
- **Porównanie (C albo przycisk na pasku obok Ciemni):** C pokazuje bieżące zdjęcie (po lewej) obok następnego (po prawej). Z siatki przechodzi do widoku pojedynczego. C lub Esc wraca do jednego zdjęcia.
  - Lewe zdjęcie jest aktywne: ma niebieską etykietę „Aktywne” w lewym górnym rogu, przed odznakami. ⌫, X, P, ⌘Z i ⇧⌘C / ⇧⌘V działają na nie, a panel boczny (dane, histogram) pokazuje jego dane. Każde z dwóch zdjęć ma własne odznaki.
  - ← / → przesuwają parę o jedno zdjęcie: (1, 2) → (2, 3). → nic nie robi, gdy prawe zdjęcie jest ostatnie. Po ⌫ na lewym miejsce zajmuje kolejna para.
  - Zoom (Z albo przytrzymanie myszy na którymkolwiek zdjęciu) powiększa oba zdjęcia w tym samym punkcie, liczonym względem kadru. Powiększenie pojawia się na obu naraz, gdy oba są gotowe. M i B działają na oba naraz.
  - D lub R kończy porównanie i otwiera edycję lewego zdjęcia. G przechodzi do siatki i kończy porównanie. C w siatce lub w trakcie edycji przechodzi do przeglądania pojedynczego zdjęcia i włącza porównanie.
  - Porównanie działa też w trybie F, na czarnym tle. Gdy bieżące zdjęcie jest ostatnie, prawa strona pokazuje „Brak następnego zdjęcia”.
- **Pełny ekran okna:** ⌃⌘F przełącza okno na pełny ekran i z powrotem, bez zmiany widoku.
- **Zaznaczanie wielu zdjęć tylko w siatce.** Pasek miniatur w widoku pojedynczym zawsze wskazuje jedno zdjęcie.
- **Obsługa klawiaturą:** wszystkie decyzje bez myszy. Po usunięciu (⌫) aplikacja przechodzi do następnego zdjęcia. Oznaczenie do usunięcia (X) i Ciemni (P) zostaje na bieżącym zdjęciu.
- **Koniec folderu:** → na ostatnim zdjęciu nic nie robi. Nie ma ekranu podsumowania.

## Skróty klawiszowe

| Akcja | Skrót |
| --- | --- |
| Następne / poprzednie zdjęcie | → / ← |
| Siatka ↔ pojedyncze zdjęcie | G |
| Porównaj z następnym zdjęciem | C (wyjście: C / Esc) |
| Tylko zdjęcie, pełny ekran (tryb F) | F (wyjście: F / Esc) |
| Pełny ekran okna | ⌃⌘F |
| Otwórz zdjęcie z siatki | Enter / dwuklik |
| Usuń od razu do Kosza | ⌫ |
| Do usunięcia przy eksporcie (przełącz) | X |
| Ciemnia (przełącz) | P |
| Eksportuj zdjęcie do `Album/` (bieżące lub zaznaczone w siatce) | ⌘E |
| Nowa instancja aplikacji (kolejne okno) | ⌘N |
| Zoom (poziom z Ustawień) | przytrzymaj Z |
| Przy zoomie: przybliż / oddal o stopień | = / - |
| Przed/po | przytrzymaj M |
| Podgląd RAW | przytrzymaj B |
| Edycja: światło | D |
| Edycja: kadr i prostowanie | R |
| Powrót z edycji do przeglądania | D / Esc (w narzędziu Kadr także Enter) |
| Kopiuj / wklej ustawienia światła i koloru | ⇧⌘C / ⇧⌘V |
| Resetuj edycję | ⇧⌘R |
| Cofnij / ponów edycję | ⌘Z / ⇧⌘Z |
| Wyjście z edycji / wyczyszczenie zaznaczenia | Esc |
| Filtry: Wszystkie / Ciemnia / Edytowane / Do usunięcia | ⌘1 / ⌘2 / ⌘3 / ⌘4 |
| Zaznacz wszystkie (siatka) | ⌘A |
| Poruszanie się po siatce | ← ↑ ↓ → |
| Otwórz folder | ⌘O |
| Ustawienia | ⌘, |
| Ściąga skrótów | ? |

Zmiana orientacji kadru nie ma skrótu, tylko przycisk.

Przytrzymanie ⌫, X lub P nie powtarza akcji: jedno naciśnięcie to jedna decyzja.

## Usuwanie działa od razu

Usunięcie natychmiast przenosi do Kosza cały komplet: JPEG, ARW i XMP. Nie dotyka `Album/`. Nie ma okna potwierdzenia ani Cofnij w aplikacji. Pomyłkę naprawiam w Koszu Findera („Odłóż z powrotem”).

## Do usunięcia (X): usuwanie przy eksporcie

- X (lub przycisk **Do usunięcia**) przełącza oznaczenie na bieżącym zdjęciu albo zaznaczonych w siatce. Zdjęcie zostaje na miejscu, z czerwoną odznaką „Do usunięcia”. Ponowne X zdejmuje oznaczenie.
- Oznaczenie jest zapisane w XMP, więc przetrwa zamknięcie folderu.
- Zdjęcie ma jedną decyzję naraz: X zdejmuje oznaczenie Ciemni, a P zdejmuje oznaczenie do usunięcia. Dotyczy to też zdjęć już wysłanych do Ciemni i zdjęć bez RAW-a: X chowa ich odznakę Ciemni, a P zdejmuje oznaczenie do usunięcia nawet wtedy, gdy samej Ciemni nie da się włączyć.
- Oznaczonych nie liczy się do eksportu. **Eksportuj** jest dostępne także wtedy, gdy są tylko zdjęcia do usunięcia.
- Po kliknięciu „Eksportuj” w arkuszu najpierw cały komplet (JPEG, ARW, XMP) oznaczonych zdjęć trafia do Kosza, a potem zapisywany jest `Album/`. Zatrzymanie eksportu nie cofa usunięcia.
- Kopia w `Album/` z wcześniejszego eksportu zostaje, jak przy ⌫.

## Lekka obróbka

| Edycja | Status |
| --- | --- |
| Kadrowanie w proporcjach oryginału (3:2) | MVP |
| Przełącznik orientacji kadru pion/poziom (3:2 ↔ 2:3) | MVP |
| Prostowanie (obrót o kąt) | MVP |
| Balans bieli: temperatura i tint | MVP |
| Kopiowanie ustawień światła i koloru na zaznaczone zdjęcia (bez kadru) | 0.8 |
| Ekspozycja | MVP |
| Kontrast (krzywa S wokół średniej szarości, bez przycinania czerni i bieli) | 0.8 |
| Vibrance (podbija mało nasycone kolory bardziej niż nasycone, filtr macOS) | 0.8 |
| Światła i Cienie (highlights / shadows) | zaimplementowane prostym filtrem macOS, tylko w trybie ukrytym |
| Clarity, krzywe tonalne RGB / R / G / B | 0.8.1, tylko w trybie ukrytym |
| HSL, winieta, maski liniowe i radialne | 0.9.0, tylko w trybie ukrytym |

- Edycje to parametry zapisane w pliku XMP. Oryginalny JPEG nigdy nie jest zmieniany.
- Edycje zostają po eksporcie, więc każdą można później zmienić i wyeksportować ponownie.
- Ciemnia nie blokuje edycji: JPEG zdjęcia oznaczonego lub wysłanego do Ciemni edytuję i eksportuję jak każde inne.
- ⌘Z cofa, a ⇧⌘Z ponawia edycje bieżącego zdjęcia: suwaki, kadr, kąt, orientację, reset i wklejenie ustawień. Krok powstaje dopiero po puszczeniu myszy: całe przeciągnięcie suwaka lub kadru, od wciśnięcia do puszczenia, to jeden krok. Historia jest osobna dla każdego zdjęcia i trwa do zamknięcia folderu. Tylko skróty, bez przycisków. Usuwania, oznaczenia Ciemni, wysyłki do Ciemni i eksportu nie da się cofnąć.
- Panel edycji nie pokazuje wskaźnika „Zapisano”: zapis jest automatyczny i nie wymaga uwagi.

## Tryb ukryty (testy wewnętrzne)

- ⇧⌘D włącza i wyłącza tryb ukryty. Przełącznik jest globalny, nie dla jednego zdjęcia, i aplikacja pamięta go między uruchomieniami.
- Interfejs nigdzie o nim nie informuje: brak komunikatu, wskaźnika i wpisu w ściądze skrótów.
- W trybie ukrytym zakładka „Światło” pokazuje dodatkowo:
  - suwaki Światła, Cienie i Clarity (w sekcji Światło),
  - sekcję Krzywa: krzywa tonalna z przełącznikiem RGB / R / G / B. Najpierw działa krzywa kanału, potem krzywa RGB. Kliknięcie dodaje punkt na krzywej, przeciągnięcie przesuwa punkt (skrajne tylko w pionie), wyciągnięcie punktu poza wykres usuwa go. Przycisk ↺ resetuje krzywą bieżącego kanału.
  - suwak Nasycenie pod Vibrance (w sekcji Kolor): −100 daje czarno-białe zdjęcie, +100 podwaja nasycenie wszystkich kolorów jednakowo,
  - sekcję HSL: zakładka dla każdego z 8 kolorów (czerwony, pomarańczowy, żółty, zielony, akwamaryna, niebieski, fioletowy, magenta; zmieniony kolor ma obwódkę), a pod nią suwaki Barwa, Nasycenie i Luminancja wybranego koloru. Pasma zachodzą na siebie: Zielony łapie też żółto-zielone liście, a Żółty część z nich. Szarości się nie zmieniają. Luminancja działa wyraźnie także na ciemnych kolorach i nie przepala jasnych, a Nasycenie −100 daje szarość. Przycisk ↺ resetuje wybrany kolor,
  - sekcję Winieta: Ilość (− przyciemnia, + rozjaśnia brzegi), Środek, Wtapianie, Okrągłość (− bliżej prostokąta, + bliżej koła, 0 według proporcji kadru). Winieta jest liczona względem kadru. Środek, wtapianie i okrągłość działają dopiero przy ilości różnej od zera,
- W trybie ukrytym obok „Światło” i „Kadr” jest trzecia zakładka „Maski” (bez skrótu): przyciski + Liniowa i + Radialna oraz lista masek zdjęcia. Masek może być dowolnie wiele. Wyłączenie trybu przy otwartej zakładce „Maski” przełącza na „Światło”.
- Kliknięcie maski na liście (albo dodanie nowej) otwiera ją: zakładka pokazuje ustawienia maski zamiast listy, a na zdjęciu są jej uchwyty. Uchwyty są widoczne tylko w zakładce „Maski”.
  - Ustawienia maski: Ekspozycja (±4 EV), Kontrast, Światła, Cienie, Clarity, Temperatura, Tint, Vibrance, Nasycenie. Działają tylko w obszarze maski, po globalnych ustawieniach zdjęcia, a przed winietą.
  - Liniowa: pełny efekt po stronie pierwszej linii, brak za ostatnią, płynne przejście pomiędzy. Uchwyty: na pierwszej i ostatniej linii oraz środkowy, który przesuwa całą maskę.
  - Radialna: pełny efekt w przerywanej elipsie wewnętrznej, brak poza zewnętrzną. Uchwyty: środek (przesuwanie), szerokość, wysokość i obrót. Suwak Wtapianie ustala szerokość przejścia.
  - Przycisk z okiem obok nazwy włącza i wyłącza maskę: wyłączona zostaje z ustawieniami, ale nie działa. Na liście ma przekreślone oko.
  - Odwróć zamienia obszar maski na resztę zdjęcia. Pokaż maskę (O) zaznacza obszar maski na czerwono.
  - ⌫ przy otwartej masce usuwa maskę, nie zdjęcie. Esc lub przycisk z nazwą maski wraca do listy masek. Zmiana zdjęcia i wyjście z edycji zamykają maskę.
  - Maski są zapisane we współrzędnych całego (wyprostowanego) zdjęcia, więc zmiana kadru ich nie przesuwa względem treści.
- Clarity to lokalny kontrast: na plusie maska wyostrzająca o dużym promieniu (ok. 1,2% dłuższego boku), na minusie zmiękczenie.
- Wyłączenie trybu tylko chowa narzędzia. Ustawione wartości zostają w XMP i działają w podglądzie i eksporcie oraz znikają przy przytrzymaniu M.
- ⇧⌘C / ⇧⌘V kopiują także nasycenie, clarity, krzywe, HSL i winietę. Maski nie są kopiowane: jak kadr, zostają przy swoim zdjęciu.
- Pola XMP `saturation`, `clarity`, `curveRGB` / `curveRed` / `curveGreen` / `curveBlue`, `vignette`, `hslHue` / `hslSaturation` / `hslLuminance` i `masks` są zapisywane tylko wtedy, gdy są użyte.

## Ciemnia: do Lightrooma idzie tylko RAW

- Oznaczenie „Ciemnia” niczego od razu nie przenosi.
- **Cel „Do Ciemni” wybiera się w Ustawieniach (⌘,):**
  - **Folder `Ciemnia/`** (domyślnie): ARW i jego XMP są kopiowane do podfolderu `Ciemnia/`, jak opisano niżej.
  - **Zdjęcia (Photos):** do aplikacji Zdjęcia trafia **tylko plik RAW**, do albumu o nazwie folderu sesji. Jeśli taki album już istnieje, zdjęcia są do niego dodawane. Pliki w folderze sesji zostają bez zmian. Aplikacja zapamiętuje w XMP pary, że zdjęcie wysłano (identyfikator zdjęcia w bibliotece), żeby nie dodać go drugi raz. Takie zdjęcie jest traktowane jak wysłane do Ciemni. Jego JPEG dalej można edytować i trafia do eksportu.
  - Jeśli usunę takie zdjęcie w aplikacji Zdjęcia, naciśnięcie P na nim w Photo Sift zdejmuje znacznik wysłania (zdjęcie jest znów oznaczone jako Ciemnia) i można je wysłać ponownie. Bez P „Do Ciemni” go nie wyśle, bo licznik i arkusz pokazują dokładnie to, co zostanie wysłane.
  - Jeśli pojedynczego pliku nie da się dodać, pozostałe zostają dodane, a komunikat podaje nazwę i powód błędu.
- Zdjęcia bez pliku RAW (sam JPEG) nie da się oznaczyć jako Ciemnia. Aplikacja pokazuje komunikat „Brak pliku RAW — nie można wysłać do Ciemni”.
- Przycisk **Do Ciemni** kopiuje oznaczone `DSC01234.ARW` i ich `DSC01234.xmp` do podfolderu `Ciemnia/`. RAW zawsze zostaje w folderze sesji, a XMP w folderze sesji zachowuje edycje JPEG-a. Na dysku APFS kopia RAW-a nie zajmuje dodatkowego miejsca.
- JPEG zostaje w folderze głównym.

## Eksport: gotowe zdjęcia w folderze `Album/`

Przycisk **Eksportuj** zapisuje do podfolderu `Album/` wszystkie pozostawione zdjęcia z JPEG-iem, także oznaczone lub wysłane do Ciemni:

- zdjęcia bez edycji są kopiowane 1:1, bez ponownej kompresji. Na dysku APFS taka kopia nie zajmuje dodatkowego miejsca,
- zdjęcia z edycjami są renderowane do JPEG-a (jakość ok. 95%) z zachowanym EXIF-em (aparat, obiektyw, ISO, przysłona, czas, data, GPS).

Zdjęcie z Ciemni idzie więc w dwa miejsca: RAW do Ciemni, JPEG do `Album/`. Jeśli Lightroom wyeksportuje do `Album/` plik o tej samej nazwie, nadpisze JPEG z Photo Sift (albo zapyta o to Lightroom). Taki plik Photo Sift uzna potem za obcy i nie będzie go zmieniać.

W `Album/` są wyłącznie pliki JPEG: bez plików XMP i bez ukrytych plików Photo Sift.

### Eksport jednego zdjęcia (⌘E)

- ⌘E, pozycja **Plik → Eksportuj do Album/** albo **Eksportuj do Album/** z menu pod prawym przyciskiem eksportuje od razu, bez arkusza, tylko bieżące zdjęcie. W siatce eksportuje wszystkie zaznaczone. W porównaniu eksportuje lewe (aktywne) zdjęcie. Działa też w trybie F i w trakcie edycji.
- Zasady są te same co przy „Eksportuj”: zdjęcie bez edycji jest kopiowane 1:1, z edycjami renderowane, aktualnej kopii eksport nie zmienia, a obcego pliku nie nadpisuje.
- Nic nie trafia do Kosza. Zdjęcie oznaczone do usunięcia (X) jest pomijane. Komunikat podaje powód: zdjęcie jest aktualne, do usunięcia, bez JPEG-a albo w `Album/` jest obcy plik o tej nazwie.
- Po eksporcie komunikat „DSC01234 → Album/”. W siatce podaje liczbę zdjęć i liczbę pominiętych.

### Menu pod prawym przyciskiem

Zdjęcie na scenie, miniatura na pasku miniatur i miniatura w siatce mają menu: **Eksportuj do Album/** (⌘E), **Do Ciemni / Bez Ciemni** (P), **Do usunięcia / Bez usuwania** (X) i **Pokaż w Finderze** (zaznacza JPEG, a gdy go nie ma, ARW).

- Pozycje działają tak samo jak skróty. Kliknięcie prawym na miniaturze najpierw ustawia ją jako bieżące zdjęcie.
- W siatce kliknięcie prawym na zaznaczonej miniaturze działa na całe zaznaczenie, a na niezaznaczonej zaznacza tylko ją, jak w Finderze.
- W porównaniu menu ma tylko lewe (aktywne) zdjęcie. W trakcie edycji scena nie ma menu, bo prawy przycisk zostaje dla narzędzi.

### Album zmienia się tylko przy eksporcie, a eksport tylko dodaje i aktualizuje

- Poza eksportem („Eksportuj” albo ⌘E) Photo Sift nigdy nie zmienia `Album/`.
- „Eksportuj” dodaje nowe pozostawione zdjęcia i renderuje ponownie zdjęcia ze zmienionymi edycjami. Niezmienionych nie rusza.
- Eksport niczego z `Album/` nie usuwa. Kopia zdjęcia usuniętego po wcześniejszym eksporcie zostaje w `Album/`, a usuwam ją ręcznie w Finderze.
- Photo Sift rozpoznaje swoje pliki po ich zawartości, bez listy eksportów:
  - kopia bez edycji jest identyczna z oryginałem,
  - plik z edycjami ma w metadanych osadzonych w samym JPEG-u znacznik Photo Sift i odcisk parametrów edycji, po którym widać, czy jest aktualny.
- Każdy inny plik w `Album/`, np. z Lightrooma, jest obcy i nigdy nie jest zmieniany ani usuwany.
- Wysłanie do Ciemni usuwa pola Photo Sift z kopii XMP w `Ciemnia/`, żeby nie przeszły do eksportu z Lightrooma.
- `Album/` zarządza Photo Sift: zdjęcie usunięte z `Album/` w Finderze wróci przy następnym eksporcie.

## Edycje i oznaczenia trzymamy w plikach XMP

Para JPEG + ARW ma wspólny plik `DSC01234.xmp`, a Lightroom czyta go jako plik towarzyszący ARW-a.

- Edycje i oznaczenie Ciemni trafiają do własnej przestrzeni nazw Photo Sift, a nie do pól Adobe (`crs:`). Inaczej Lightroom nałożyłby kadr z JPEG-a na RAW-a.
- Edycje są zapisywane w XMP od razu, więc nic nie ginie przy zamknięciu aplikacji.

## Wygląd

- Przyciski i kafle bez obwódek: rozróżnia je tylko tło.
- Przyciski decyzji na pasku (Usuń, Do usunięcia, Ciemnia, Edycja) to same ikony z podpowiedzią po najechaniu. Gdy okno jest wąskie, filtry pokazują ikony z licznikami zamiast nazw.
- Suwaki bez dodatkowych linii czy znaczników pod spodem.
- Panel boczny od góry: histogram, dane zdjęcia, a pod nimi Stan albo w edycji narzędzia. Dolny kafel sięga do dołu okna, jak w prototypie.
- Histogram stoi w miejscu. Wszystko pod nim (dane zdjęcia i Stan albo narzędzia edycji) przewija się razem.
- Suwak temperatury ma zakres -200…+200. Wartości -100…+100 działają jak od początku, dalej balans przesuwa się mocniej (do ok. 3000 K / 15000 K).
- Kadr zmienia się przeciągnięciem rogu albo krawędzi. Przeciągnięcie krawędzi zachowuje proporcję, przeciwległą krawędź i środek kadru wzdłuż przeciąganej krawędzi. Kadr dosunięty do krawędzi zdjęcia przesuwa się wzdłuż niej.
- Suwak ma fokus klawiatury: strzałki ↑/↓ zmieniają ekspozycję o 0,1 EV, a pozostałe suwaki o 5.
- Suwaki temperatury, tintu i ekspozycji wyglądają jak w prototypie: cienki tor z gradientem (temperatura niebieski → szary → pomarańczowy, tint zielony → szary → magenta, ekspozycja czarny → szary → biały) i jasny okrągły uchwyt. Vibrance ma tor szary → różowy, a kontrast zwykły tor bez gradientu.
- Kolejność w panelu: Światło (Ekspozycja, Kontrast), Balans bieli (Temperatura, Tint), Kolor (Vibrance).
- Kopiuj / wklej (⇧⌘C / ⇧⌘V, przyciski przy nagłówku „Światło”) przenosi wszystkie ustawienia światła i koloru: ekspozycję, kontrast, temperaturę, tint i vibrance (także ukryte światła i cienie). Kadr, prostowanie i orientacja zostają na każdym zdjęciu własne. Wklejenie nadpisuje wszystkie te ustawienia, także zerami. W siatce przycisk „Wklej ustawienia” działa na zaznaczone zdjęcia.
- Ikona aplikacji: wersja „1f · Czerwień” z designu (`docs/design/app-icon-1f.svg`).
- Nagłówek siatki („4 zdjęcia”, „4 zaznaczone”) bez linii pod spodem.
- Pasek miniatur pod zdjęciem można schować i pokazać przyciskiem na samym pasku. Aplikacja pamięta ten wybór między uruchomieniami.
- Miniatury w pasku pod zdjęciem wypełniają kafel (bez czarnych pasów), a zdjęcia pionowe mają pionowy kafel.

## Odrzucone

- Cofnij (⌘Z) dla usuwania.
- Pipeta do balansu bieli.
- Inne proporcje kadru niż oryginalne.
- Oceny i etykiety.
- Usuwanie RAW-ów zdjęć zostawionych jako JPEG.
- Ekran „Wszystkie zdjęcia przejrzane”.
- Wskaźnik „Zapisano” w panelu edycji.
