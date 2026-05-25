// ============================================================
//  Particle — classe base condivisa tra famiglia A e B.
//  Tiene posizione, velocità, raggio. La forma (spigolosa o
//  morbida) e l'aggiornamento dei vertici sono delegati alle
//  sottoclassi.
// ============================================================

abstract class Particle {
  PVector pos;
  PVector vel;
  float   radius;

  // tinta di base — pescata al construct in [colXmin..colXmax] della propria
  // famiglia (vedi voice_audio_viz.pde). currentColor può evolvere se attiva
  // la contaminazione (modalità 3).
  color baseColor;
  color currentColor;

  // ampiezza istantanea della PROPRIA voce (ampLs per A, ampRs per B).
  // Aggiornata da applyAttractor a ogni frame. Usata solo per collisionMass.
  float currentAmp = 0;

  // "macchia bianca" prodotta dalle onde concentriche dell'emettitore.
  // 1 = appena toccata dall'onda → bianco pieno.
  // 0 = nessuna influenza → currentColor puro.
  // Decade ogni frame in integrate() (vedi WHITE_DECAY in voice_audio_viz.pde).
  float whiteAmt = 0;

  Particle(float x, float y, float r, color c) {
    pos = new PVector(x, y);
    vel = new PVector(random(-0.4, 0.4), random(-0.4, 0.4));
    radius = r;
    baseColor = c;
    currentColor = c;
  }

  // Massa usata SOLO nelle collisioni (regola Bruno 2026-05-20: estremo 10×).
  // Silenzio → massa = 10 * area. Parlato → massa = area.
  // Il fattore di "silenziosità" parte da 1 sotto soglia e va a 0 a soglia piena.
  float collisionMass() {
    float silenceFactor = 1.0 - constrain(currentAmp / speakThreshold, 0, 1);
    return (radius * radius) * (1.0 + 9.0 * silenceFactor);
  }

  // integrazione comune: damping + bordi morbidi
  void integrate() {
    pos.add(vel);
    vel.mult(0.97);  // damping globale, evita oscillazioni infinite

    // decadimento dell'effetto "onda bianca": la particella torna lentamente
    // verso il proprio colore (baseColor). Il rate è in voice_audio_viz.pde.
    whiteAmt *= WHITE_DECAY;
    if (whiteAmt < 0.001) whiteAmt = 0;

    // bordi morbidi
    float margin = 20;
    if (pos.x < margin)          { vel.x += 0.3; }
    if (pos.x > width - margin)  { vel.x -= 0.3; }
    if (pos.y < margin)          { vel.y += 0.3; }
    if (pos.y > height - margin) { vel.y -= 0.3; }
  }

  // contaminazione cromatica progressiva (modalità 3).
  // Spostamento lineare in RGB di currentColor verso target.
  // amount piccolo (0.02) = "ritorno al sé" se chiamato con baseColor;
  // amount più alto (0.04) = scambio cross-famiglia in collisione.
  void contaminate(color target, float amount) {
    currentColor = lerpColor(currentColor, target, amount);
  }
}
