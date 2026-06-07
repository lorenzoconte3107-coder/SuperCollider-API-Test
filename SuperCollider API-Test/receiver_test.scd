/*
receiver_test.scd — SuperCollider OSC Receiver
===============================================
Riceve messaggi OSC da osc_test.py (o dal vero main.py quando il
SensorTile.box è collegato) e genera suono in tempo reale.

Architettura:
  Python  ──OSC/UDP──>  sclang (porta 57120)  ──>  scsynth (audio)

Messaggi OSC gestiti:
  /sensor/label  int    — label MLC discreto (0, 4, 8, 12, ...)
  /sensor/tilt   float  — inclinazione [-1.0 .. +1.0]
  /sensor/accel  float  — magnitudine accelerazione [0.0 .. 1.0]
  /sensor/stop   int    — ferma il suono continuo

Come usare:
  1. Apri questo file in SuperCollider IDE (scide)
  2. Seleziona tutto (Cmd+A / Ctrl+A)
  3. Esegui (Cmd+Return / Ctrl+Return)
  4. Aspetta il messaggio "=== SuperCollider pronto ===" nella Post Window
  5. Avvia osc_test.py in Python
*/

// ── 0. Verifica porta OSC ───────────────────────────────────────────────────
// sclang ascolta di default sulla porta 57120.
// Verifica con:  NetAddr.langPort.postln;
NetAddr.langPort.postln;


// ── 1. Boot del server audio ────────────────────────────────────────────────
s.boot;


// ── 2. Definizioni + listener OSC (eseguiti dopo boot) ──────────────────────
s.waitForBoot({

    // ── SynthDef 1: TONO CONTINUO ──────────────────────────────────────────
    // Oscillatore sinusoidale con .lag() per transizioni fluide (portamento).
    // La freq e l'ampiezza vengono aggiornate in tempo reale via .set()
    // senza interrompere il suono — questo è il cuore del "theremin digitale".
    SynthDef(\toneContinuo, {
        |freq = 440, amp = 0.0|
        var smoothFreq = freq.lag(0.15);  // portamento: 150ms di glide
        var smoothAmp  = amp.lag(0.05);   // fade in/out: 50ms
        var sig = SinOsc.ar(smoothFreq) * smoothAmp;

        // Aggiunge un leggero detune per rendere il suono meno "digitale"
        var sig2 = SinOsc.ar(smoothFreq * 1.003) * smoothAmp * 0.4;

        Out.ar(0, (sig + sig2) ! 2);  // stereo
    }).add;


    // ── SynthDef 2: PERCUSSIONE ────────────────────────────────────────────
    // Suono breve con inviluppo percussivo, triggerato da ogni label discreto.
    // doneAction:2 = il Synth si auto-elimina quando l'inviluppo finisce.
    SynthDef(\percussione, {
        |freq = 220, amp = 0.5, decay = 0.4|
        var env = EnvGen.kr(Env.perc(0.008, decay), doneAction: 2);
        var sig = SinOsc.ar(freq) * env * amp;

        // Componente rumorosa per dare "corpo" al colpo
        var noise = BPF.ar(WhiteNoise.ar, freq, 0.3) * env * amp * 0.3;

        Out.ar(0, (sig + noise) ! 2);
    }).add;


    // ── SynthDef 3: PAD ARMONICO (bonus) ─────────────────────────────────
    // Accordo di 4 armoniche controllato dal tilt.
    // Utile come alternativa più "densa" al tono singolo.
    SynthDef(\padArmonico, {
        |freq = 220, amp = 0.0, spread = 0.02|
        var freqs = freq * [1, 2, 3, 4];          // armoniche
        var detunes = freqs * (1 + LFNoise1.kr(0.5).range(spread.neg, spread));
        var sig = Mix(SinOsc.ar(detunes)) * amp.lag(0.1) * 0.15;
        Out.ar(0, sig ! 2);
    }).add;


    s.sync;  // attende che tutti i SynthDef siano caricati su scsynth


    // ── Stato globale ───────────────────────────────────────────────────────
    ~accelCorrente = 0.5;  // usata dai label handler per calcolare velocity

    // Mappa label_id → frequenza (scala pentatonica di La minore)
    // Modifica liberamente per cambiare scala o accordatura.
    ~labelToFreq = Dictionary.newFrom([
         0,  220.00,  // La3
         4,  261.63,  // Do4
         8,  329.63,  // Mi4
        12,  392.00,  // Sol4
        16,  440.00,  // La4
    ]);

    // Crea il synth continuo subito (amp=0 = silenzioso finché non arriva tilt)
    ~toneSynth = Synth(\toneContinuo, [\freq, 330, \amp, 0.0]);
    "Synth continuo creato (silenzioso).".postln;


    // ── OSC Handler: /sensor/tilt ──────────────────────────────────────────
    // Mappa il tilt [-1..+1] su una frequenza nella scala scelta.
    // Più inclini → nota più alta. Il .lag() in SynthDef fa il glide.
    OSCdef(\onTilt, { |msg|
        var tilt = msg[1].asFloat;
        // Mappa [-1, +1] → [130 Hz, 880 Hz] (Do2 – La5)
        var freq = tilt.linexp(-1.0, 1.0, 130.0, 880.0);
        var amp  = ~accelCorrente.linlin(0.0, 1.0, 0.02, 0.45);

        { ~toneSynth.set(\freq, freq, \amp, amp) }.defer;
    }, '/sensor/tilt');


    // ── OSC Handler: /sensor/accel ─────────────────────────────────────────
    // Salva l'accelerazione corrente (usata da tilt e da label handler).
    OSCdef(\onAccel, { |msg|
        ~accelCorrente = msg[1].asFloat.clip(0.0, 1.0);
        // Modula anche l'ampiezza del tono continuo in tempo reale
        { ~toneSynth.set(\amp, ~accelCorrente.linlin(0.0, 1.0, 0.02, 0.45)) }.defer;
    }, '/sensor/accel');


    // ── OSC Handler: /sensor/label ─────────────────────────────────────────
    // Ogni label discreto triggera una percussione con frequenza dalla mappa.
    // La velocity (amp) dipende dall'accelerazione corrente.
    OSCdef(\onLabel, { |msg|
        var labelId = msg[1].asInteger;
        var freq    = ~labelToFreq[labelId] ?? { 330.0 };  // default se non mappato
        var amp     = ~accelCorrente.linlin(0.0, 1.0, 0.15, 0.85);
        var decay   = ~accelCorrente.linlin(0.0, 1.0, 0.2, 0.6);

        { Synth(\percussione, [\freq, freq, \amp, amp, \decay, decay]) }.defer;
        ("Label " ++ labelId ++ " → " ++ freq.round(0.1) ++ " Hz  amp=" ++ amp.round(0.01)).postln;
    }, '/sensor/label');


    // ── OSC Handler: /sensor/stop ──────────────────────────────────────────
    // Fade out del tono continuo (Python ha chiuso o inviato stop).
    OSCdef(\onStop, { |msg|
        { ~toneSynth.set(\amp, 0.0) }.defer;
        "Stop ricevuto → fade out.".postln;
    }, '/sensor/stop');


    // ── Pronto ─────────────────────────────────────────────────────────────
    "".postln;
    "=== SuperCollider pronto. In ascolto su porta 57120 ===".postln;
    "Avvia ora: python osc_test.py".postln;
    "".postln;
    "Messaggi attesi:".postln;
    "  /sensor/tilt   float [-1.0 .. +1.0]".postln;
    "  /sensor/accel  float [ 0.0 ..  1.0]".postln;
    "  /sensor/label  int   (0, 4, 8, 12, ...)".postln;
    "  /sensor/stop   int   1".postln;
});
