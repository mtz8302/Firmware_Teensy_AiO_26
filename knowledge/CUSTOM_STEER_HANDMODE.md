# Kapitel `steer_handmode` - Hand-Mode fuer die Lenkung (Custom, kein PR)

> **Verbindlich ab 2026-12-26.** Dieses Kapitel ist ein **Eigenbau** auf dem Stand von
> **PR #63** (`feat/vwas-heading-bridge`) und wird vermutlich **nie** ein PR.
> Ziel: Wenn die offizielle Firmware sich aendert, sind die Custom-Funktionen mit **wenig
> Aufwand** wieder einbaubar. Der Aufwand wird **hier** und in `tools/custom/` bezahlt -
> nicht im Kopf.

**Version 1.0.0 · 2026-12-26 · Basis `upstream/main@2551bff` + PR #63 `cff8947` · Firmware 26.6.2**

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



