// ============================================================
//  ParticleB — famiglia "donna": cerchio rigido.
//  Niente soft-body, niente wobble: solo un'ellisse piena.
//  Attratta dal cerchio grande (attrattore).
// ============================================================

class ParticleB extends Particle {

  ParticleB(float x, float y) {
    super(x, y,
          random(7, 15),       // raggio — scalato 1.5x per 1080p
          lerpColor(colBmin, colBmax, random(1)));   // pesca nel range famiglia B
  }

  void applyAttractor(Attractor att, float amp) {
    this.currentAmp = amp;   // memorizza per collisionMass()
    PVector dir = PVector.sub(att.pos, pos);
    float d = dir.mag();
    if (d < 1) return;
    dir.normalize();
    // stessa regola di A: silenzio attrae, parlato respinge.
    // qui amp è ampRs (canale donna).
    float k = 0.06 - amp * 1.1;
    if (k > 0) {
      float close = constrain(d / 60.0, 0, 1);
      dir.mult(k * close);
    } else {
      dir.mult(k);
    }
    vel.add(dir);
  }

  void update(float amp) {
    integrate();
  }

  void display() {
    if (preserveIdentity) {
      contaminate(baseColor, 0.02);
    }

    noStroke();
    // bianco quando l'onda passa: blend RGB tra currentColor e bianco puro.
    // whiteAmt = 1 → bianco pieno; whiteAmt = 0 → currentColor normale.
    color c = lerpColor(currentColor, color(255), whiteAmt);
    fill(c, 220);

    ellipse(pos.x, pos.y, radius * 2, radius * 2);
  }
}
