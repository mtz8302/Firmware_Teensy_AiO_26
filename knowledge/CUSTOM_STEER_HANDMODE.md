# Kapitel `steer_handmode` - Hand-Mode fuer die Lenkung (Custom, kein PR)

> **Verbindlich ab 2026-12-26.** Dieses Kapitel ist ein **Eigenbau** auf dem Stand von
> **PR #63** (`feat/vwas-heading-bridge`) und wird vermutlich **nie** ein PR.
> Ziel: Wenn die offizielle Firmware sich aendert, sind die Custom-Funktionen mit **wenig
> Aufwand** wieder einbaubar. Der Aufwand wird **hier** und in `tools/custom/` bezahlt -
> nicht im Kopf.

**Version 1.10.0 · 2026-12-26 · Basis `upstream/main@2551bff` + PR #63 `cff8947` · Firmware 26.6.2**
Aenderung 1.1.0: Planung Hand-Mode aufgenommen (Abschnitt 9), Hakenliste verfeinert.
Aenderung 1.2.0: Entscheidungen 1-4 eingearbeitet (LED aus im AUTO-Hold, Halten = Reibung,
Halten ab Boot, Halten kommt nach Kickout zurueck), HM5 (`LEDManagerFSM` `STEER_OFF`),
Waechter gegen Flattern als einziger offener Punkt.
Aenderung 1.3.0: Kickout-Verhalten neu festgelegt (Lenkung aus bis D2 neu armiert, kein
automatisches Wiedereinschalten); LED-Befund im Code aufgenommen (heute GELB statt AUS,
ROT nie gesetzt); offen nur noch LED-Umsetzung + D2-Wirkung in MAN ohne Kickout.
Aenderung 1.4.0: **Planung abgeschlossen** - letzte zwei Punkte bestaetigt (HM5 "aus"/"rot"
einbauen, D2 in MAN ohne Kickout wirkungslos); Abschnitt 9.8 ist jetzt die
Entscheidungstabelle. Umsetzung wartet auf die Hardware (9.9).
Aenderung 1.5.0: 9.10 Web/Homepage-Einbindung (Navigation + Status-Karte + Seite /handmode);
HM3 auf `setupRoutes()` korrigiert.
Aenderung 1.6.0: 9.11 Ein-/Ausschalten (Laufzeit-Flag `enabled` primaer, optionaler
Build-Schalter `AIO_EXCLUDE_HANDMODE`, Status-JSON um `available`/`enabled`).
Aenderung 1.7.0: Build-Schalter **verworfen** (Entscheidung 2026-12-26) - 9.11 ist jetzt nur
noch das Laufzeit-Flag `enabled` (eine Firmware fuer alle Boards), kein `available` im
Status-JSON, kein Ausblenden auf der Startseite.
Aenderung 1.8.0: Nudge und Handbetrieb **getrennt schaltbar** (`nudgeEnabled` /
`manualEnabled`, 9.6/9.11); Vorrang AOG in 9.2 (Flags nur bei freiem A12, laufende
Konfliktpruefung in `process()`), Entscheidungen 5/6 in 9.8.
Aenderung 1.9.0: `mode` (0/1/2, Handbetrieb schliesst Nudge ein) + `nudgeInput` (A12 oder A17);
A17 = Workswitch-Eingang mit HM6 in `ADProcessor`; Nudge aus, sobald der Drucksensor an ist.
Aenderung 1.10.0: Eingangs-Zuordnung je Analogeingang als 3-Knopf-Feld (inkl. **Aus** =
Parkmodus gegen Floaten): `kickoutAnalogFunc` / `workswitchAnalogFunc` statt `nudgeInput`;
Vorrang-Regeln (Druck -> A12 automatisch Kickout, Workswitch -> A17 automatisch Workswitch).

## STAND-Block

| Feld | Wert |
|---|---|
| Branch | `steer_handmode` |
| Basis-Tag (PR) | `base/pr63-cff8947` = `cff8947` |
| Upstream-Basis | `base/upstream-26.6.2` = `2551bff` (`upstream/main`) |
| Firmware-Version | `26.6.2` + Hand-Mode-Kennung (siehe Regel 2.7) |
| Custom-Commits | `git log --oneline base/pr63-cff8947..steer_handmode` |
| Kapitel-Check | `powershell -File tools/custom/status.ps1` (muss GRUEN sein) |

### Rebase-Chronik (bei jedem Update eine Zeile)

| Datum | neuer Basis-Commit | von -> auf | Konflikte | Loesung |
|---|---|---|---|---|
| 2026-12-26 | `cff8947` (PR #63) | Erstanlage | - | - |

## 1. Zweck und Umfang

Die Box soll fuer eine **andere Anwendung** Lenkung, IMU, GPS usw. liefern und zusaetzlich
einen **Hand-Mode**: ein Schalter (1)-0-(1) dreht das Lenkrad in die gedrueckte Richtung.
Dafuer werden Eingaenge umgenutzt (Kickout analog / Kickout digital / Workswitch) und es
wird in den **Autosteer-Ablauf** und das **Webinterface** eingegriffen.

* **Custom:** Hand-Mode, Pin-Umnutzung, eigene Web-Bedienung/Anzeige, eigene Config.
* **Upstream:** alles andere. Verhalten ohne Hand-Mode bleibt unveraendert.

## 2. Regeln (verbindlich)

**2.1 Eingriffe in bestehende Dateien sind erlaubt - und erwartet.**
Autosteer-Ablauf (`AutosteerProcessor`, `KickoutMonitor`, `ADProcessor`, `src/main.cpp`)
und Webinterface (`SimpleWebManager`, `web_pages/*`) muessen angefasst werden. Das ist
kein Verstoss, solange die Regeln 2.2-2.8 eingehalten sind. (Erste Fassung dieser Doku
verbot Eingriffe in bestehende Dateien - das war fuer dieses Kapitel realitaetsfremd.)

**2.2 Jede Aenderung an einer Upstream-Datei ist markiert.**
Block-Anfang und -Ende mit ID:
```cpp
// [HM1] BEGIN (Hand-Mode: Task registrieren) - siehe knowledge/CUSTOM_STEER_HANDMODE.md
...
// [HM1] END
```
`git grep -n "\[HM"` liefert damit **immer** die vollstaendige Hakenliste - auch ohne Doku.
Ein Hunk ohne `[HM`-Marker in einer Upstream-Datei ist ein Fehler (`status.ps1` prueft das).

**2.3 Jeder Haken steht in der Tabelle in Abschnitt 4.**
Datei, Anker (Funktion/Stelle), Aenderung in einem Satz, Konfliktrisiko. `status.ps1`
vergleicht die geaenderten Upstream-Dateien mit dieser Tabelle.

**2.4 Neuer Code kommt in eigene Dateien.**
Custom-Module unter `lib/aio_custom/` (z. B. `HandMode.h/.cpp`), Werkzeuge unter
`tools/custom/`, Webseiten als eigene `web_pages/TouchFriendly*Page.h`. In Upstream-Dateien
stehen nur Haken, keine neuen Klassen, keine ausgelagerten Funktionen ohne Not.

**2.5 Keine Format-, Encoding- oder Umbenennungs-Diffs an Upstream-Zeilen.**
Kein BOM setzen/entfernen, keine Zeilenenden aendern, nicht umformatieren, Kommentare nicht
"aufraeumen". Gegenbeispiel aus der Praxis: `KickoutMonitor.cpp` unterscheidet sich zwischen
`test/tramline-bugfix` und PR #63 **nur** in BOM + fehlendem Zeilenende - genau daraus
werden Rebase-Konflikte.

**2.6 Konfiguration nur additiv, Default = Custom aus.**
Neue Felder in einem freien EEPROM-Bereich (`EEPROMLayout.h`), eigenes Config-Flag. Bei
Flag = 0 verhaelt sich die Firmware wie Upstream. **Keine** Umdeutung bestehender Bits
(insbesondere nicht der PGN-251-Bits fuer Encoder/Druck/Strom).

**2.7 Version kennzeichnen.**
`lib/aio_system/Version.h`: Upstream-Version + Kapitel-Kennung, z. B. `26.6.2-hm1`. Damit
ist jeder Feldlog eindeutig zuzuordnen (Version + Datum je Lauf, wie in der bisherigen
Arbeitsweise).

**2.8 Ein Commit je Custom-Funktion**, Nachricht mit ID:
`feat(custom): Hand-Mode Schalter D3/A17 -> Links/Rechts, Stopp bei Loslassen [HM1]`
Kein Misch-Commit ("noch Doku, noch Fix, noch Formatierung").

**2.9 Third-Party-Libs nicht anfassen** (`lib/FlexCAN_T4`, `QNEthernet`, `ArduinoJson`,
`Adafruit_*`, `Encoder`, ... - siehe `CLAUDE.md`).

**2.10 Vor jedem Push:** `tools/custom/status.ps1` GRUEN und `pio run -e teensy41` gebaut.

## 3. Wieder-Einbau (wenn die offizielle Software sich aendert)

Die Custom-Arbeit liegt immer **linear oben** auf der Basis (`rebase`, nie `merge`).
Deshalb ist der Abstand `base/pr63-cff8947..steer_handmode` immer genau das Kapitel.

```powershell
# 1) holen
git fetch upstream fork --tags

# 2) Basis neu setzen + Kapitel darauf schieben (Skript macht 2+3+4)
powershell -File tools/custom/reapply.ps1 -Onto upstream/main
#   = git tag -f base/pr63-cff8947 <alte Basis>   (bleibt)
#     git rebase --onto upstream/main base/pr63-cff8947 steer_handmode
#     Version/Tag setzen, pio run -e teensy41
```

Sonderfaelle:

| Lage | Kommando |
|---|---|
| PR #63 wurde gemergt | `reapply.ps1 -Onto upstream/main` (PR-Commits sind dann Teil der Basis) |
| PR #63 lebt weiter, hat neue Commits | `reapply.ps1 -Onto fork/feat/vwas-heading-bridge` |
| PR #63 verworfen, nur Teile gebraucht | `reapply.ps1 -Onto upstream/main`, dann gebrauchte PR-Commits per `cherry-pick` |

Notfallweg ohne unsere Git-Historie (z. B. neuer Rechner, frischer Clone):

```powershell
git format-patch base/pr63-cff8947..steer_handmode -o custom/patches/   # tools/custom/patches.ps1
# auf neuem Upstream-Stand:
git am custom/patches/*.patch
```

**Pruefliste nach jedem Wieder-Einbau** (Ergebnis in die Rebase-Chronik eintragen):

1. `powershell -File tools/custom/status.ps1` -> GRUEN (Doku-Tabelle + `[HM`-Marker vollstaendig)
2. `pio run -e teensy41` -> SUCCESS
3. Hand-Mode links / Mitte / rechts, Loslassen = Stopp (Totmann)
4. Strom-Kickout greift (A13, 1 s ueber Schwelle), PGN 250 meldet Strom
5. Custom-Flag = aus: Upstream-Verhalten (Lenkung, WAS, IMU, GPS) unveraendert
6. `git grep -n "\[HM" lib src` == Zeilen in der Tabelle aus Abschnitt 4

## 4. Einbaupunkte (Haken-Tabelle) - wird mit jedem HM-Commit ergaenzt

| ID | Upstream-Datei | Anker (Funktion/Stelle) | Aenderung in einem Satz | Konfliktrisiko |
|---|---|---|---|---|
| HM1 | `src/main.cpp` | `setup()`, nach `adProcessor.init()` | Hand-Mode-Task im SimpleScheduler registrieren | niedrig |
| HM2 | `lib/aio_autosteer/AutosteerProcessor.cpp` | Motor-Befehl im 100-Hz-Lauf | Hand-Mode-Vorrang (Override) vor dem PID-Befehl | **hoch** (Datei ist im PR stark bewegt) |
| HM3 | `lib/aio_system/SimpleWebManager.cpp` | Endpunkt-Registrierung in `begin()` | Hand-Mode-Status/-Seite einhaengen | mittel |
| HM4 | `lib/aio_system/web_pages/TouchFriendlyDeviceSettingsPage.h` | Kartenliste | Hand-Mode-Karte/Anzeige | mittel |

Status: HM1-HM4 sind **geplant**, noch nicht eingebaut (Stand 2026-12-26).
Beim Einbau: Statuswort entfernen, genaue Ankerzeile nennen, Commit-ID eintragen.

> Hinweis zur Doku-Pflicht: `status.ps1` verlangt fuer **jede** geaenderte Upstream-Datei
> einen Eintrag hier. Dateien unter `lib/aio_custom/`, `tools/custom/`, `knowledge/`,
> `docs/` sowie `.gitignore` gelten als Custom-Bereich und brauchen keinen Haken.

## 5. Datei-Inventar

### 5.1 Custom-eigen (1:1 kopierbar, kein Upstream-Bezug)

| Datei | Zweck |
|---|---|
| `knowledge/CUSTOM_STEER_HANDMODE.md` | dieses Dokument (Basis, Regeln, Haken, Hardware, Wieder-Einbau) |
| `tools/custom/status.ps1` | Kapitel-Check: Doku-Tabelle + `[HM`-Marker + Abstand zur Basis |
| `tools/custom/reapply.ps1` | Rebase auf neuen Upstream-Stand + Build |
| `tools/custom/patches.ps1` | Patch-Serie `custom/patches/` erzeugen (Notfallweg `git am`) |
| `lib/aio_custom/HandMode.*` | **geplant**: Hand-Mode-Logik (Schalter, Rampe, Totmann, Vorrang) |

### 5.2 Geaenderte Upstream-Dateien (nur die Haken aus Abschnitt 4)

| Datei | Art der Aenderung |
|---|---|
| `.gitignore` | nur Ignore-Regeln (Feld-Logs, Werkzeuge der alten Testlinie) - kein Code |

### 5.3 Nicht Teil dieses Branches (liegen lokal herum)

* `SourceCode_AgOpenGPS/` - AOG-Quellkopie der alten Testlinie (`test/tramline-bugfix`, 26.5.1)
* `tools/analysis/`, `tools/sim/`, `tools/heading_bridge/`, `knowledge/WORKFLOW.md` - Sim-/Feld-Werkzeuge der alten Testlinie
* Feld-Logs `*.txt`, `*.xml`, `*.log` im Repo-Root

Diese Dateien stehen **absichtlich** in `.gitignore`: sie sind ueber den Branch
`test/tramline-bugfix` (und `origin`) jederzeit abrufbar, wuerden hier aber jeden Rebase
und jeden `git status` verunreinigen.

## 6. Hardware & Pins (Recherche 2026-12-26, Code = PR-Stand)

Quelle: `lib/aio_config/HardwareManager.h` (in PR-Stand und Testlinie identisch).
Die Doku `docs/HARDWARE_AND_PIN_MANAGEMENT.md` / `docs/QUICK_REFERENCE.md` ist an dieser
Stelle **veraltet** (nennt A0-A3, Steer 32, Remote 36) - der Code gilt.

| Pin | Konstante | Rolle | Wer fasst ihn an |
|---|---|---|---|
| A15 | `WAS_SENSOR_PIN` | Lenkwinkel (gebraucht) | `ADProcessor::init()` -> `INPUT_DISABLE`, ADC1, 200 Hz |
| A13 | `CURRENT_PIN` | Motorstrom | `ADProcessor::init()` + 1-kHz-Abtastung; `PWMMotorDriver` ctor/`init()` |
| A12 | `KICKOUT_A_PIN` | Druck analog / Encoder A | `ADProcessor::init()` (Ownership, `INPUT_DISABLE`), alle 10 ms gelesen; bei Quadratur-Encoder `EncoderProcessor` |
| A17 | `WORK_PIN` | Workswitch | `ADProcessor::configureWorkPin()`: analog `INPUT_DISABLE` oder digital `INPUT_PULLUP` |
| D3 | `KICKOUT_D_PIN` | Kickout digital / Encoder (Single, Quadratur B) / JD-PWM | nur `EncoderProcessor` (wenn `shaftEncoder`) bzw. `ADProcessor` (JD-PWM) |
| D2 | `STEER_PIN` | Steer-Switch, aktiv LOW, Pullup | `ADProcessor` |
| D4 / D5 / D6 | `SLEEP_PIN` / `PWM1_PIN` / `PWM2_PIN` | Onboard-PWM-Treiber (DRV8701) | nur `PWMMotorDriver::init()` (via `MotorDriverManager::createMotorDriver`) |
| D33 / D37 | `SPEEDPULSE_PIN` / `SPEEDPULSE10_PIN` | Speedpulse-Ausgaenge | `PWMProcessor::init()` - **immer** belegt |
| D36 | `BUZZER` | Buzzer | `HardwareManager::initializePins()` |

### 6.1 Fall A: Keya auf CAN3 (Aktuator)

* `MotorDriverManager::detectAndCreateMotorDriver()`: `brand != DISABLED` und Funktion
  `KEYA` (oder `STEERING`) auf einem Bus -> `TractorCANDriver`, **kein** `PWMMotorDriver`.
* Keya-Bus kommt aus `can1/2/3Function` (`TractorCANDriver.cpp`), CAN3 ist moeglich.
* **Frei:** A12, D3, A17, A13 (Strom kommt per CAN), **zusaetzlich D4/D5/D6** (kein PWM-Treiber).
* Kickout: `isKeyaMotor` -> Encoder/Druck/Strom (A12/A13) werden **ignoriert**; Keya-Slip +
  Strom aus dem Heartbeat (`motorCurrentX32 = A * 32`) gegen `getCurrentThreshold()` (0..255).

### 6.2 Fall B: Lenkradmotor am Onboard-PWM-Treiber (DRV8701)

* Belegt: D4 (nSLEEP/LOCK), D5 (PWM1), D6 (PWM2) - 75 Hz, 12 Bit, Brake/Coast ueber `getPWMBrakeMode()`.
* **Frei:** A12, D3, A17.
* **Strommessung liegt ausschliesslich auf A13** und wird in `ADProcessor::process()`
  **bedingungslos** alle 1 ms gelesen (50-Sample-Ringpuffer, Offset 77 counts) - sie ist
  von A12/D3/A17 unabhaengig. Skala: 0..1680 counts ~ 0..255 ~ ca. 8,4 A.
* `PWMMotorDriver::getCurrent()` liest **denselben** Pin ueber Teensyduino-`analogRead()` und
  warnt im Code selbst, dass das die ADC1-Konfiguration der Teensy-ADC-Library zuruecksetzt
  (stoert WAS). Fuer laufende Anzeige im Hand-Mode: `adProcessor.getMotorCurrent()` nutzen.
* Damit der **strombasierte Kickout** trotzdem greift:
  1. PGN 251 `sett1` Bit 2 (`currentSensor`) muss gesetzt sein
     (`AutosteerProcessor::handlePGN251`), `shaftEncoder`, `pressureSensor`, `jdPWMEnabled` aus.
     Die else-if-Kette in `KickoutMonitor::process()` prueft Encoder -> JD-PWM -> **Druck** ->
     **Strom**: ist `pressureSensor` an und A12 umgenutzt, kommt ein **Fehl-Kickout** vor der
     Strompruefung.
  2. Schwellwert = `PGN251 data[1]` (0..255) -> `thresholdCounts = thr*1680/255` + 10 % Hysterese,
     **1000 ms** (`CURRENT_SPIKE_FILTER_MS`) durchgehend darueber.
  3. PGN 250 meldet den Strom nur, wenn `turnSensorType = 3` (Current) ist.
  4. **PGN 251 ueberschreibt die Bits bei jedem Senden aus AgOpenGPS** - Fahrzeugprofil in AOG
     muss auf "Current, ohne Encoder/Druck" stehen.
  5. Kickout = harter Stopp (`handleKickout()` -> `enable(false)` + `stop()`), Auto-Clear unter Schwelle.
* `pressureReading` wird aus A12 **immer** weiter berechnet (harmlos, solange das Flag aus ist).

### 6.3 Hand-Mode-Schalter (1)-0-(1)

* **Variante D (empfohlen, beide Faelle):** 2 Digitaleingaenge, je gegen GND, `INPUT_PULLUP`,
  aktiv LOW, Mitte = beide HIGH. Kandidaten: **D3** (frei, sobald Encoder + JD-PWM aus) und
  **A17** (im Digitalmodus schon `INPUT_PULLUP`; Nebeneffekt: "Work switch"-Bit in PGN/Web,
  ohne Section-Control folgenlos). Im Keya-Fall zusaetzlich D4/D5/D6.
* **Variante A:** ein Analogeingang (A12 oder A17) mit Widerstandsteiler, 3 Pegel. Der
  vorhandene "Analog Work Switch" (Setpoint +/- Hysterese) liefert nur **einen Bool**, keine
  Richtung -> 2-Schwellen-Auswertung noetig; Roh-/Prozentwert ist abrufbar
  (`getWorkSwitchAnalogRaw/Percent`, `getKickoutAnalog`).
* Nach `EncoderProcessor::deinitEncoder()` sind A12/D3 auf `INPUT_DISABLE` - dann neu konfigurieren.
* A12 gehoert `OWNER_ADPROCESSOR` (Ownership-Buchfuehrung beim Umbau beachten).

## 7. Blast-Radius / bekannte Fallstricke

1. `KickoutMonitor::process()` else-if-Kette (Reihenfolge oben) - Hand-Mode darf die
   Kickout-Pfade nicht versehentlich umgehen oder mit ihnen kollidieren.
2. PGN 251 (AgOpenGPS) ueberschreibt Sensor-/Motor-Bits bei jedem Senden.
3. `ADProcessor` liest A12 immer als Druck - Flag `pressureSensor` aus lassen.
4. `PWMMotorDriver::getCurrent()` (analogRead) nicht im Takt aufrufen (ADC1/WAS).
5. Keya: `enable(true)` ist Pflicht (sonst sendet die Firmware Disable/0-Speed abwechselnd),
   `setPWM(-255..255)` -> +/-100 RPM.
6. Strom-Baseline 77 counts ist **hart kodiert** (die Doku behauptet eine Kalibrierung).
7. `SPEEDPULSE` D33/D37 und `BUZZER` D36 sind immer belegt - nicht als Schalter-Eingaenge einplanen.
8. Der Hand-Mode braucht einen **Totmann** (Loslassen = Stop) und muss den 50-Hz-Motor-Task
   (`taskMotorDriver`) bzw. den 100-Hz-Autosteer-Task ueberstimmen koennen.

## 8. Rueckbau (zurueck auf reines Upstream / PR)

1. Alle Bloecke zwischen `// [HMx] BEGIN` und `// [HMx] END` entfernen (`git grep -n "\[HM"`).
2. `lib/aio_custom/`, `tools/custom/`, dieses Dokument, `custom/patches/` loeschen.
3. `.gitignore`-Block "steer_handmode" entfernen, `Version.h`-Suffix entfernen.
4. `git diff <Basis> --stat` muss leer sein.

## 9. Planung Hand-Mode (besprochen 2026-12-26; Umsetzung wartet auf die Hardware)

### 9.1 Szenario (verbindlich)

* **AUTO** (Modusschalter D3 = AUTO): Autosteer laeuft normal. Klick auf (1)-0-(1) (Nudge-Eingang: A12 oder A17, s. 9.2)
  sendet **ein** PGN-222-Telegramm an AgOpenGPS (wie der ESP32-Section-Controller) -> AOG
  nudged die Linie (`trk.NudgeTrack`, Schrittweite = AOG "Nudge Distance",
  `setAS_snapDistance * 0.01 m`). Kein Motoreingriff, kein Repeat (1 Telegramm je Klick).
  Nudge wird **immer** gesendet, unabhaengig von Engage/Netz (SC macht es genauso).
  **Nudge ist ein eigenes Flag** (`nudgeEnabled`) und braucht weder D3 noch den MAN-Betrieb -
  damit ist es auch auf einem "normalen" Board nutzbar, wenn der User den Schalter an A12
  verdrahtet (Voraussetzungen in 9.2).
* **MAN** (D3 = MAN): AOG-Autosteer geht aus (PGN 253 `steerSwitchHigh`), der Motor folgt
  direkt dem (1)-0-(1): links/rechts so lange gedrueckt, Mitte = Stop. Hand-PWM im Web
  einstellbar. Steer-Taster (D2) ist in MAN wirkungslos.
* **MAN -> AUTO**: Modul meldet weiter "disarmed". Im **Switch-Modus** (klappbarer
  Lenkradmotor: D2 = Schalter, geschlossen wenn der Motor am Lenkrad ist, plus Oeffner-Taster
  in Reihe) gilt D2 als **offen**, bis er wirklich offen und danach wieder geschlossen war
  (Latch `WAIT_OPEN -> WAIT_CLOSED`). Im **Button-Modus** (Keya/CAN) kein Latch - D2 druecken
  schaltet scharf.
* **Halten**: Sobald Hand-Mode aktiviert ist, wird der Motor zwischen den Fahrphasen nicht
  abgeschaltet, sondern mit **PWM 0 weiterbestromt** (Halten), damit sich das Lenkrad nicht
  frei dreht (Motor sitzt auf der Lenksaeule).
* **Kickout in MAN** (entschieden 2026-12-26): Ueberlast beim Fahren **oder** Reingreifen
  ins Lenkrad (Keya-Slip) -> **Lenkung aus** (Motor frei, `enable(false)`). Sie **bleibt aus,
  bis der User den Steer-Knopf/Schalter (D2) betaetigt** (kein automatisches Wiedereinschalten).
  Button-Modus: D2-Druck armiert neu. Switch-Modus: D2 muss offen->zu (gleicher Latch wie
  beim MAN->AUTO).
* **Laufzeitbegrenzung**: Hand-Antrieb max. `maxRunS` (Default 10 s) je Druck; danach Stop,
  erneutes Fahren erst nach Rocker-Mitte. (Der Taster selbst ist schon der Totmann.)
* **LED** (entschieden): **gruen** = AUTO/Autosteer aktiv, **amber** = MAN (armiert),
  **rot** = Ueberlast/Kickout bzw. nicht neu armiert, **aus** = AUTO und Lenkung aus.
  **Befund im Code (2026-12-26):** `AutosteerProcessor` setzt heute bei
  `motorState == DISABLED` `STEER_READY` (GELB), nicht AUS (`AutosteerProcessor.cpp:1104-1123`);
  `STEER_MALFUNCTION` (ROT) wird nirgends gesetzt; ein `STEER_OFF` gibt es fuer die Steer-LED
  nicht (nur `IMU_OFF` mit Farbe OFF). Fuer "aus" und "rot" braucht es also HM5
  (`LEDManagerFSM`: Enum + `steerStateMap` + `stateNames[]`). Falls die LED auf dem Geraet
  heute wirklich dunkel ist, kommt das aus `LEDManagerFSM::init()` (PCA9685 0x70 /
  BoardInventory) oder von der Helligkeit, nicht aus dem Steer-Zustand.

### 9.2 Eingaenge (Pins bleiben unveraendert - Hardware ist gleich)

| Signal | Pin | Verdrahtung | Erkennung |
|---|---|---|---|
| (1)-0-(1) | A12 (`KICKOUT_A_PIN`) | Spannungsteiler, 3 Pegel | `adProcessor.getKickoutAnalog()` (roh 0..4095, 100 Hz) + Hysterese + 50 ms |
| AUTO/MAN | D3 (`KICKOUT_D_PIN`) | Schalter gegen GND, Pullup | LOW = MAN, HIGH/offen = AUTO (Failsafe), 50 ms |
| Steer-Taster/Schalter | D2 (`STEER_PIN`) | unveraendert | wie heute |
| Lenkwinkel / Strom | A15 / A13 | unveraendert | wie heute |

Schwellen stehen **an einer Stelle** in `lib/aio_custom/HandMode.h` (`namespace HandModeTuning`,
Werte + Hysterese + Entprellzeit); `/handmode` zeigt den **Rohwert des gewaehlten Eingangs** live an.

**Eingangs-Zuordnung im Web (Entscheidung 2026-12-26)** - je Analogeingang ein 3-Knopf-Feld
(Segmented Control, Mitte = "Aus"):

| Eingang | Knopf 1 (Default) | Knopf 2 | Knopf 3 |
|---|---|---|---|
| Kickout analog (A12) | **Kickout / Druck** | **Aus** | **Nudge** |
| Workswitch analog (A17) | **Workswitch** | **Aus** | **Nudge** |

* **Nur ein Eingang darf Nudge sein** (Web verhindert Doppelwahl; stehen im EEPROM beide auf
  Nudge -> Konflikt, Nudge bleibt aus).
* **"Aus" parkt den Pin** (kein Floaten): A12 -> `INPUT_PULLDOWN` (ADC liest ~0, Auswertung
  aus); A17 -> `INPUT_PULLUP` (digital HIGH = nicht gedrueckt), Work-Switch-Zustand neutral
  `false`. Ein nicht beschalteter Eingang liefert so keine Zufallswerte (sonst: Fehl-Nudges
  bzw. Fehl-Kickout, sobald AOG den Druck einschaltet).
* **Vorrang AOG / bestehende Funktion:** AOG `pressureSensor` an -> A12 geht **automatisch
  auf Kickout/Druck** (auch aus "Aus" oder "Nudge"), Nudge aus + Meldung. Workswitch aktiviert
  (analog oder digital) -> A17 geht **automatisch auf Workswitch**, Nudge aus + Meldung.
  Geprueft **laufend** in `process()` und beim Speichern im Web (Log, PGN 221, Web "Konflikt").
* **Nudge** braucht: `jdPWMEnabled` = aus, `turnSensorType` nicht Druck/JD-PWM, bei A12
  zusaetzlich kein Quadratur-Encoder (A12 = Phase A). **D3 wird fuer Nudge nicht gebraucht**
  (laeuft auch mit Single-Encoder auf D3).
* **Handbetrieb/Halten** (`mode = 2`, schliesst Nudge **ein** - nicht unabhaengig):
  zusaetzlich **D3** frei -> `shaftEncoder` = aus (Single-Encoder belegt D3), `currentSensor`
  beim PWM-Motor = an. Handbetrieb setzt einen Nudge-Eingang voraus (nicht beide "Aus").
* Hardware-Hinweis A17: Platinen-Pullup am Work-Switch-Eingang pruefen (9.9) - er verfaelscht
  den Teiler (ggf. niederohmiger auslegen); bei "Aus" muss der Pullup den Pegel bestimmen.
* Hardware-Hinweis A12: bei "Aus" muss der Pulldown den Pegel auf ~0 ziehen; ein vorhandener
  Platinen-Pullup wuerde dagegen arbeiten (Pruefstand).

### 9.3 PGNs

* **222 Nudge** (Modul -> AOG): `{0x80,0x81,0x7E,222,2,1,dir,crc}`, `dir` 0 = links / 1 = rechts,
  `crc` = Summe Byte 2..6. Genau 1 Telegramm je Druckflanke (Vorbild: ESP32-SC
  `zAOG_SCfeature_LineNudge.ino`). AOG prueft bei 222 kein Source-Byte, CRC allgemein
  (`UDPComm.Designer.cs`, `case 222`); Wirkung `trk.NudgeTrack(+- setAS_snapDistance*0.01 m)`.
  Ohne gueltige Spur passiert nichts (harmlos).
* **253** (Modul -> AOG, 10 Hz, 1:1 mit PGN 254): Byte 11 Bit1 = `steerState`
  (1 = disarmed -> `steerSwitchHigh = true`). AOG toggelt `btnAutoSteer` bei Flanke, wenn
  `steerSwitchHigh == isBtnAutoSteerOn` (`CModuleComm.CheckWorkAndSteerSwitch`). Damit
  schaltet MAN den Autosteer aus, und ein frischer D2-Druck (bzw. Latch-Freigabe) schaltet
  ihn wieder ein. In der mitgelieferten AOG-Quelle ist `isAutoSteerAuto` fest `true`
  (`CAHRS.cs:38`; in anderen Versionen Einstellung "AutoSteer Auto On" - muss an sein).

### 9.4 Motorvorgabe: bestehenden Pfad weiterbenutzen (Antwort auf 4.7)

Der Hand-Antrieb speist **nur `pwmDrive`** in `AutosteerProcessor::updateMotorControl()`
ein - alles andere bleibt der vorhandene Code:

* `pwmDrive = +-handPwm` (links negativ; `handInvert`-Config optional)
* `pwmDrive += minPWM` (Z. 2150-2157) -> **Ausgabe = handPwm + minPWM** (z.B. 10 + 30 = 40)
* Begrenzung auf `highPWM` (Z. 2160-2164)
* Soft-Accel / Richtungswechsel-Erkennung (Z. 2166-2190)
* Rampe `SOFT_START` / `SOFT_ACCEL` mit den User-Einstellungen (`softStartDurationMs`,
  Sinus/linear, tempo-abhaengig; bei Stillstand Faktor 2 -> 500 ms werden 1000 ms)
* `motorDriveDirection`-Invertierung (Z. 2266-2268) - gilt auch fuer den Hand-Antrieb
* Tiefpass `pwmFilterAlpha` + Mindest-Schwelle `minPWM * pwmMinThresholdPct/100` (Z. 2270-2286)
* `motorPTR->enable(true); setPWM(filteredMotorPwm)` (Z. 2289-2293)
* `motorPWM` wird gesetzt -> PGN 253 `pwmDisplay` zeigt den Handwert automatisch

Voraussetzung: `highPWM > 0` (Default 255, sonst "Invalid PWM configuration").
`shouldBeActive` wird in MAN durch `handMode.wantsDrive()` ersetzt (Netz/Watchdog/Guidance
spielen in MAN keine Rolle); `shouldSteerBeActive()` wird trotzdem aufgerufen, damit das
Speed-Gate intern weiterlaeuft.

### 9.5 Halten mit PWM 0 und Kickout (Stand der Pruefung)

* **Keya (CAN)**: `enable(true)` + `setPWM(0)` -> Firmware sendet Enable + Speed 0 (20 ms) ->
  Keya haelt aktiv. Slip ist aktiv, weil `checkKeyaMotorSlip()` `enabled` verlangt
  (`TractorCANDriver.cpp:422`; Toleranz 10 rpm, 8 Zaehler) - zusaetzlich Strom-Kickout
  (`getKeyaCurrentX32`, Schwelle 0..255 ~ 0..8 A).
  **Wichtig**: `TractorCANDriver::handleKickout()` ist leer (Z. 1188-1191) und
  `AutosteerProcessor` ruft `emergencyStop()` nur bei `steerState == 0` - in MAN muss der
  Hand-Mode den Motor bei Kickout selbst mit `enable(false)` freigeben.
* **PWM / DRV8701** (entschieden: Reibung reicht): `enable(true)` + `setPWM(0)` setzt beide
  PWM-Pins auf 0 (`PWMMotorDriver::setPWM`, Coast- und Brake-Zweig bei 0 identisch), nSLEEP
  bleibt HIGH -> der Motor ist stromlos/frei, die **Motorreibung** haelt das Lenkrad.
  Kein Hold-Zustand im Treiber noetig (die offene Frage aus 9.8 ist damit erledigt).
  Folge: im Halten gibt es (im Coast-Fall) keinen Strom -> kein "Reingreif"-Kickout; das
  braucht es auch nicht, weil der Motor nicht gegen die Hand arbeitet. Der Strom-Kickout
  wirkt weiter im Antrieb (Rocker gedrueckt).
* **Kickout -> "Lenkung aus" bis D2** (entschieden 2026-12-26; ersetzt das frueher notierte
  "Halten kommt automatisch zurueck"):
  - Latch `armed` in HandMode: armiert beim Boot, beim Moduswechsel und durch D2.
  - Kickout (`kickoutMonitor->hasKickout()`) -> `armed = false`; `wantsDrive()`/`wantsHold()`
    false; HandMode setzt selbst `motorPTR->enable(false)` (Keya: `handleKickout()` ist leer;
    PWM: `handleKickout()` macht es schon).
  - Neu armieren: Button-Modus = D2-Druck; Switch-Modus = D2 offen->zu (derselbe Latch wie
    beim MAN->AUTO). In MAN wirkt D2 **nur** auf diesen Latch, nie auf den AOG-Autosteer.
  - Damit ist das Flattern (Slip -> aus -> Slip weg -> wieder an -> Slip ...) erledigt:
    kein automatisches Wiedereinschalten mehr.

### 9.6 Konfiguration, EEPROM, Web

EEPROM-Block bei `HANDMODE_CONFIG_ADDR` (freier Bereich 1756..1999, eigenes Magic/Ver,
**kein** `EEPROM_VERSION`-Bump - ein Bump loescht alle Config-Bloecke):

| Feld | Typ | Default | Bedeutung |
|---|---|---|---|
| `mode` | uint8 | **0** | 0 = aus, 1 = Nudge, 2 = Handbetrieb (D3 AUTO/MAN, schliesst Nudge ein) |
| `kickoutAnalogFunc` | uint8 | 0 | A12: 0 = Kickout/Druck, 1 = Aus (geparkt), 2 = Nudge |
| `workswitchAnalogFunc` | uint8 | 0 | A17: 0 = Workswitch, 1 = Aus (geparkt), 2 = Nudge |
| `handPwm` | uint8 | 30 | Vorgabe vor minPWM (Ausgabe = Wert + minPWM) |
| `maxRunS` | uint8 | 10 | Laufzeitbegrenzung je Druck (0 = aus) |
| `modeInvert` | bool | false | Polaritaet D3 tauschen |
| `nudgeInvert` | bool | false | links/rechts beim Nudge tauschen |
| `handInvert` | bool | false | links/rechts beim Hand-Antrieb tauschen |

Web: Seite `/handmode` (neu) + `/api/handmode/status` + `/api/handmode/config`. Status zeigt
Modus, Rocker roh + erkannt, wantsDrive/wantsHold, Laufzeit, Strom, Kickout.
Link in `TouchFriendlyHomePage.h` **und** `SimpleHomePage.h` (zwei getrennte Listen).

### 9.7 Hakenliste (final geplant; verfeinert Abschnitt 4)

| ID | Datei | Stelle | Aenderung |
|---|---|---|---|
| HM1 | `src/main.cpp` | nach Motor-Driver-Init + Scheduler | `handMode.init()`, Task (100 Hz) |
| HM2a | `AutosteerProcessor.cpp` | Button-Block (~Z. 757) | in MAN `buttonEdge=false; canEngagePressed=false;` (Events werden konsumiert) - D2 liest der Hand-Mode selbst (Re-Arm nach Kickout) |
| HM2b | `AutosteerProcessor.cpp` | Switch-Block (~Z. 807) | `if (handMode.blocksArming()) switchOn = false;` (Latch 9.1) |
| HM2c | `AutosteerProcessor.cpp` | Guidance-Block (~Z. 900) | `if (guidanceActive && !handMode.isManual())` |
| HM2d | `AutosteerProcessor.cpp` | vor `updateMotorControl()` (Z. 1100) | in MAN `steerState=1` + `sendPGN253()` bei Wechsel |
| HM2e | `updateMotorControl()` Z. 2037 | `if (handMode.isManual()) shouldBeActive = handMode.wantsDrive();` |
| HM2f | `updateMotorControl()` nach Z. 2147 | `if (handMode.isManual()) pwmDrive = handMode.getRawDrive();` |
| HM2g | `updateMotorControl()` Disable-Zweig Z. 2081-2093 | Halten: `enable(handMode.wantsHold())` statt `enable(false)`; bei Kickout `enable(false)` |
| HM2h | `AutosteerProcessor.cpp` LED-Block Z. 1104-1123 | LED: Kickout = ROT, MAN = AMBER, AUTO+aus = `STEER_OFF`, AUTO+aktiv = GRUEN |
| HM2i | `emergencyStop()` | `handMode.abort();` |
| HM3 | `SimpleWebManager.cpp` | `setupRoutes()` (Z. 270) | `/handmode`, `/api/handmode/status`, `/api/handmode/config` |
| HM4 | `TouchFriendlyHomePage.h`, `SimpleHomePage.h` | Navigation | Link auf `/handmode` |
| HM5 | `LEDManagerFSM.h` / `.cpp` | Enum, `steerStateMap`, `stateNames[]` | neuer Zustand `STEER_OFF` (OFF, SOLID) - Achtung: `stateNames[]` in `transitionSteerState()` ist nach dem Enum indiziert |
| HM6 | `ADProcessor.cpp` | `init()`/`configureWorkPin()` + `updateSwitches()` | Eingangs-Zuordnung: A12 "Aus" -> `INPUT_PULLDOWN` (Druck aus); A12 "Nudge" -> Rohwert wie bisher (`getKickoutAnalog()`), Druck-Auswertung aus; A17 "Aus" -> `INPUT_PULLUP` + Work-Zustand neutral; A17 "Nudge" -> `INPUT_DISABLE`, Rohwert in `workSwitchAnalogRaw` (gleicher `teensyADC->adc1`), Work-Zustand neutral `false`, `analogWorkSwitchEnabled` aus |
| – | `web_pages/TouchFriendlyHandModePage.h` | neu | Seite inkl. A12-Rohwert |
| – | `lib/aio_config/EEPROMLayout.h` | Adresse + Kommentar | `HANDMODE_CONFIG_ADDR` |

`KickoutMonitor`, `MotorDriverManager`, `PWMMotorDriver` bleiben unangetastet
(Entscheidung 2: Halten = Reibung, `setPWM(0)` bleibt wie es ist); `ADProcessor` nur fuer
HM6 (Eingangs-Zuordnung A12/A17 inkl. "Aus"-Parkmodus).

### 9.8 Entscheidungen (Planung abgeschlossen 2026-12-26)

Alle Punkte entschieden, **keine offenen Fragen mehr**. Naechster Schritt: Pruefstand (9.9),
danach Code in der Reihenfolge HM1 -> HM2a-i -> HM5 -> HM3/HM4.

| # | Frage | Entscheidung |
|---|---|---|
| 4.1 | Polaritaet D3 | GND = MAN, offen/HIGH = AUTO (Failsafe) |
| 4.2 | Schwellen A12 | `HandModeTuning` in `lib/aio_custom/HandMode.h`, Rohwert im Web |
| 4.3 | Re-Arm nach MAN->AUTO | Switch-Modus: D2 offen->zu; Button-Modus: D2-Druck |
| 4.4 | Kickout | laeuft normal weiter (kein Eingriff in `KickoutMonitor`) |
| 4.5 | Hand-Mode ohne AOG | erlaubt; Laufzeitbegrenzung `maxRunS` = 10 s je Druck, Reset bei Rocker-Mitte |
| 4.6 | Nudge | 1 Telegramm je Klick, immer (auch ohne Engage/Netz) |
| 4.7 | Hand-PWM | Vorgabe vor minPWM: Ausgabe = handPwm + minPWM; Rampe/Filter/Invert aus dem bestehenden Pfad |
| 1 | Halten nach Kickout | **kein** Automatik-Wiedereinschalten: Lenkung aus bis D2 neu armiert |
| 2 | Halten mit PWM 0 | Reibung reicht, `enable(true)+setPWM(0)` bleibt (Coast) |
| 3 | LED | gruen = AUTO aktiv, amber = MAN armiert, rot = Kickout/nicht armiert, aus = AUTO und Lenkung aus (HM5 `STEER_OFF`) |
| 4 | Halten ab Boot | ja |
| - | D2 in MAN ohne Kickout | ohne Wirkung (armiert nur nach Kickout) |
| - | HM5 "aus"/"rot" | einbauen wie in 9.1 (bestaetigt) |
| 5 | Nudge/Handbetrieb | `mode`: 0 = aus, 1 = Nudge, 2 = Handbetrieb (schliesst Nudge **ein** - nicht unabhaengig) |
| 6 | Vorrang AOG | bei A12: Nudge deaktivieren, wenn Drucksensor an; laufende Pruefung in `process()` -> sofort aus + Meldung |
| 7 | Nudge-Eingang | je Eingang 3-Knopf-Feld im Web: A12 = Kickout/Druck \| Aus \| Nudge, A17 = Workswitch \| Aus \| Nudge (nur einer davon Nudge) |
| 8 | Eingang "Aus" | parkt den Pin (A12 `INPUT_PULLDOWN`, A17 `INPUT_PULLUP`), keine Auswertung -> kein Floaten, keine Zufallswerte |
| 9 | Vorrang-Regel | AOG-Druck an -> A12 automatisch Kickout/Druck; Workswitch an -> A17 automatisch Workswitch; Nudge dann aus + Meldung |

### 9.9 Pruefstand-Liste (Hardware, vor dem Coden/Feldtest)

1. D3-Polaritaet + Failsafe (offen = AUTO), Entprellung.
2. Pegel links/Mitte/rechts am gewaehlten Nudge-Eingang messen (A12 bzw. A17; bei A17 den
   Platinen-Pullup am Work-Switch-Eingang beachten) -> Schwellen in `HandModeTuning` setzen.
   * Parkpegel bei "Aus" pruefen: A12 ~0 (Pulldown), A17 HIGH (Pullup) - vorhandene
     Platinen-Pullups/-Pulldowns beachten (sie koennen den Parkmodus ueberstimmen).
3. Keya: `enabled` + 0 rpm -> haelt der Motor (bzw. reicht die Reibung)? Slip/Strom-Kickout
   beim Reingreifen? Kommt das Halten zurueck, ohne zu flattern (9.8 Punkt 1)?
4. DRV8701: `enabled` + PWM 0 -> Rad bleibt durch Reibung stehen? (Coast akzeptiert)
5. Rampe/minPWM im Handbetrieb: 500 ms Rampe, Ausgabe = handPwm + minPWM.
6. PGN 222: AOG nudged links/rechts je Klick (Anzeige/Log), genau ein Schritt pro Klick.
7. AUTO->MAN: AOG-Autosteer geht aus (PGN 253 Flanke); MAN->AUTO: erst nach D2
   offen->zu (Switch-Modus) bzw. Tastendruck (Button-Modus) wieder scharf.
8. Laufzeit 10 s + Mitte-Bedingung; Kickout im Antrieb (weiterlaufen nach Clear);
   LED-Zustaende gruen / amber / rot / aus.

### 9.10 Web/Homepage-Einbindung

Startseite `/` = `TouchFriendlyHomePage.h` (`SimpleWebManager::sendTouchHomePage`). Zwei Teile:

1. **Navigation** (`<nav class="nav-menu">`, Liste `<li><a href=...>` mit Inline-SVG):
   neuer Eintrag **Hand Mode** -> `/handmode`, direkt nach `Work Switch` (beides
   Schalter-Themen), Icon als 24x24-SVG im Stil der anderen Eintraege.
2. **Status-Karte** (read-only, Muster "WiFi Module"-Karte): `<h2>Hand Mode</h2>` +
   `<div class="card" id="handmode-card">` mit
   - Badge Modus (`AUTO` / `MAN`),
   - Zustand mit **denselben Farben wie die LED**: gruen = AUTO aktiv, amber = MAN armiert,
     rot = Kickout/nicht armiert, grau = AUTO und Lenkung aus,
   - Detailzeile (A12 roh, Hand-PWM, Laufzeit),
   - Button `Settings` -> `/handmode`.
   Aktualisierung per `fetch('/api/handmode/status')` im 1-s-Takt (wie `loadModules` alle
   15 s); `TelemetryWebSocket` (Port 8082) bleibt unveraendert - kein Eingriff noetig.

`SimpleHomePage.h` (Alt-Seite) bekommt nur eine Zeile `<li><a href='/handmode'>Hand Mode</a></li>`.

Konfigurationsseite `/handmode` (neues File `web_pages/TouchFriendlyHandModePage.h`) nach dem
Muster von `TouchFriendlyAnalogWorkSwitchPage.h`: `<h1>Hand Mode</h1>`, Zurueck-Button `/`,
Statusblock (Modus, Rocker + A12 roh, armiert ja/nein, Kickout, Laufzeit, Strom), Formular
(Enable, Hand-PWM 0..255 mit Hinweis "Ausgabe = Wert + minPWM", maxRunS, Invert-Flags),
Speichern per POST `/api/handmode/config` mit Rueckmeldung wie in der Work-Switch-Seite.

Haken: **HM4** = Navigation + Karte + JS in `TouchFriendlyHomePage.h` + eine Zeile in
`SimpleHomePage.h`; **HM3** = Routen in `SimpleWebManager::setupRoutes()`.

### 9.11 Ein-/Ausschalten: nur Laufzeit-Werte (Web/EEPROM), Nudge getrennt

**Entscheidung 2026-12-26: kein Build-Schalter** (`AIO_EXCLUDE_HANDMODE` o. ae. verworfen) -
eine Firmware fuer alle Boards, geschaltet wird auf dem Geraet. Drei Werte im EEPROM-Block:

| Einstellung | Default | braucht | Wirkung |
|---|---|---|---|
| `mode` = 1 (Nudge) | **0 = aus** | Nudge-Eingang frei (A12 oder A17, 9.2) | Klick auf (1)-0-(1) sendet 1x PGN 222. Kein D3, kein MAN, kein Motor, keine LED-Aenderung |
| `mode` = 2 (Handbetrieb) | | zusaetzlich D3 frei | wie 1 **plus** D3 AUTO/MAN, Halten (PWM 0), Kickout-Latch, LED-Zuordnung |
| `kickoutAnalogFunc` | 0 = Kickout/Druck | s. 9.2 | A12: 0 = Kickout/Druck, 1 = Aus (geparkt), 2 = Nudge |
| `workswitchAnalogFunc` | 0 = Workswitch | s. 9.2 | A17: 0 = Workswitch, 1 = Aus (geparkt), 2 = Nudge |

* **Nudge-only auf einem "normalen" Board** ist damit moeglich: Rocker an A12 (Drucksensor
  in AOG aus) **oder** an A17 (Work-Switch aus). Kein Eingriff in den Motor-/Autosteer-Pfad,
  keine LED-Aenderung - die Haken in `AutosteerProcessor` liefern `false`, solange `mode < 2`.
* Bei `mode < 2` zusaetzlich: kein `pinMode` auf D3, keine D2-Auswertung, kein Halten,
  keine LED-Ueberschreibung -> Autosteer verhaelt sich exakt wie heute.
* **Vorrang AOG** (9.2): laufende Pruefung in `process()` - stellt AOG per PGN 251 spaeter
  `pressureSensor` an (bei `nudgeInput = A12`) oder `jdPWM`/`shaftEncoder`, schaltet der
  betroffene Teil sofort ab und meldet es (Log, PGN 221, Web "Konflikt"). Bei A12 gilt:
  **Nudge aus, sobald der Drucksensor an ist.**
* Startseite: Karte ist immer da; bei `mode = 0` grau "aus (deaktiviert)", bei `mode = 1`
  "Nudge: an (A12/A17)". Kein `available`, kein Ausblenden, keine `#if`s.

Status-JSON (`/api/handmode/status`): `mode`, `kickoutAnalogFunc`, `workswitchAnalogFunc`,
`conflict`, `controlMode` (AUTO/MAN), `rockerRaw`, `rockerState`, `armed`, `drive`, `hold`,
`kickout`, `runMsLeft`, `current`.



