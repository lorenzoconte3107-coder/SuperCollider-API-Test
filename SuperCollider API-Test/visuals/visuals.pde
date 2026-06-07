import netP5.*;
import oscP5.*;

/**
 * visuals.pde — Visual receiver per SensorTile.box + SuperCollider
 * =================================================================
 * Riceve gli stessi messaggi OSC di SuperCollider e genera
 * visuals sincronizzati con il suono in tempo reale.
 *
 * INSTALLAZIONE LIBRERIA:
 *   Sketch → Import Library → Manage Libraries → cerca "oscP5" → Install
 *
 * AVVIO:
 *   1. SuperCollider già in ascolto (receiver_test.scd eseguito)
 *   2. Avvia questo sketch in Processing (tasto Play)
 *   3. Avvia osc_test.py in Python
 *
 * Messaggi OSC ascoltati (porta 57122):
 *   /sensor/tilt   float [-1.0 .. +1.0]  — inclinazione
 *   /sensor/accel  float [ 0.0 ..  1.0]  — accelerazione
 *   /sensor/label  int   (0, 4, 8, 12)   — gesto classificato
 *   /sensor/stop   int   1               — stop
 */

import oscP5.*;
import netP5.*;

OscP5 osc;

// ── Stato sensore ─────────────────────────────────────────────────────────────
float tilt    = 0.0;
float accel   = 0.0;
int   labelId = -1;

// ── Stato visuale (smoothed) ──────────────────────────────────────────────────
float smoothTilt  = 0.0;
float smoothAccel = 0.0;
float glowSize    = 0.0;

// Palette colori — uno per label (0, 4, 8, 12)
color[] palette = {
  color(80,  140, 255),  // 0  → blu
  color(80,  255, 140),  // 4  → verde
  color(255, 180,  60),  // 8  → arancio
  color(220,  80, 255),  // 12 → viola
};
int paletteIdx = 0;

// Particelle emesse ad ogni label event
ArrayList<Particle> particles = new ArrayList<Particle>();

// ─────────────────────────────────────────────────────────────────────────────
void setup() {
  size(800, 800);
  colorMode(RGB, 255);
  smooth(8);

  osc = new OscP5(this, 57122);  // Processing ascolta sulla 57122
  println("=== Processing pronto. In ascolto su porta 57122 ===");
}

// ─────────────────────────────────────────────────────────────────────────────
void draw() {
  // Sfondo semi-trasparente → effetto scia
  fill(10, 10, 20, 45);
  noStroke();
  rect(0, 0, width, height);

  // Interpolazione fluida dei valori
  smoothTilt  = lerp(smoothTilt,  tilt,  0.07);
  smoothAccel = lerp(smoothAccel, accel, 0.10);
  glowSize    = lerp(glowSize, smoothAccel * 200, 0.08);

  float cx = width  * 0.5;
  float cy = height * 0.5;
  color c  = palette[paletteIdx];

  drawGlow(cx, cy, c);
  drawGrid(cx, cy);
  drawRing(cx, cy, c);
  drawNeedle(cx, cy, c);
  drawParticles();
  drawHUD(c);
}

// ── Alone luminoso (intensità = accelerazione) ────────────────────────────────
void drawGlow(float cx, float cy, color c) {
  noStroke();
  for (int i = 8; i > 0; i--) {
    float r = glowSize * (1.0 + i * 0.35);
    fill(red(c), green(c), blue(c), max(0, 12 - i * 1.2));
    ellipse(cx, cy, r, r);
  }
}

// ── Griglia di riferimento (orizzonte + cerchio) ──────────────────────────────
void drawGrid(float cx, float cy) {
  noFill();
  stroke(255, 255, 255, 22);
  strokeWeight(1);
  ellipse(cx, cy, 260, 260);         // cerchio esterno
  ellipse(cx, cy, 100, 100);         // cerchio interno
  line(cx - 130, cy, cx + 130, cy); // asse orizzontale
  line(cx, cy - 130, cx, cy + 130); // asse verticale

  // Tacche sui 45°
  float d = 130;
  for (int i = 0; i < 4; i++) {
    float a = i * HALF_PI + PI * 0.25;
    stroke(255, 255, 255, 14);
    line(cx, cy, cx + cos(a) * d, cy + sin(a) * d);
  }
}

// ── Anello esterno (dimensione = accelerazione) ───────────────────────────────
void drawRing(float cx, float cy, color c) {
  noFill();
  stroke(red(c), green(c), blue(c), 90);
  strokeWeight(1.8);
  float r = 180 + smoothAccel * 100;
  ellipse(cx, cy, r * 2, r * 2);

  // Secondo anello più tenue
  stroke(red(c), green(c), blue(c), 35);
  strokeWeight(1);
  ellipse(cx, cy, (r + 30) * 2, (r + 30) * 2);
}

// ── Ago (angolo = tilt) ───────────────────────────────────────────────────────
void drawNeedle(float cx, float cy, color c) {
  float angle   = smoothTilt * HALF_PI * 0.85;  // max ±76°
  float needleL = 110 + smoothAccel * 50;

  // Ago
  float tipX = cx + sin(angle) * needleL;
  float tipY = cy - cos(angle) * needleL;

  // Ombra
  stroke(0, 0, 0, 60);
  strokeWeight(5);
  line(cx, cy, tipX + 2, tipY + 2);

  // Ago principale
  stroke(red(c), green(c), blue(c), 230);
  strokeWeight(2.5);
  line(cx, cy, tipX, tipY);

  // Punta
  fill(red(c), green(c), blue(c), 240);
  noStroke();
  ellipse(tipX, tipY, 16, 16);

  // Contrago (freccia opposta, più corta)
  float backX = cx - sin(angle) * 35;
  float backY = cy + cos(angle) * 35;
  stroke(red(c), green(c), blue(c), 80);
  strokeWeight(1.5);
  line(cx, cy, backX, backY);

  // Centro pivot
  fill(255, 255, 255, 200);
  noStroke();
  ellipse(cx, cy, 11, 11);
}

// ── Particelle ────────────────────────────────────────────────────────────────
void drawParticles() {
  for (int i = particles.size() - 1; i >= 0; i--) {
    Particle p = particles.get(i);
    p.update();
    p.display();
    if (p.isDead()) particles.remove(i);
  }
}

// ── HUD ───────────────────────────────────────────────────────────────────────
void drawHUD(color c) {
  fill(red(c), green(c), blue(c), 140);
  noStroke();
  textSize(13);
  textAlign(LEFT, BOTTOM);
  text("tilt   " + nf(tilt,  1, 2), 22, height - 62);
  text("accel  " + nf(accel, 1, 2), 22, height - 42);
  text("label  " + (labelId < 0 ? "--" : str(labelId)), 22, height - 22);

  // Barra accelerazione
  float barW = 140;
  float barH = 4;
  float barX = 22;
  float barY = height - 12;
  fill(60, 60, 80);
  rect(barX, barY, barW, barH, 2);
  fill(red(c), green(c), blue(c), 200);
  rect(barX, barY, barW * smoothAccel, barH, 2);
}

// ── OSC handler ───────────────────────────────────────────────────────────────
void oscEvent(OscMessage msg) {
  String addr = msg.addrPattern();

  if (addr.equals("/sensor/tilt")) {
    tilt = msg.get(0).floatValue();

  } else if (addr.equals("/sensor/accel")) {
    accel = msg.get(0).floatValue();

  } else if (addr.equals("/sensor/label")) {
    labelId    = msg.get(0).intValue();
    paletteIdx = labelToIndex(labelId);
    spawnParticles();

  } else if (addr.equals("/sensor/stop")) {
    tilt  = 0;
    accel = 0;
  }
}

// ── Spawn particelle al ricevimento di un label ───────────────────────────────
void spawnParticles() {
  color c    = palette[paletteIdx];
  int count  = (int)(10 + accel * 25);
  float cx   = width * 0.5;
  float cy   = height * 0.5;
  for (int i = 0; i < count; i++) {
    particles.add(new Particle(cx, cy, c, accel));
  }
}

int labelToIndex(int id) {
  int[] ids = {0, 4, 8, 12};
  for (int i = 0; i < ids.length; i++) {
    if (id == ids[i]) return i;
  }
  return 0;
}

// ── Classe Particle ───────────────────────────────────────────────────────────
class Particle {
  float x, y, vx, vy;
  float life, maxLife;
  color col;
  float sz;

  Particle(float x, float y, color c, float intensity) {
    this.x      = x;
    this.y      = y;
    float spd   = random(2.5, 5 + intensity * 7);
    float angle = random(TWO_PI);
    vx          = cos(angle) * spd;
    vy          = sin(angle) * spd;
    maxLife     = random(45, 100);
    life        = maxLife;
    col         = c;
    sz          = random(3, 7 + intensity * 5);
  }

  void update() {
    x  += vx;
    y  += vy;
    vx *= 0.94;
    vy *= 0.94;
    life--;
  }

  void display() {
    float alpha = map(life, 0, maxLife, 0, 210);
    fill(red(col), green(col), blue(col), alpha);
    noStroke();
    ellipse(x, y, sz, sz);
  }

  boolean isDead() { return life <= 0; }
}
