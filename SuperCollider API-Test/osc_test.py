"""
osc_test.py — Simulatore sensore → OSC per SuperCollider + Processing
======================================================================
Simula i dati del SensorTile.box (label discreto + tilt + accelerazione)
e li invia come messaggi OSC a SuperCollider E Processing contemporaneamente.

Ordine di avvio:
    1. SuperCollider: esegui receiver_test.scd
    2. Processing:    avvia lo sketch visuals/visuals.pde
    3. Python:        esegui questo script

Installazione dipendenze:
    pip install python-osc

Utilizzo:
    python osc_test.py
    python osc_test.py --mode sweep      # tilt che scorre avanti/indietro
    python osc_test.py --mode labels     # cicla tra label discreti
    python osc_test.py --mode keyboard   # controllo manuale da tastiera
"""

import argparse
import math
import sys
import time

from pythonosc import udp_client

# ── Configurazione OSC ──────────────────────────────────────────────────────
SC_HOST = "127.0.0.1"

# Destinazioni: SuperCollider (sclang) + Processing
DESTINATIONS = [
    ("SuperCollider", 57121),  # porta verificata dalla Post Window di SC
    ("Processing",    57122),  # porta in ascolto in visuals.pde
]

# ── Indirizzi OSC (devono corrispondere agli OSCdef in receiver_test.scd) ──
ADDR_LABEL = "/sensor/label"   # int  — label classificato dall'MLC
ADDR_TILT  = "/sensor/tilt"    # float [-1.0 .. +1.0] — inclinazione asse Y
ADDR_ACCEL = "/sensor/accel"   # float [ 0.0 ..  1.0] — magnitudine accelerazione
ADDR_STOP  = "/sensor/stop"    # int 1 — ferma il suono continuo


def make_clients() -> list:
    """Crea un client OSC per ogni destinazione configurata."""
    clients = []
    for name, port in DESTINATIONS:
        c = udp_client.SimpleUDPClient(SC_HOST, port)
        clients.append(c)
        print(f"[OSC] Client pronto → {name} su {SC_HOST}:{port}")
    return clients


def broadcast(clients: list, address: str, value) -> None:
    """Invia lo stesso messaggio OSC a tutte le destinazioni."""
    for c in clients:
        c.send_message(address, value)


# ── Modalità SWEEP ──────────────────────────────────────────────────────────
def mode_sweep(clients: list) -> None:
    """
    Il tilt oscilla sinusoidalmente tra -1 e +1 (come inclinare il device
    avanti e indietro). L'accelerazione segue una curva indipendente.
    Ogni 3 secondi viene emesso anche un label discreto.
    """
    print("[SWEEP] Tilt sinusoidale + label ciclici. Ctrl+C per fermare.\n")
    t = 0.0
    dt = 0.05           # 20 aggiornamenti al secondo
    label_seq = [0, 4, 8, 12]
    label_period = 3.0  # secondi tra un label e il prossimo
    last_label_time = 0.0

    try:
        while True:
            # Tilt: sinusoide lenta (periodo ~8 secondi)
            tilt = math.sin(t * (2 * math.pi / 8.0))

            # Accelerazione: sinusoide più veloce, sempre positiva
            accel = (math.sin(t * (2 * math.pi / 2.5)) + 1.0) / 2.0

            broadcast(clients, ADDR_TILT,  float(tilt))
            broadcast(clients, ADDR_ACCEL, float(accel))

            # Label discreto ogni label_period secondi
            if t - last_label_time >= label_period:
                label_id = label_seq[int(t / label_period) % len(label_seq)]
                broadcast(clients, ADDR_LABEL, int(label_id))
                last_label_time = t
                print(f"  tilt={tilt:+.2f}  accel={accel:.2f}  → label={label_id}")
            else:
                print(f"  tilt={tilt:+.2f}  accel={accel:.2f}", end="\r")

            time.sleep(dt)
            t += dt

    except KeyboardInterrupt:
        pass


# ── Modalità LABELS ─────────────────────────────────────────────────────────
def mode_labels(clients: list) -> None:
    """
    Cicla tra i 4 label discreti ogni 2 secondi, con accelerazione casuale.
    Utile per testare il mapping label → suono percussivo.
    """
    print("[LABELS] Ciclo label discreti ogni 2s. Ctrl+C per fermare.\n")
    labels = [0, 4, 8, 12]
    idx = 0

    try:
        while True:
            label = labels[idx % len(labels)]
            accel = 0.3 + (math.sin(time.time() * 3.7) + 1.0) / 2.0 * 0.6

            broadcast(clients, ADDR_LABEL, int(label))
            broadcast(clients, ADDR_ACCEL, float(accel))
            broadcast(clients, ADDR_TILT,  float(label / 12.0 * 2.0 - 1.0))

            print(f"  label={label:2d}  accel={accel:.2f}")
            idx += 1
            time.sleep(2.0)

    except KeyboardInterrupt:
        pass


# ── Modalità KEYBOARD ───────────────────────────────────────────────────────
def mode_keyboard(clients: list) -> None:
    """
    Controllo manuale da tastiera:
      1 2 3 4  → label 0 / 4 / 8 / 12
      w / s    → tilt su / giù
      a / d    → accel giù / su
      q        → esci
    """
    print("[KEYBOARD] Controllo manuale.")
    print("  1/2/3/4 = label  |  w/s = tilt  |  a/d = accel  |  q = esci\n")

    tilt  = 0.0
    accel = 0.5

    try:
        import tty
        import termios

        fd = sys.stdin.fileno()
        old_settings = termios.tcgetattr(fd)

        try:
            tty.setraw(fd)
            while True:
                ch = sys.stdin.read(1)

                if ch == "q":
                    break
                elif ch == "1":
                    broadcast(clients, ADDR_LABEL, 0)
                    print(f"\r  label=0   tilt={tilt:+.2f}  accel={accel:.2f}   ")
                elif ch == "2":
                    broadcast(clients, ADDR_LABEL, 4)
                    print(f"\r  label=4   tilt={tilt:+.2f}  accel={accel:.2f}   ")
                elif ch == "3":
                    broadcast(clients, ADDR_LABEL, 8)
                    print(f"\r  label=8   tilt={tilt:+.2f}  accel={accel:.2f}   ")
                elif ch == "4":
                    broadcast(clients, ADDR_LABEL, 12)
                    print(f"\r  label=12  tilt={tilt:+.2f}  accel={accel:.2f}   ")
                elif ch == "w":
                    tilt = min(1.0, tilt + 0.1)
                elif ch == "s":
                    tilt = max(-1.0, tilt - 0.1)
                elif ch == "d":
                    accel = min(1.0, accel + 0.1)
                elif ch == "a":
                    accel = max(0.0, accel - 0.1)

                broadcast(clients, ADDR_TILT,  float(tilt))
                broadcast(clients, ADDR_ACCEL, float(accel))
                print(f"\r  tilt={tilt:+.2f}  accel={accel:.2f}   ", end="")

        finally:
            termios.tcsetattr(fd, termios.TCSADRAIN, old_settings)

    except ImportError:
        # Windows: tty/termios non disponibili
        print("  (modalità keyboard non supportata su Windows nativo)")
        print("  Usa WSL o passa a --mode sweep / --mode labels")


# ── Entry point ─────────────────────────────────────────────────────────────
def main() -> None:
    parser = argparse.ArgumentParser(description="Simulatore OSC per SuperCollider")
    parser.add_argument(
        "--mode",
        choices=["sweep", "labels", "keyboard"],
        default="sweep",
        help="Modalità di simulazione (default: sweep)",
    )
    args = parser.parse_args()

    clients = make_clients()

    try:
        if args.mode == "sweep":
            mode_sweep(clients)
        elif args.mode == "labels":
            mode_labels(clients)
        elif args.mode == "keyboard":
            mode_keyboard(clients)
    finally:
        print("\n[OSC] Invio segnale di stop a tutte le destinazioni...")
        broadcast(clients, ADDR_STOP, 1)
        print("[OSC] Chiuso.")


if __name__ == "__main__":
    main()
