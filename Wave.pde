// ============================================================
//  Wave — onda concentrica generata dall'emettitore (attrattore)
//  quando il proprio canale audio passa da silenzio a parlato.
//
//  "Come un sasso buttato nello stagno": il punto di splash resta
//  fisso (anche se l'attrattore continua a derivare nel frattempo),
//  il raggio cresce a velocità costante, e una banda di spessore
//  WAVE_BAND_WIDTH dipinge di bianco le particelle della PROPRIA
//  famiglia che vengono attraversate (family-private, decisione
//  Bruno 2026-05-21). Il bianco poi sfuma verso currentColor via
//  whiteAmt (vedi Particle.integrate + WHITE_DECAY).
//
//  Sia la pittura sia il cerchio visibile sono uccisi quando il
//  raggio supera WAVE_MAX_RADIUS (vedi voice_audio_viz.pde).
// ============================================================

class Wave {
  PVector center;     // posizione di spawn — non segue il drift dell'attrattore
  int spawnFrame;

  Wave(PVector spawnCenter) {
    center = spawnCenter.copy();
    spawnFrame = frameCount;
  }

  float radius() {
    return (frameCount - spawnFrame) * WAVE_SPEED;
  }

  boolean dead() {
    return radius() > WAVE_MAX_RADIUS;
  }

  // Dipinge le particelle entro la banda [r - halfBand, r + halfBand]
  // alzandone whiteAmt. La forza dipende dalla distanza dal centro
  // della banda: piena sul fronte, minore ai bordi.
  void paintA(ArrayList<ParticleA> list) {
    float r = radius();
    float halfBand = WAVE_BAND_WIDTH * 0.5;
    for (ParticleA p : list) paintOne(p, r, halfBand);
  }
  void paintB(ArrayList<ParticleB> list) {
    float r = radius();
    float halfBand = WAVE_BAND_WIDTH * 0.5;
    for (ParticleB p : list) paintOne(p, r, halfBand);
  }

  private void paintOne(Particle p, float r, float halfBand) {
    float dx = p.pos.x - center.x;
    float dy = p.pos.y - center.y;
    float d  = sqrt(dx*dx + dy*dy);
    float delta = abs(d - r);
    if (delta < halfBand) {
      float k = 1.0 - (delta / halfBand);   // 1 sul fronte, 0 ai bordi
      if (k > p.whiteAmt) p.whiteAmt = k;
    }
  }

  // Cerchio bianco che si espande, alpha decrescente con il raggio
  // (più è grande, più sbiadisce). Bordo leggero, niente fill.
  void display() {
    float r = radius();
    float alpha = map(r, 0, WAVE_MAX_RADIUS, 50, 0);
    alpha = max(alpha, 0);
    noFill();
    stroke(255, alpha);
    strokeWeight(1.5);
    ellipse(center.x, center.y, r * 2, r * 2);
    noStroke();
  }
}
