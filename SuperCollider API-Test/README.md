# STmicroelectronics Sound Project

Progetto di interazione sonora basato sul dispositivo **SensorTile.box** di STMicroelectronics. Il dispositivo cattura dati di movimento tramite il sensore IMU con Machine Learning Core (MLC), li classifica in gesti discreti e li trasmette via seriale a un'applicazione Python che li converte in suono e visuals in tempo reale.

---

## Architettura

```
SensorTile.box
      │  USB seriale (JSON)
      ▼
  Python (main.py / osc_test.py)
      │  OSC via UDP
      ├──────────────────────┐
      ▼                      ▼
SuperCollider            Processing
  (audio)                (visuals)
```

---

## Componenti

### SensorTile.box
- Sensore IMU **LSM6DSV16X** con Machine Learning Core on-chip
- Il modello MLC classifica i gesti e invia i risultati come JSON via USB seriale
- Firmware: AI Inertial FW con interfaccia PnPL

### Python
- `main.py` — applicazione principale: connessione seriale, caricamento modello MLC, ricezione label
- `osc_test.py` — simulatore per testare la catena senza il device fisico

### SuperCollider (`receiver_test.scd`)
- Riceve messaggi OSC da Python
- Genera suono in tempo reale: tono continuo con portamento (tilt → pitch) e percussioni (label → nota)

### Processing (`visuals/visuals.pde`)
- Riceve gli stessi messaggi OSC in parallelo
- Genera visuals sincronizzati: ago che ruota col tilt, particelle sui label, alone che pulsa con l'accelerazione

---

## Requisiti

### Hardware
- SensorTile.box PRO (STMicroelectronics)

### Software
- Python 3.8+
- [SuperCollider 3.x](https://supercollider.github.io/)
- [Processing 4.x](https://processing.org/) con libreria **oscP5**

### Dipendenze Python
```bash
pip install -r requirements.txt
```

---

## Avvio

> Se non hai il device fisico, usa `osc_test.py` per simulare i dati.

1. **SuperCollider** — apri `receiver_test.scd`, seleziona tutto (`Ctrl+A`) ed esegui (`Ctrl+Enter`). Aspetta il messaggio nella Post Window:
   ```
   === SuperCollider pronto. In ascolto su porta 57120 ===
   ```

2. **Processing** — apri `visuals/visuals.pde` e premi Play.
   Prima installazione: `Sketch → Import Library → Manage Libraries → oscP5`

3. **Python** — avvia il simulatore:
   ```bash
   python osc_test.py
   ```
   oppure con il device fisico collegato:
   ```bash
   python main.py
   ```

---

## Messaggi OSC

| Indirizzo | Tipo | Range | Descrizione |
|---|---|---|---|
| `/sensor/tilt` | float | -1.0 .. +1.0 | Inclinazione del device |
| `/sensor/accel` | float | 0.0 .. 1.0 | Magnitudine accelerazione |
| `/sensor/label` | int | 0, 4, 8, 12 | Gesto classificato dall'MLC |
| `/sensor/stop` | int | 1 | Ferma il suono continuo |

---

## Struttura repository

```
├── main.py               # app principale (device reale)
├── osc_test.py           # simulatore (test senza device)
├── receiver_test.scd     # SuperCollider OSC receiver
├── requirements.txt      # dipendenze Python
├── device_program.json   # configurazione modello MLC
├── sounds/               # file audio MP3 (playback diretto)
└── visuals/
    └── visuals.pde       # sketch Processing
```
